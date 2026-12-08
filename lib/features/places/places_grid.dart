// T1 장소 · 목록 보기(릴스 격자, 명세 §7 T1, W2).
// - 머리: 큰 제목 '장소 n곳'(n은 CountRoll — 폴링으로 바뀔 때만 굴림) + 보조 줄(연결됨 / '인스타 연결하고 릴스 모으기 ›' / 비움, 높이 18 고정)
//   + 칩 줄 52(sticky — 머리 줄 아래에 붙음). 머리 줄(목록|지도·아바타)은 PlacesScreen이 두 보기 위에 한 벌만 그린다.
// - 격자: ReelCard m 169×300, 옆 20, 사이 12, 줄 사이 12(글자 배율 1.6 이상 1열). 마지막에 '장소 없는 릴스 m개' 줄 64.
// - 첫 진입: 카드가 아래 24에서 60ms 간격(상한 8)으로 Springs.enter. 폴링·뒤로·보기 전환에는 다시 틀지 않음.
// - 거르기 바뀜(웹 F9): 빠지는 카드 0.94배로 줄며 150ms · 줄이 바뀌는 카드 150ms 페이드 아웃 → 새 자리 페이드 인
//   · 같은 줄 안 가로 이동은 250ms Ease.out 미끄러짐 · 들어오는 카드 아래 8에서.
// - SM5 새 저장: 맨 앞 칸에 위 40에서 떨어지며 들어옴(Springs.pop) + 2초 ScanLine, 나머지는 위 F9 규칙으로 밀림,
//   스크롤이 내려가 있으면 늘어난 높이만큼 jumpTo(보던 카드가 안 움직임). 움직임 줄이기 = 바로 그 자리 + 테 번쩍(accentSoft 600ms).
// - 가운데 카드: 스크롤이 300ms 멈추면 화면 세로 가운데에 가장 가까운 완전히 보이는 카드 하나만 active(프레임 넘김).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/hero_tags.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/graphics/count_roll.dart';
import '../../ui/graphics/scan_line.dart';
import '../../ui/graphics/scenes/empty_scene.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/reel/reel_thumb.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/large_title.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../util/diff.dart';
import '../place/open_link.dart';
import '../viewer/save_contexts.dart' show kNoPlaceHeroScope;
import 'filters.dart';
import 'howto_sheet.dart' show HowtoSteps;

/// 장소 탭 데이터 묶음(두 보기가 함께 씀)
class PlacesData {
  const PlacesData({
    required this.saves,
    required this.places,
    required this.noPlace,
    required this.visible,
    required this.counts,
    required this.cats,
    required this.filter,
    this.error,
  });

  /// null = 아직 받지 못함
  final List<Save>? saves;
  final List<Save> places;
  final List<Save> noPlace;
  final List<Save> visible;
  final ChipCounts counts;
  final List<PlaceCategory> cats;
  final PlacesFilter filter;
  final Object? error;

  bool get loaded => saves != null;

  /// 저장 0 또는 장소 없음
  bool get empty => saves != null && (saves!.isEmpty || places.isEmpty);
}

/// 큰 제목 머리 블록 높이(제목 40 + 4 + 보조 18 + 8)
const double kPlacesTitleBlock = 40 + 4 + 18 + 8;

/// 격자 열 수(글자 배율 1.6 이상 1열)
int gridColumns(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) >= 16 - 1e-6 ? 1 : 2;

/// 칸 크기
Size gridCellSize(BuildContext context) {
  final cols = gridColumns(context);
  final w = ((MediaQuery.sizeOf(context).width - T.gutter * 2 - T.s3 * (cols - 1)) / cols).floorToDouble();
  return Size(w, (w * 16 / 9).roundToDouble());
}

/// 장소 n곳 제목(n은 CountRoll)
class PlacesTitle extends StatelessWidget {
  const PlacesTitle({super.key, required this.saves});
  final List<Save>? saves;

  @override
  Widget build(BuildContext context) {
    final n = saves == null ? 0 : saves!.where(isPlace).length;
    if (saves == null || n == 0) return Text(placesTitle(saves));
    final style = DefaultTextStyle.of(context).style;
    return Semantics(
      label: placesTitle(saves),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('장소 ', style: style),
          CountRoll(value: n, style: TripinText.tabular(style)),
          Text('곳', style: style),
        ],
      ),
    );
  }
}

