// T1·T2 장소 탭(명세 §7 T1·T2, W2). 두 보기(목록 = places_grid.dart, 지도 = places_map.dart)를 한 화면이 지휘한다.
// - 머리 줄 52([목록 | 지도] · 아바타 36)는 두 보기 위에 한 벌만 그린다(전환 때 움직이지 않음). 목록이 접히면 가운데 작은 제목 + 밑줄.
// - SM6(전체 600ms 안, 비행은 FlightHost — 누름 통과): 목록 → 지도는 보이는 카드(최대 8장)가 20ms 간격으로 핀으로 접혀 제 좌표로,
//   지도는 0 → 1 250ms 페이드(처음부터 조작을 받음), 칩 줄은 하나만 그려 새 자리로 미끄러지고, 큰 제목·보조 줄은 150ms 페이드 아웃.
//   끝나면 보류 핀(SM7)이 120ms 간격으로 떨어짐(최대 3). 지도 → 목록은 거꾸로. 진행 중 다시 누르면 끝 모습으로 점프 + 150ms 크로스페이드.
// - 데이터: savesProvider(최신순) + PollScope(saves, 4초). 새 저장 → SM5 + 토스트(웹 문구). 찾는 중 → 찾음 → SM7.
// - 인스타에서 돌아옴(P6에서 DM을 열었다 돌아옴): 즉시 받기, 첫 새 저장에만 light 한 번.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/hero_tags.dart';
import '../../data/models/models.dart';
import '../../data/poll/poll_scope.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/fly_pin.dart' show PinHolds;
import '../../ui/map/paper_map.dart';
import '../../ui/motion/motion.dart';
import '../../ui/motion/play_once.dart';
import '../../ui/reel/reel_state.dart' show posterAlt;
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/chips.dart';
import '../../ui/widgets/large_title.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/segmented.dart';
import '../../ui/widgets/toast.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../util/format.dart' show JosaPair, catLabel, clipName;
import '../place/place_sheets.dart' show showPlaceMenu;
import '../settings/settings_screen.dart' show SettingsAvatarButton;
import '../viewer/open_viewer.dart';
import '../viewer/viewer_context.dart';
import 'filters.dart';
import 'list_map_transition.dart';
import 'places_bridge.dart';
import 'places_grid.dart';
import 'places_map.dart';

/// 장소 탭 보기(`/places?view=list|map`, 없으면 prefs 기억값 — 기본 list)
enum PlacesView {
  list,
  map;

  static PlacesView? parse(String? v) => switch (v) {
        'list' => PlacesView.list,
        'map' => PlacesView.map,
        _ => null,
      };
}

/// 칩 줄 키(SM6 시험: 전환 중 프레임마다 하나)
const Key kPlacesChipsKey = Key('places-chips');

class PlacesScreen extends ConsumerStatefulWidget {
  const PlacesScreen({super.key, required this.view, this.filter});

  final PlacesView view;

  /// `filter=unassigned|offmap|cat:<종류>`
  final String? filter;