/// 보조 줄(높이 18): 연결됨 / 미연결·저장 있음 → 연결 안내 글자 버튼 / 미연결·저장 0 → 비움
class PlacesLinkLine extends ConsumerWidget {
  const PlacesLinkLine({super.key, required this.saves, required this.onConnect});
  final List<Save>? saves;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final links = ref.watch(sessionProvider).links;
    if (links.isNotEmpty) {
      final first = links.first;
      final text = links.length > 1
          ? '${_ig(first.username)} 외 ${links.length - 1}개 연결됨'
          : ((first.username ?? '').isNotEmpty ? '인스타 ${_ig(first.username)} 연결됨' : '인스타 계정 연결됨');
      return Row(
        children: [
          TripinIcon(TI.checkCircle, size: 16, color: c.success),
          const SizedBox(width: T.s1),
          Flexible(child: Text(text, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      );
    }
    if (saves != null && saves!.isNotEmpty) {
      return Pressable(
        onTap: onConnect,
        scale: 1,
        semanticsLabel: '인스타 연결하고 릴스 모으기',
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('인스타 연결하고 릴스 모으기', style: t.captionStrong.copyWith(color: c.accentText)),
              TripinIcon(TI.chevronRight, size: 16, color: c.accentText),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  static String _ig(String? u) {
    final s = (u ?? '').trim().replaceFirst(RegExp('^@+'), '');
    return s.isNotEmpty ? '@$s' : '인스타 계정';
  }
}

/// 빈 상태(웹 PlacesEmpty): 미연결·저장 0 → '릴스를 보내면 여기 모여요' + [인스타 연결하기]
/// / 그 밖 → '아직 저장한 장소가 없어요' + 3단계 + (계정을 알면) [DM 보내러 가기]
class PlacesEmpty extends ConsumerWidget {
  const PlacesEmpty({super.key, required this.saves, required this.onConnect, this.play = true});
  final List<Save> saves;
  final VoidCallback onConnect;
  final bool play;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final linked = s.links.isNotEmpty;
    final account = cleanAccount(s.account);
    if (!linked && saves.isEmpty) {
      return StatusView(
        title: '릴스를 보내면 여기 모여요',
        sub: '처음 한 번 인스타 계정을 연결해 주세요.',
        scene: EmptySceneKind.places,
        scenePlay: play,
        action: StatusAction('인스타 연결하기', onConnect, icon: TI.link),
      );
    }
    return StatusView(
      title: '아직 저장한 장소가 없어요',
      scene: EmptySceneKind.places,
      scenePlay: play,
      extra: Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.s4),
        child: HowtoSteps(account: account),
      ),
      action: linked && account != null ? StatusAction('DM 보내러 가기', () => openExternal(dmUrl(account)), icon: TI.send) : null,
    );
  }
}

enum _MoveKind { shrinkOut, fadeOut, slide, fadeIn, rise, drop }

class _Move {
  const _Move(this.kind, [this.dx = 0]);
  final _MoveKind kind;
  final double dx;
}

class PlacesGrid extends ConsumerStatefulWidget {
  const PlacesGrid({
    super.key,
    required this.data,
    required this.chips,
    required this.titleOpacity,
    required this.fresh,
    required this.hidden,
    required this.cardKeys,
    required this.play,
    required this.onOpen,
    required this.onLongPress,
    required this.onOpenNoPlace,
    required this.onRefresh,
    required this.onClearFilter,
    required this.onConnect,
    required this.onScroll,
  });

  final PlacesData data;

  /// 칩 줄(없으면 null — 빈 상태). SM6 중에는 같은 높이 빈 자리
  final Widget? chips;
  final Animation<double> titleOpacity;

  /// 폴링으로 막 들어온 저장(SM5)
  final Set<int> fresh;

  /// SM6로 접혀 날아간 카드(그리지 않음)
  final ValueListenable<Set<int>> hidden;
  final Map<int, GlobalKey> cardKeys;

  /// 첫 진입 연출(카드 차례 등장)
  final bool play;
  final void Function(Save save, List<Save> order) onOpen;
  final void Function(Save save, Rect rect, List<Save> order) onLongPress;
  final void Function(List<Save> noPlace) onOpenNoPlace;
  final Future<void> Function() onRefresh;
  final VoidCallback onClearFilter;
  final VoidCallback onConnect;

  /// 큰 제목이 접혔는지(머리 줄 작은 제목·밑줄)
  final ValueChanged<bool> onScroll;

  @override
  ConsumerState<PlacesGrid> createState() => PlacesGridState();
}

class PlacesGridState extends ConsumerState<PlacesGrid> with TickerProviderStateMixin {
  late List<Save> _shown = widget.data.visible;
  List<Save>? _target;
  Map<int, _Move> _moves = {};
  late final AnimationController _out = AnimationController(vsync: this, duration: Dur.fast);
  late final AnimationController _in = AnimationController(vsync: this, duration: Dur.base);
  late final AnimationController _drop = AnimationController(vsync: this, duration: springSettle(Springs.pop));
  late final AnimationController _enter;
  late final AnimationController _flash = AnimationController(vsync: this, duration: Dur.flash);
  Set<int> _flashIds = {};
  Set<int> _scanIds = {};
  Timer? _scanT;
  int? _active;
  Timer? _activeT;
  bool _collapsed = false;
  bool _entered = false;

  static final _enterCurve = SpringCurve(Springs.enter);
  static final _popCurve = SpringCurve(Springs.pop);

  @override
  void initState() {
    super.initState();
    final ms = Stagger.card.inMilliseconds * Stagger.maxCard + _enterCurve.duration.inMilliseconds;
    _enter = AnimationController(vsync: this, duration: Duration(milliseconds: ms), value: 1);
    _maybeEnter();
  }

  void _maybeEnter() {
    if (_entered || !widget.play || _shown.isEmpty) return;
    _entered = true;
    _enter.forward(from: 0);
  }

  @override
  void didUpdateWidget(PlacesGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.data.visible;
    if (!_entered && widget.play && _shown.isEmpty && next.isNotEmpty) {
      _shown = next;
      _maybeEnter();
      return;
    }
    _entered = _entered || _shown.isNotEmpty;
    // 바뀐 칸만 번쩍(같은 id, 다른 서명)
    final before = {for (final s in _target ?? _shown) s.id: saveSig(s)};
    final changed = <int>{
      for (final s in next)
        if (before[s.id] != null && before[s.id] != saveSig(s)) s.id,
    };
    if (changed.isNotEmpty) {
      _flashIds = changed;
      _flash.forward(from: 0);
    }
    final cur = _target ?? _shown;
    if (_sameIds(cur, next)) {
      setState(() {
        if (_target != null) {
          _target = next;
        } else {
          _shown = next;
        }
      });
      return;
    }
    _reflow(next);
  }

  static bool _sameIds(List<Save> a, List<Save> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  int get _cols => gridColumns(context);

  void _reflow(List<Save> next) {
    if (_target != null) {
      // 진행 중인 전환은 끝 모습으로
      _out.stop();
      _shown = _target!;
      _target = null;
    }
    final freshNew = {for (final s in next) if (widget.fresh.contains(s.id) && !_shown.any((x) => x.id == s.id)) s.id};
    if (reduceMotion(context) || _shown.isEmpty) {
      setState(() {
        _shown = next;
        _moves = {};
        if (freshNew.isNotEmpty) {
          _flashIds = freshNew;
          _flash.forward(from: 0);
        }
      });
      return;
    }
    final cols = _cols;
    final oldIdx = {for (var i = 0; i < _shown.length; i++) _shown[i].id: i};
    final newIdx = {for (var i = 0; i < next.length; i++) next[i].id: i};
    final out = <int, _Move>{};
    for (final s in _shown) {
      final n = newIdx[s.id];
      if (n == null) {
        out[s.id] = const _Move(_MoveKind.shrinkOut);
      } else if (n ~/ cols != oldIdx[s.id]! ~/ cols) {
        out[s.id] = const _Move(_MoveKind.fadeOut);
      }
    }
    _target = next;
    if (out.isEmpty) {
      _phaseIn(oldIdx, freshNew);
      return;
    }
    setState(() => _moves = out);
    _out.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted && _target != null) _phaseIn(oldIdx, freshNew);
    });
  }

  void _phaseIn(Map<int, int> oldIdx, Set<int> freshNew) {
    final next = _target!;
    final cols = _cols;
    final cell = gridCellSize(context);
    final moves = <int, _Move>{};
    for (var i = 0; i < next.length; i++) {
      final s = next[i];
      final o = oldIdx[s.id];
      if (o == null) {
        moves[s.id] = _Move(freshNew.contains(s.id) ? _MoveKind.drop : _MoveKind.rise);
      } else if (o ~/ cols != i ~/ cols) {
        moves[s.id] = const _Move(_MoveKind.fadeIn);
      } else if (o % cols != i % cols) {
        moves[s.id] = _Move(_MoveKind.slide, (o % cols - i % cols) * (cell.width + T.s3));
      }
    }
    // 보정: 격자 시작보다 아래를 보고 있으면 늘어난 높이만큼(보던 카드가 안 움직임)
    final rowsBefore = (_shown.length + cols - 1) ~/ cols;
    final rowsAfter = (next.length + cols - 1) ~/ cols;
    final pc = PrimaryScrollController.maybeOf(context);
    if (freshNew.isNotEmpty && rowsAfter > rowsBefore && pc != null && pc.hasClients) {
      final pos = pc.position;
      if (pos.pixels > kPlacesTitleBlock + 1) {
        final delta = (rowsAfter - rowsBefore) * (cell.height + T.s3);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (pc.hasClients) pc.position.jumpTo(pc.position.pixels + delta);
        });
      }
    }
    setState(() {
      _shown = next;
      _target = null;
      _moves = moves;
      if (freshNew.isNotEmpty) {
        _scanIds = freshNew;
        _scanT?.cancel();
        _scanT = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _scanIds = {});
        });
      }
    });
    _in.forward(from: 0);
    if (moves.values.any((m) => m.kind == _MoveKind.drop)) _drop.forward(from: 0);
  }

  /// SM1: 그 칸이 화면 밖이면 지금 jumpTo(위 여백 = 칩 줄 + 12). 몰입 보기가 페이지가 멈출 때마다 부른다.
  void ensureVisible(int saveId) {
    final i = _shown.indexWhere((s) => s.id == saveId);
    final pc = PrimaryScrollController.maybeOf(context);
    if (i < 0 || pc == null || !pc.hasClients) return;
    final pos = pc.position;
    final cell = gridCellSize(context);
    final row = i ~/ _cols;
    final top = kPlacesTitleBlock + 52 + row * (cell.height + T.s3);
    final mq = MediaQuery.of(context);
    final visTop = pos.pixels + 52;
    final visBottom = pos.pixels + pos.viewportDimension - (T.tabBar + T.pillGap + mq.padding.bottom);
    if (top >= visTop && top + cell.height <= visBottom) return;
    final to = (top - 52 - T.s3).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    pos.jumpTo(to);
  }

  /// 화면에 보이는 카드(위에서부터, SM6)
  List<(Save, Rect)> visibleCards({int max = 8}) {
    final out = <(Save, Rect)>[];
    final h = MediaQuery.sizeOf(context).height;
    for (final s in _shown) {
      final box = widget.cardKeys[s.id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.bottom <= 0 || r.top >= h) continue;
      out.add((s, r));
    }
    out.sort((a, b) => a.$2.top != b.$2.top ? a.$2.top.compareTo(b.$2.top) : a.$2.left.compareTo(b.$2.left));
    return out.take(max).toList();
  }

  /// 그 카드 칸 사각(화면 전역, 그려져 있을 때만)
  Rect? cardRect(int saveId) {
    final box = widget.cardKeys[saveId]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  bool _onNote(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final c = n.metrics.pixels > 40;
    if (c != _collapsed) {
      _collapsed = c;
      widget.onScroll(c);
    }
    if (n is ScrollStartNotification || n is ScrollUpdateNotification) {
      _activeT?.cancel();
      if (_active != null && n is ScrollUpdateNotification && (n.scrollDelta ?? 0).abs() > 0.5) setState(() => _active = null);
    } else if (n is ScrollEndNotification) {
      _activeT?.cancel();
      _activeT = Timer(const Duration(milliseconds: 300), _pickActive);
    }
    return false;
  }

  void _pickActive() {
    if (!mounted) return;
    final mq = MediaQuery.of(context);
    final top = mq.padding.top + LargeTitleScaffold.headerHeight + 52;
    final bottom = mq.size.height - (T.tabBar + T.pillGap + mq.padding.bottom);
    final mid = mq.size.height / 2;
    int? best;
    var dist = double.infinity;
    for (final s in _shown) {
      final r = cardRect(s.id);
      if (r == null || r.top < top - 0.5 || r.bottom > bottom + 0.5) continue;
      final d = (r.center.dy - mid).abs();
      if (d < dist) {
        dist = d;
        best = s.id;
      }
    }
    if (best != _active) setState(() => _active = best);
  }

  @override
  void dispose() {
    _out.dispose();
    _in.dispose();
    _drop.dispose();
    _enter.dispose();
    _flash.dispose();
    _scanT?.cancel();
    _activeT?.cancel();
    super.dispose();
  }

  Widget _cell(BuildContext context, int i, Save s, Size cell) {
    final relocating = ref.watch(relocatingProvider).isRelocating(s.id);
    final order = _shown;
    Widget card = ReelCard(
      key: ValueKey('card:${s.id}'),
      save: s,
      tripCount: s.tripIds?.length ?? 0,
      relocating: relocating,
      active: _active == s.id,
      heroTag: reelHeroTag(HeroScope.places, s.id),
      onTap: () => widget.onOpen(s, order),
      onLongPress: (r) => widget.onLongPress(s, r, order),
    );
    if (_scanIds.contains(s.id)) {
      card = Stack(
        fit: StackFit.expand,
        children: [card, const IgnorePointer(child: ClipRRect(borderRadius: BorderRadius.all(Radius.circular(T.rReel)), child: ScanLine()))],
      );
    }
    final c = TripinColors.of(context);
    if (_flashIds.contains(s.id)) {
      card = Stack(
        fit: StackFit.expand,
        children: [
          card,
          IgnorePointer(
            child: FadeTransition(
              opacity: ReverseAnimation(_flash),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(T.rReel),
                  border: Border.all(color: c.accentSoft, width: 2),
                ),
              ),
            ),
          ),
        ],
      );
    }
    Widget out = card;
    final m = _moves[s.id];
    if (m != null) {
      switch (m.kind) {
        case _MoveKind.shrinkOut:
          out = AnimatedBuilder(
            animation: _out,
            child: FadeTransition(opacity: ReverseAnimation(_out), child: out),
            builder: (context, child) => Transform.scale(scale: 1 - 0.06 * Ease.out.transform(_out.value), child: child),
          );
        case _MoveKind.fadeOut:
          out = FadeTransition(opacity: ReverseAnimation(_out), child: out);
        case _MoveKind.slide:
          out = AnimatedBuilder(
            animation: _in,
            child: out,
            builder: (context, child) => Transform.translate(offset: Offset(m.dx * (1 - Ease.out.transform(_in.value)), 0), child: child),
          );
        case _MoveKind.fadeIn:
          out = FadeTransition(opacity: CurvedAnimation(parent: _in, curve: const Interval(0, 0.6)), child: out);
        case _MoveKind.rise:
          out = AnimatedBuilder(
            animation: _in,
            child: FadeTransition(opacity: _in, child: out),
            builder: (context, child) => Transform.translate(offset: Offset(0, 8 * (1 - Ease.out.transform(_in.value))), child: child),
          );
        case _MoveKind.drop:
          out = AnimatedBuilder(
            animation: _drop,
            child: FadeTransition(opacity: _MapAnim(_drop, (v) => (v * 4).clamp(0.0, 1.0)), child: out),
            builder: (context, child) => Transform.translate(offset: Offset(0, -40 * (1 - _popCurve.transform(_drop.value))), child: child),
          );
      }
    } else if (_enter.isAnimating || (_enter.value < 1 && _entered)) {
      final delay = Stagger.of(i).inMilliseconds;
      final total = _enter.duration!.inMilliseconds;
      final span = _enterCurve.duration.inMilliseconds;
      double q(double v) => ((v * total - delay) / span).clamp(0.0, 1.0);
      out = AnimatedBuilder(
        animation: _enter,
        child: FadeTransition(opacity: _MapAnim(_enter, (v) => (q(v) * 3).clamp(0.0, 1.0)), child: out),
        builder: (context, child) => Transform.translate(offset: Offset(0, 24 * (1 - _enterCurve.transform(q(_enter.value)))), child: child),
      );
    }
    return KeyedSubtree(
      key: widget.cardKeys.putIfAbsent(s.id, () => GlobalKey(debugLabel: 'cell:${s.id}')),
      child: ValueListenableBuilder<Set<int>>(
        valueListenable: widget.hidden,
        child: RepaintBoundary(child: out),
        builder: (context, hidden, child) => Visibility(
          visible: !hidden.contains(s.id),
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: child!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final d = widget.data;
    final cols = _cols;
    final cell = gridCellSize(context);
    final slivers = <Widget>[];
    if (!d.loaded) {
      if (d.error != null) {
        slivers.add(SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s4),
            child: ErrorView(d.error!, retry: widget.onRefresh, inlineTitle: '장소를 불러오지 못했어요', minHeight: 300),
          ),
        ));
      } else {
        slivers.add(SliverToBoxAdapter(
          child: DelayedSkeleton(
            loading: true,
            skeleton: Padding(padding: const EdgeInsets.only(top: T.s4), child: SkeletonScope(child: SkReelGrid(4, columns: cols))),
            child: const SizedBox.shrink(),
          ),
        ));
      }
    } else if (d.empty) {
      slivers.add(SliverFillRemaining(
        hasScrollBody: false,
        // 바닥 버튼(CtaBar)이 떠 있는 알약 위에 오게(알약 64 + 사이 8 + 8)
        child: Padding(
          padding: const EdgeInsets.only(bottom: T.tabBar + T.pillGap + T.s2),
          child: PlacesEmpty(saves: d.saves!, onConnect: widget.onConnect, play: widget.play),
        ),
      ));
    } else if (_shown.isEmpty && d.visible.isEmpty) {
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s4, T.gutter, 0),
          child: StatusView(
            mode: StatusMode.inline,
            title: '조건에 맞는 장소가 없어요',
            action: StatusAction('전체 보기', widget.onClearFilter),
            minHeight: 240,
          ),
        ),
      ));
    } else {
      slivers.add(SliverPadding(
        padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, 0),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: T.s3,
            crossAxisSpacing: T.s3,
            mainAxisExtent: cell.height,
          ),
          itemCount: _shown.length,
          itemBuilder: (context, i) => _cell(context, i, _shown[i], cell),
        ),
      ));
    }
    if (d.loaded && d.noPlace.isNotEmpty && d.saves!.isNotEmpty) {
      final np = d.noPlace;
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: T.s6),
          child: ListRow(
            leading: SizedBox(
              width: T.thumbS.width + math.min(np.length - 1, 2) * 14,
              height: T.thumbS.height,
              child: Stack(
                children: [
                  for (var k = math.min(np.length, 3) - 1; k >= 0; k--)
                    Positioned(
                      left: k * 14.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(T.thumbS.width * 0.18 + 1),
                          border: Border.all(color: c.bg, width: 1.5),
                        ),
                        child: ReelThumb(save: np[k], size: ThumbSize.s, heroTag: reelHeroTag(kNoPlaceHeroScope, np[k].id)),
                      ),
                    ),
                ],
              ),
            ),
            title: '장소 없는 릴스 ${np.length}개',
            trailing: TripinIcon(TI.chevronRight, size: 20, color: c.text3),
            onTap: () => widget.onOpenNoPlace(np),
            semanticsLabel: '장소 없는 릴스 ${np.length}개',
          ),
        ),
      ));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onNote,
      child: LargeTitleScaffold(
        title: FadeTransition(
          opacity: widget.titleOpacity,
          child: DefaultTextStyle.merge(style: t.hero.copyWith(color: c.text1), child: PlacesTitle(saves: d.saves)),
        ),
        smallTitle: const SizedBox.shrink(),
        subtitle: FadeTransition(
          opacity: widget.titleOpacity,
          child: PlacesLinkLine(saves: d.saves, onConnect: widget.onConnect),
        ),
        pinned: d.loaded && !d.empty ? widget.chips : null,
        onRefresh: widget.onRefresh,
        slivers: slivers,
      ),
    );
  }
}

/// 부모 애니메이션 값을 함수로 바꾼 것(FadeTransition에 넘김 — Opacity 위젯을 쓰지 않으려고)
class _MapAnim extends Animation<double> with AnimationWithParentMixin<double> {
  _MapAnim(this.parent, this.fn);
  @override
  final Animation<double> parent;
  final double Function(double v) fn;

  @override
  double get value => fn(parent.value);
}