  @override
  ConsumerState<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends ConsumerState<PlacesScreen> with TickerProviderStateMixin implements PlacesHost {
  late PlacesView _view = widget.view;
  late bool _mapMounted = widget.view == PlacesView.map;
  final StickyFilter _sticky = StickyFilter();
  List<PlaceCategory>? _cats;
  Set<int>? _known;
  Map<int, PlaceStatus> _status = {};
  final Set<int> _fresh = {};
  Timer? _freshT;
  final List<int> _pending = [];
  final PaperMapController _map = PaperMapController();
  final GlobalKey<PlacesGridState> _grid = GlobalKey();
  final GlobalKey<PlacesMapViewState> _mapView = GlobalKey();
  final GlobalKey _listChips = GlobalKey();
  final Map<int, GlobalKey> _cardKeys = {};
  final Map<int, GlobalKey> _carKeys = {};
  final ValueNotifier<Set<int>> _hidden = ValueNotifier(const {});
  final PlayOnce _play = PlayOnce();
  late final bool _hadCache;
  late final bool _directMap = widget.view == PlacesView.map;
  bool _collapsed = false;
  bool _instaReturn = false;
  AppLifecycleListener? _life;

  // SM6
  late final AnimationController _mapFade = AnimationController(vsync: this, duration: Sm6.mapFade, value: widget.view == PlacesView.map ? 1 : 0);
  late final AnimationController _title = AnimationController(vsync: this, duration: Sm6.titleFade, value: widget.view == PlacesView.map ? 0 : 1);
  late final AnimationController _chip = AnimationController(vsync: this, duration: Sm6.mapFade);
  bool _sm6 = false;

  /// 이 화면이 PinHolds에 건 핀(화면이 사라지면 모두 푼다 — 전역이라 남으면 그 핀이 영영 안 보임)
  final Set<int> _holds = {};

  void _hold(int id) {
    _holds.add(id);
    PinHolds.instance.hold(id);
  }
  double _chipFrom = 0, _chipTo = 0;
  Timer? _sm6T;
  final List<Timer> _pendingT = [];

  @override
  void initState() {
    super.initState();
    _hadCache = ref.read(cacheProvider).peek<List<Save>>(ResKey.saves) != null;
    PlacesBridge.host = this;
    _life = AppLifecycleListener(
      onResume: () {
        if (!mounted || !PlacesBridge.consumeInsta()) return;
        _instaReturn = true;
        unawaited(ref.read(savesProvider.notifier).refresh().then<void>((_) {}, onError: (Object _) {}));
      },
    );
    final pend = PlacesBridge.pendingMapFocus;
    if (pend != null) {
      PlacesBridge.pendingMapFocus = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => showOnMap(pend));
    }
  }

  @override
  void didUpdateWidget(PlacesScreen old) {
    super.didUpdateWidget(old);
    if (widget.view != _view && !_sm6) {
      // 바깥에서 보기가 바뀜(딥링크·다른 화면) — 연출 없이
      setState(() {
        _view = widget.view;
        if (_view == PlacesView.map) _mapMounted = true;
      });
      _mapFade.value = _view == PlacesView.map ? 1 : 0;
      _title.value = _view == PlacesView.map ? 0 : 1;
    }
    // 지도 보기에서 거르기가 바뀌면(칩·'조건에 맞는 장소가 없어요'의 [전체 보기]) 새 핀 전체에 한 번 맞춘다 — 새 점이 그려진 뒤.
    // 목록 → 지도 전환(SM6)은 그 연출이 맞추므로 건드리지 않는다.
    if (_view == PlacesView.map && !_sm6 && _mapFilterOf(old.filter) != _mapFilterOf(widget.filter)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _view == PlacesView.map && !_sm6) _map.fit();
      });
    }
  }

  @override
  void dispose() {
    if (identical(PlacesBridge.host, this)) PlacesBridge.host = null;
    for (final id in _holds) {
      PinHolds.instance.release(id);
    }
    _life?.dispose();
    _freshT?.cancel();
    _sm6T?.cancel();
    for (final t in _pendingT) {
      t.cancel();
    }
    _mapFade.dispose();
    _title.dispose();
    _chip.dispose();
    _hidden.dispose();
    super.dispose();
  }

  // ---------- 거르기·주소 ----------

  PlacesFilter get _urlFilter => PlacesFilter.parse(widget.filter) ?? PlacesFilter.all;

  /// 지도 보기는 '지도에 없는 곳'을 그릴 수 없어 '전체'(웹 §8.4)
  static PlacesFilter _mapFilterOf(String? raw) {
    final f = PlacesFilter.parse(raw) ?? PlacesFilter.all;
    return f.kind == PlacesFilterKind.offmap ? PlacesFilter.all : f;
  }

  PlacesFilter _filterFor(PlacesView v) => v == PlacesView.map ? _mapFilterOf(widget.filter) : _urlFilter;

  @override
  PlacesFilter get filter => _filterFor(_view);

  void _go(PlacesView v, PlacesFilter f) {
    final q = <String, String>{'view': v.name, 'filter': ?f.value};
    final router = GoRouter.maybeOf(context);
    router?.go(Uri(path: '/places', queryParameters: q).toString());
  }

  void _setFilter(PlacesFilter f) => _go(_view, f);

  // ---------- 데이터 ----------

  void _onSaves(List<Save>? list) {
    if (list == null) return;
    if (_known == null) {
      _known = {for (final s in list) s.id};
      _status = {for (final s in list) s.id: s.place.status};
      return;
    }
    final fresh = [for (final s in list) if (!_known!.contains(s.id)) s];
    _known!.addAll(fresh.map((s) => s.id));
    if (fresh.isNotEmpty) {
      if (fresh.length == 1) {
        final c = clipName(fresh.first.title, 20, JosaPair.parse('을/를'));
        toast('${c.name}${c.particle} 저장했어요');
      } else {
        toast('릴스 ${fresh.length}개를 저장했어요');
      }
      if (_instaReturn) {
        _instaReturn = false;
        Haptics.light();
      }
      _fresh.addAll(fresh.map((s) => s.id));
      _freshT?.cancel();
      _freshT = Timer(const Duration(seconds: 3), () => _fresh.clear());
    }
    // SM7: 찾는 중 → 찾음
    final found = <int>[];
    for (final s in list) {
      final was = _status[s.id];
      if (was == PlaceStatus.analyzing && s.place.status == PlaceStatus.found && hasCoords(s)) found.add(s.id);
    }
    _status = {for (final s in list) s.id: s.place.status};
    if (found.isEmpty && fresh.isEmpty) return;
    if (_view == PlacesView.list || _sm6) {
      for (final id in found) {
        _pending.remove(id);
        _pending.add(id);
      }
      while (_pending.length > Sm6.pendingMax) {
        _pending.removeAt(0);
      }
    } else {
      // 지도 보기: 캐러셀에 보이는 카드는 카드가 핀을 날림(onPlaceFound), 아니면 새 핀이 떨어짐
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final id in found) {
          if (_mapView.currentState?.cardRect(id) == null) _map.drop(id);
        }
        for (final s in fresh) {
          if (hasCoords(s)) _map.drop(s.id);
        }
      });
    }
  }

  PlacesData _data(ResState<List<Save>> res, PlacesView v) {
    final saves = res.data;
    final f = _filterFor(v);
    if (saves == null) {
      return PlacesData(saves: null, places: const [], noPlace: const [], visible: const [], counts: const ChipCounts(), cats: const [], filter: f, error: res.error);
    }
    final places = saves.where(isPlace).toList()..sort(byNewest);
    final noPlace = saves.where((s) => !isPlace(s)).toList()..sort(byNewest);
    _cats ??= entryCats(places, _urlFilter);
    return PlacesData(
      saves: saves,
      places: places,
      noPlace: noPlace,
      visible: _sticky.apply(places, f),
      counts: countChips(places),
      cats: _cats!,
      filter: f,
      error: res.error,
    );
  }

  Future<void> _refresh() async {
    try {
      await ref.read(savesProvider.notifier).refresh();
    } catch (_) {}
  }

  // ---------- 열기 ----------

  SaveViewerContext _ctx(List<Save> order) =>
      SaveViewerContext(filter: filter.value, orderSaveIds: [for (final s in order) s.id], heroScope: HeroScope.places);

  void _open(Save s, List<Save> order, {Rect? sourceRect}) {
    FlightHost.jumpAll();
    final i = order.indexWhere((x) => x.id == s.id);
    unawaited(openViewer(
      context,
      _ctx(order),
      initialIndex: i < 0 ? 0 : i,
      sourceRect: sourceRect,
      onClosingTo: (id) {
        if (_view == PlacesView.list) {
          _grid.currentState?.ensureVisible(id);
        } else {
          _mapView.currentState?.ensureVisible(id);
        }
      },
    ));
  }

  void _openNoPlace(List<Save> np) =>
      unawaited(openViewer(context, NotPlaceViewerContext(orderSaveIds: [for (final s in np) s.id]), initialIndex: 0));

  void _longPress(Save s, Rect rect, List<Save> order) {
    Haptics.medium();
    unawaited(showPlaceMenu(context, _ctx(order), ViewerItem(save: s), previewFrom: rect));
  }

  void _connect() => unawaited(GoRouter.of(context).push('/connect'));

  // ---------- PlacesHost(SM2) ----------

  @override
  void showOnMap(int saveId) {
    if (!mounted) return;
    FlightHost.jumpKind('sm6');
    _sm6T?.cancel();
    setState(() {
      _sm6 = false;
      _view = PlacesView.map;
      _mapMounted = true;
    });
    _hidden.value = const {};
    _mapFade.value = 1;
    _title.value = 0;
    ref.read(prefsProvider).placesView = 'map';
    var tries = 0;
    void focus(Duration _) {
      if (!mounted) return;
      if (_map.zoom == null && tries++ < 40) {
        WidgetsBinding.instance.addPostFrameCallback(focus);
        WidgetsBinding.instance.scheduleFrame();
        return;
      }
      _map.focus(saveId);
      _mapView.currentState?.focusCard(saveId);
    }

    WidgetsBinding.instance.addPostFrameCallback(focus);
  }

  @override
  Offset? pinPoint(int saveId) => _view == PlacesView.map ? _map.pinPoint(saveId) : null;

  @override
  void dropPin(int saveId) {
    _holds.remove(saveId);
    PinHolds.instance.release(saveId);
    _map.drop(saveId);
  }

  // ---------- SM6 ----------

  double _listChipsY() {
    final box = _listChips.currentContext?.findRenderObject();
    if (box is RenderBox && box.attached) return box.localToGlobal(Offset.zero).dy;
    return mapChipsTop(context) + kPlacesTitleBlock;
  }

  void _switch(PlacesView to, {PlacesFilter? f}) {
    final nextFilter = f ?? _urlFilter;
    if (to == _view && !_sm6) {
      if (f != null) _setFilter(f);
      return;
    }
    ref.read(prefsProvider).placesView = to.name;
    final res = ref.read(savesProvider);
    final d = _data(res, _view);
    if (_sm6 || reduceMotion(context) || !d.loaded || d.empty) {
      // 중단(진행 중 다시 누름)·움직임 줄이기·데이터 없음: 끝 모습 + 150ms 크로스페이드
      FlightHost.jumpAll();
      _finishSm6();
      setState(() {
        _view = to;
        _mapMounted = _mapMounted || to == PlacesView.map;
      });
      final reduce = reduceMotion(context);
      final target = to == PlacesView.map ? 1.0 : 0.0;
      if (reduce) {
        _mapFade.value = target;
        _title.value = 1 - target;
      } else {
        unawaited(_mapFade.animateTo(target, duration: Dur.fast));
        unawaited(_title.animateTo(1 - target, duration: Dur.fast));
      }
      _go(to, nextFilter);
      return;
    }
    if (to == PlacesView.map) {
      _toMap(d, nextFilter);
    } else {
      _toList(d, nextFilter);
    }
  }

  /// 목록 카드가 보이는 자리(칩 줄 아래 ~ 알약 위) — 접히는 카드·내려앉는 카드를 이 안으로 자른다(알약을 덮지 않게)
  Rect _listContent() {
    final top = _listChipsY() + 52;
    final bottom = T.pillRect(context).top;
    return Rect.fromLTRB(0, top, MediaQuery.sizeOf(context).width, bottom);
  }

  /// 보이는 카드(가운데가 보이는 자리 안) — 사각은 보이는 부분만
  List<(Save, Rect)> _flyCards() {
    final area = _listContent();
    final out = <(Save, Rect)>[];
    for (final (s, r) in _grid.currentState?.visibleCards(max: 12) ?? const <(Save, Rect)>[]) {
      if (!area.contains(r.center)) continue;
      out.add((s, r.intersect(area)));
      if (out.length >= Sm6.maxCards) break;
    }
    return out;
  }

  void _toMap(PlacesData d, PlacesFilter nextFilter) {
    final cards = _flyCards();
    final first = !_mapMounted;
    _chipFrom = _listChipsY();
    _chipTo = mapChipsTop(context);
    // 날아갈 카드·보류 핀은 지도에서 숨겨 둔다
    for (final (s, _) in cards) {
      if (hasCoords(s)) _hold(s.id);
    }
    final pending = List<int>.from(_pending);
    _pending.clear();
    for (final id in pending) {
      _hold(id);
    }
    setState(() {
      _sm6 = true;
      _view = PlacesView.map;
      _mapMounted = true;
    });
    _hidden.value = const {};
    _go(PlacesView.map, nextFilter);
    _chip.forward(from: 0);
    unawaited(_mapFade.forward(from: 0));
    unawaited(_title.reverse(from: 1));
    void launch() {
      if (!mounted) return;
      if (!first) _map.fit();
      var k = 0;
      for (final (s, r) in cards) {
        // 좌표 없는 카드는 날지 않고 목록과 함께 지도 밑으로 사라짐(지도 페이드가 덮음)
        if (!hasCoords(s)) continue;
        final i = k++;
        unawaited(foldReelToPin(
          save: s,
          alt: posterAlt(s.id, d.saves),
          from: r,
          tip: () => _map.pinPoint(s.id),
          kind: 'sm6-$i',
          delay: Sm6.stagger * i,
          nullGrace: const Duration(milliseconds: 120),
          // 제 차례가 와서 접히기 시작할 때 격자의 진짜 카드를 감춘다(그 전까지는 글자까지 그대로 보임)
          onStart: () => _hidden.value = {..._hidden.value, s.id},
          onLand: () => dropPin(s.id),
        ));
      }
    }

    // 처음이면 지도를 만들고 한 프레임 기다려 pinPoint를 확보
    if (first) {
      WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => launch()));
    } else {
      launch();
    }
    _sm6T?.cancel();
    _sm6T = Timer(Sm6.total, () {
      if (!mounted) return;
      _finishSm6();
      _dropPending(pending);
    });
  }

  void _dropPending(List<int> ids) {
    for (final t in _pendingT) {
      t.cancel();
    }
    _pendingT.clear();
    for (var k = 0; k < ids.length; k++) {
      final id = ids[k];
      _pendingT.add(Timer(Sm6.pendingGap * k, () {
        if (mounted) dropPin(id);
      }));
    }
  }

  void _toList(PlacesData d, PlacesFilter nextFilter) {
    _chipFrom = mapChipsTop(context);
    setState(() {
      _sm6 = true;
      _view = PlacesView.list;
    });
    _go(PlacesView.list, nextFilter);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _chipTo = _listChipsY();
      final grid = _grid.currentState;
      final area = _listContent();
      final cards = _flyCards();
      final flying = <int>{};
      var k = 0;
      for (final (s, _) in cards) {
        final tip = hasCoords(s) ? _map.pinPoint(s.id) : null;
        if (tip == null) continue;
        flying.add(s.id);
        final alt = posterAlt(s.id, d.saves);
        final i = k++;
        unawaited(growPinToCard(
          save: s,
          alt: alt,
          fromTip: tip,
          to: () => (grid?.cardRect(s.id) ?? Rect.fromCenter(center: tip, width: 40, height: 40)).intersect(area),
          kind: 'sm6-$i',
          delay: Sm6.stagger * i,
          onLand: () {
            final h = {..._hidden.value}..remove(s.id);
            _hidden.value = h;
          },
        ));
      }
      _hidden.value = flying;
      setState(() {});
    });
    _chip.forward(from: 0);
    unawaited(_mapFade.reverse(from: 1));
    unawaited(_title.forward(from: 0));
    _sm6T?.cancel();
    _sm6T = Timer(Sm6.total, () {
      if (mounted) _finishSm6();
    });
  }

  void _finishSm6() {
    _sm6T?.cancel();
    if (!_sm6) return;
    _hidden.value = const {};
    if (mounted) setState(() => _sm6 = false);
  }

  // ---------- 그리기 ----------

  Widget _chipsRow(PlacesData d, {required bool onMedia}) {
    final f = d.filter;
    final counts = d.counts;
    void toggle(PlacesFilter x) => _setFilter(f == x ? PlacesFilter.all : x);
    Widget chip(String label, {int? count, required bool selected, VoidCallback? onTap}) =>
        onMedia ? _MediaChip(label, count: count, selected: selected, onTap: onTap) : TChip(label, count: count, selected: selected, onTap: onTap);
    return ChipRow(
      key: kPlacesChipsKey,
      [
        chip('전체', selected: f.kind == PlacesFilterKind.all, onTap: () => _setFilter(PlacesFilter.all)),
        chip(
          '안 담은 곳',
          count: counts.unassigned,
          selected: f == PlacesFilter.unassigned,
          onTap: counts.unassigned == 0 && f != PlacesFilter.unassigned ? null : () => toggle(PlacesFilter.unassigned),
        ),
        if (!onMedia)
          chip(
            '지도에 없는 곳',
            count: counts.offmap,
            selected: f == PlacesFilter.offmap,
            onTap: counts.offmap == 0 && f != PlacesFilter.offmap ? null : () => toggle(PlacesFilter.offmap),
          ),
        for (final cat in d.cats)
          chip(
            catLabel(cat),
            count: counts.cat[cat] ?? 0,
            selected: f == PlacesFilter.category(cat),
            onTap: (counts.cat[cat] ?? 0) == 0 && f != PlacesFilter.category(cat) ? null : () => toggle(PlacesFilter.category(cat)),
          ),
      ],
    );
  }

  Widget _hiddenView({required bool active, required Widget child}) => IgnorePointer(
        ignoring: !active,
        child: HeroMode(
          enabled: active,
          child: TickerMode(
            enabled: active || _sm6,
            child: Visibility(
              visible: active || _sm6,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: ExcludeSemantics(excluding: !active, child: child),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    ref.listen<ResState<List<Save>>>(savesProvider, (prev, next) => _onSaves(next.data));
    final res = ref.watch(savesProvider);
    if (_known == null && res.data != null) _onSaves(res.data);
    final listData = _data(res, PlacesView.list);
    final mapData = _data(res, PlacesView.map);
    final play = _play.decide(context, enter: !_hadCache, ready: res.data != null);
    final listActive = _view == PlacesView.list;
    final user = ref.watch(sessionProvider).user;
    final chipPlaceholder = const SizedBox(height: 52);

    final list = _hiddenView(
      active: listActive,
      child: PlacesGrid(
        key: _grid,
        data: listData,
        chips: KeyedSubtree(key: _listChips, child: listActive && !_sm6 ? _chipsRow(listData, onMedia: false) : chipPlaceholder),
        titleOpacity: _title,
        fresh: _fresh,
        hidden: _hidden,
        cardKeys: _cardKeys,
        play: play,
        onOpen: (s, order) => _open(s, order),
        onLongPress: _longPress,
        onOpenNoPlace: _openNoPlace,
        onRefresh: _refresh,
        onClearFilter: () => _setFilter(PlacesFilter.all),
        onConnect: _connect,
        onScroll: (v) => setState(() => _collapsed = v),
      ),
    );

    final map = !_mapMounted
        ? const SizedBox.shrink()
        : _hiddenView(
            active: !listActive,
            child: FadeTransition(
              opacity: _mapFade,
              child: PlacesMapView(
                key: _mapView,
                data: mapData,
                controller: _map,
                chips: !listActive && !_sm6 ? _chipsRow(mapData, onMedia: true) : chipPlaceholder,
                dropOnFirstShow: _directMap && play,
                carouselKeys: _carKeys,
                onOpen: _open,
                onLongPress: _longPress,
                onListView: () => _switch(PlacesView.list),
                onOffmap: () => _switch(PlacesView.list, f: PlacesFilter.offmap),
                onClearFilter: () => _setFilter(PlacesFilter.all),
                onConnect: _connect,
                onRefresh: _refresh,
              ),
            ),
          );

    final headerH = mq.padding.top + LargeTitleScaffold.headerHeight;
    final header = DecoratedBox(
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(bottom: BorderSide(color: listActive && _collapsed && !_sm6 ? c.line : c.bg.withValues(alpha: 0))),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: mq.padding.top, left: T.gutter - 4, right: T.gutter - 4),
        child: NavigationToolbar(
          leading: Segmented(
            const [SegmentItem('목록', icon: TI.list), SegmentItem('지도', icon: TI.map)],
            index: listActive ? 0 : 1,
            onChanged: (i) => _switch(i == 0 ? PlacesView.list : PlacesView.map),
          ),
          middle: AnimatedOpacity(
            opacity: listActive && _collapsed && !_sm6 ? 1 : 0,
            duration: Dur.fast,
            child: ExcludeSemantics(
              child: Text(placesTitle(res.data), style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1), maxLines: 1),
            ),
          ),
          trailing: SettingsAvatarButton(name: user?.nickname ?? ''),
        ),
      ),
    );

    final overlayChips = _sm6
        ? AnimatedBuilder(
            animation: _chip,
            builder: (context, child) {
              final v = SpringCurve(Springs.page).transform(_chip.value);
              final y = _chipFrom + (_chipTo - _chipFrom) * v;
              return Positioned(left: 0, right: 0, top: y, height: 52, child: child!);
            },
            child: IgnorePointer(child: _chipsRow(listActive ? listData : mapData, onMedia: !listActive)),
          )
        : null;

    return PollScope(
      resKey: ResKey.saves,
      every: PollEvery.saves,
      child: ColoredBox(
        color: c.bg,
        child: Stack(
          children: [
            Positioned.fill(child: list),
            Positioned.fill(child: map),
            Positioned(left: 0, right: 0, top: 0, height: headerH, child: header),
            ?overlayChips,
          ],
        ),
      ),
    );
  }
}

/// 지도 위 칩(raised + shadow1 — 웹 onMedia). 고름·숫자·햅틱은 TChip과 같다.
class _MediaChip extends StatelessWidget {
  const _MediaChip(this.label, {this.count, this.selected = false, this.onTap});
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fg = selected ? c.onInk : (count == 0 ? c.text2 : c.text1);
    final style = t.body2Strong.copyWith(color: fg);
    return Semantics(
      selected: selected,
      button: true,
      label: count == null ? label : '$label $count',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        tapHaptic: Haptic.selection,
        button: false,
        child: SizedBox(
          height: T.tap,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: T.s3),
              decoration: BoxDecoration(
                color: selected ? c.ink : c.raised,
                borderRadius: BorderRadius.circular(18),
                boxShadow: c.shadow1,
                border: selected ? null : c.outline,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: style, maxLines: 1),
                  if (count != null) Text(' $count', style: TripinText.tabular(style), maxLines: 1),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
const Duration debugSm6Total = Sm6.total;
