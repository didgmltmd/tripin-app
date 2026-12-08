// M1 ⋯·미리보기 메뉴 · P3 이름 고치기 · P4 여행에서 빼기 · P5 여행 고르기 + SM3 담기 흐름(명세 §7 M1·P3·P4·P5, §8.2 SM3, W2).
// 서명(§11.2)은 그대로: showPlaceMenu · showPickTrip · promptPlaceName · confirmRemovePlace.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/route_watch.dart';
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/graphics/ticket/mini_ticket.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/reel/reel_thumb.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/sheets/confirm_sheet.dart';
import '../../ui/sheets/pill_menu.dart';
import '../../ui/sheets/preview_menu.dart';
import '../../ui/sheets/prompt_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';
import '../../util/clock.dart';
import '../../util/format.dart' show reelPlaceName;
import '../places/filters.dart' show isPlace;
import '../trip_new/open_new_trip.dart';
import '../viewer/open_viewer.dart' show openViewer;
import '../viewer/save_contexts.dart' show NotPlaceViewerContext, SaveViewerContext, saveMenuEntries;
import '../viewer/viewer_context.dart';

// ---------------------------------------------------------------------------
// WidgetRef 얻기(시트 함수는 BuildContext만 받는다 — Consumer 안 context면 그대로, 아니면 컨테이너로 읽기만)
// ---------------------------------------------------------------------------

WidgetRef refOf(BuildContext context) => context is WidgetRef ? context as WidgetRef : _ContainerRef(context);

class _ContainerRef implements WidgetRef {
  _ContainerRef(this.context);

  @override
  final BuildContext context;

  ProviderContainer get _c => ProviderScope.containerOf(context, listen: false);

  @override
  V watch<V>(ProviderListenable<V> provider) => _c.read(provider);

  @override
  V read<V>(ProviderListenable<V> provider) => _c.read(provider);

  @override
  bool exists(ProviderBase<Object?> provider) => _c.exists(provider);

  @override
  void listen<V>(ProviderListenable<V> provider, void Function(V? previous, V next) listener, {void Function(Object error, StackTrace stackTrace)? onError}) =>
      _c.listen<V>(provider, listener, onError: onError);

  @override
  ProviderSubscription<V> listenManual<V>(ProviderListenable<V> provider, void Function(V? previous, V next) listener,
          {void Function(Object error, StackTrace stackTrace)? onError, bool fireImmediately = false}) =>
      _c.listen<V>(provider, listener, onError: onError, fireImmediately: fireImmediately);

  @override
  S refresh<S>(Refreshable<S> provider) => _c.refresh(provider);

  @override
  void invalidate(ProviderOrFamily provider) => _c.invalidate(provider);
}

Rect? rectOfKey(GlobalKey? k) {
  final box = k?.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// 캐시에 있는 가장 새 저장(메뉴·이름 고치기가 열 때 읽음)
Save latestSave(BuildContext context, Save save) {
  try {
    final c = ProviderScope.containerOf(context, listen: false).read(cacheProvider);
    final mine = c.peek<List<Save>>(ResKey.saves);
    for (final s in mine ?? const <Save>[]) {
      if (s.id == save.id) return s;
    }
    for (final (_, d) in c.tripsInCache()) {
      for (final p in d.places) {
        if (p.save.id == save.id) return p.save;
      }
    }
  } catch (_) {}
  return save;
}

// ---------------------------------------------------------------------------
// M1 ⋯ 메뉴·미리보기 메뉴
// ---------------------------------------------------------------------------

/// ⋯ 메뉴(previewFrom이 있으면 그 카드를 들어 올린 미리보기 메뉴 — medium 햅틱은 꾹을 인식한 쪽이 냄).
Future<void> showPlaceMenu(BuildContext context, ViewerContext ctx, ViewerItem item, {Rect? previewFrom}) {
  final ref = refOf(context);
  final entries = ctx is SaveViewerContext || ctx is NotPlaceViewerContext
      ? saveMenuEntries(context, ctx, item, cardRect: previewFrom, addToTrip: ctx is SaveViewerContext)
      : ctx.menu(context, ref, item);
  if (previewFrom == null) return showPillMenu(context, entries: entries);
  final save = item.save;
  return showPreviewMenu(
    context,
    preview: ReelCard(save: save, active: true, tripCount: save.tripIds?.length ?? 0),
    from: previewFrom,
    entries: entries,
    onPreviewTap: () {
      final items = ctx.items(ref);
      final i = items.indexWhere((x) => x.key == item.key);
      if (i >= 0 && context.mounted) unawaited(openViewer(context, ctx, initialIndex: i));
    },
  );
}

// ---------------------------------------------------------------------------
// P3 이름 고치기 · 되돌리기
// ---------------------------------------------------------------------------

/// P3 이름 고치기: [저장] 기다림 → confirmPlace → 성공 시 이름을 돌려주고 닫힘(§7.0)
Future<String?> promptPlaceName(BuildContext context, Save save) {
  final container = ProviderScope.containerOf(context, listen: false);
  final s = latestSave(context, save);
  final found = s.place.status == PlaceStatus.found;
  return showPromptSheet(
    context,
    title: '어떤 장소인가요?',
    sub: '가게 이름과 지점을 적어 주세요.',
    label: '장소 이름',
    placeholder: '예) 규카츠 모토무라 시부야점',
    initial: s.placeConfirmed ?? s.placeGuess ?? '',
    max: 60,
    warning: found ? '이름을 바꾸면 위치를 다시 찾아요. 못 찾으면 지도에서 빠질 수 있어요.' : null,
    onSubmit: (v) => container.read(actionsProvider).confirmPlace(s.id, v),
  );
}

/// 이름 고치기 흐름(P3 + 성공 토스트 '‘{이름}’ 이름으로 다시 찾아볼게요' + light)
Future<void> renamePlace(BuildContext context, Save save) async {
  final name = await promptPlaceName(context, save);
  if (name == null || name.trim().isEmpty) return;
  Haptics.light();
  toast('‘${name.trim()}’ 이름으로 다시 찾아볼게요');
}

/// ⋯ '캡션에서 찾은 이름으로 되돌리기': confirmPlace(null)
Future<void> revertPlaceName(BuildContext context, Save save) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final ok = await runAction(context, () => container.read(actionsProvider).confirmPlace(save.id, null), successHaptic: Haptic.light);
  if (ok) toast('캡션에서 찾은 이름으로 다시 찾아볼게요');
}

// ---------------------------------------------------------------------------
// P4 여행에서 빼기
// ---------------------------------------------------------------------------

/// P4: [빼기] 기다림 → onConfirm(removeTripPlace) → 성공 뒤 닫힘 → 토스트 '여행에서 뺐어요'(light).
/// 실패는 확인 시트가 열린 채 토스트 + error(시트가 냄). 열린 V1·V2를 닫고 행을 접는 것은 부른 쪽(W4)이 한다.
Future<bool> confirmRemovePlace(BuildContext context, {required Future<void> Function() onConfirm}) async {
  final ok = await showConfirmSheet(
    context,
    title: '여행에서 뺄까요?',
    sub: '모든 멤버의 투표도 함께 사라져요.',
    confirm: '빼기',
    danger: true,
    onConfirm: onConfirm,
  );
  if (ok) {
    Haptics.light();
    toast('여행에서 뺐어요');
  }
  return ok;
}

// ---------------------------------------------------------------------------
// SM3 담기 — 핀이 튀어나와 티켓에 꽂힌다
// ---------------------------------------------------------------------------

/// SM3 시작(V1 두 번 누름·레일 [담기]·V2 바닥 버튼·M1 줄): 장소 없음이면 warning + 토스트,
/// 아니면 핀이 fromPoint(또는 fromKey 버튼 가운데)에서 튀어나오고 120ms 뒤 P5.
Future<void> startAddToTrip(BuildContext context, Save save, {Offset? fromPoint, GlobalKey? fromKey, bool doubleTap = false}) async {
  final s = latestSave(context, save);
  if (!isPlace(s)) {
    Haptics.warning();
    toast('장소를 찾으면 여행에 담을 수 있어요');
    return;
  }
  final from = fromPoint ?? rectOfKey(fromKey)?.center;
  await showPickTrip(context, s, pinFrom: from);
}

/// 핀 크기(브랜드 40)
const double kAddPinSize = 40;

/// SM3 핀이 튀어나온 뒤 P5 시트가 열리기까지(누른 순간부터 — 여행 목록을 받느라 쓴 시간도 여기에 든다)
const kAddPinLead = Duration(milliseconds: 120);

/// SM3 핀 하나(FlightHost 위 긴 비행 — 튀어나옴 → 시트 위 가운데로 → 까딱이며 기다림 → 그루터기로 호 비행 / 사라짐)
class AddPin {
  AddPin._(this._host, this._from, this._wait);

  final FlightHostState _host;
  final Offset _from;
  Offset _wait;

  /// 기다리는 자리(시트 위 가운데) — 시트 높이가 정해지면 다시 잡는다
  set waitAt(Offset p) => _wait = p;
  late final Flight _flight;

  /// 긴 비행의 길이(ms) — 시각은 비행 진행값(t × 길이)으로 잰다(프레임 시각과 같은 시계)
  static const double _spanMs = 10 * 60 * 1000;
  double _nowMs = 0;

  // 단계 시각(ms, 비행 시작 기준)
  double? _flyAt;
  Offset? _flyFrom;
  Offset? _flyTo;
  double? _vanishAt;
  double? _bounceAt;
  Offset _last = Offset.zero;
  bool _done = false;
  final Completer<void> _landed = Completer<void>();

  static final SpringCurve _pop = SpringCurve(Springs.pop);
  static const double _riseMs = 120, _moveMs = 300, _arcMs = 450, _vanishMs = 150;

  /// 시작(움직임 줄이기·호스트 없음이면 null — 핀 없이 시트만)
  static AddPin? start(BuildContext context, {required Offset from, required Offset waitAt}) {
    final host = FlightHost.current;
    if (host == null || reduceMotion(context)) return null;
    final p = AddPin._(host, from, waitAt);
    p._launch();
    return p;
  }

  double get _ms => _nowMs;

  void _launch() {
    _flight = Flight(
      kind: 'sm3-pin',
      duration: const Duration(milliseconds: 600000),
      onDone: _end,
      onJump: () {
        final was = _done;
        _end();
        if (!was && _flyAt == null) scheduleMicrotask(_launchVanish);
      },
      builder: (context, t) {
        _nowMs = t * _spanMs;
        return _draw(context);
      },
    );
    unawaited(_host.launch(_flight));
  }

  void _end() {
    _done = true;
    if (!_landed.isCompleted) _landed.complete();
  }

  /// 시트가 닫힌 뒤 따로 150ms 사라짐(라우트 바뀜으로 긴 비행이 점프됐을 때)
  void _launchVanish() {
    final at = _last;
    if (at == Offset.zero || !_host.mounted || !identical(FlightHost.current, _host)) return;
    unawaited(_host.launch(
      Flight(
        kind: 'sm3-vanish',
        duration: const Duration(milliseconds: 150),
        builder: (context, t) => _pin(at, (1 - 0.6 * t), 1 - t),
      ),
    ));
  }

  Widget? _draw(BuildContext context) {
    final ms = _ms;
    Offset p;
    var scale = 1.0;
    var opacity = 1.0;
    var ripple = -1.0;
    if (_vanishAt != null) {
      final q = ((ms - _vanishAt!) / _vanishMs).clamp(0.0, 1.0);
      p = _last;
      scale = 1 - 0.6 * q;
      opacity = 1 - q;
      if (q >= 1) {
        scheduleMicrotask(() => _host.jumpFlight(_flight));
        return null;
      }
      return _pin(p, scale, opacity);
    }
    if (_flyAt != null) {
      final q = Ease.inOut.transform(((ms - _flyAt!) / _arcMs).clamp(0.0, 1.0));
      final a = _flyFrom!, b = _flyTo!;
      final mid = Offset.lerp(a, b, 0.5)!;
      final ctl = mid - Offset(0, (b - a).distance * 0.35);
      final u = 1 - q;
      p = a * (u * u) + ctl * (2 * u * q) + b * (q * q);
      scale = 1 - 0.3 * q;
      if (q >= 1) {
        scheduleMicrotask(() {
          if (!_landed.isCompleted) _landed.complete();
          _host.jumpFlight(_flight);
        });
      }
      _last = p;
      return _pin(p, scale, opacity);
    }
    if (ms < _riseMs) {
      p = _from - Offset(0, 12 * Ease.out.transform(ms / _riseMs));
      scale = _pop.transform((ms / _pop.duration.inMilliseconds).clamp(0.0, 1.0)) * 1.0;
      ripple = ms / 350;
    } else if (ms < _riseMs + _moveMs) {
      final q = Ease.out.transform((ms - _riseMs) / _moveMs);
      p = Offset.lerp(_from - const Offset(0, 12), _wait, q)!;
      scale = _pop.transform((ms / _pop.duration.inMilliseconds).clamp(0.0, 1.0));
      ripple = ms / 350;
    } else {
      final bob = math.sin((ms - _riseMs - _moveMs) / 1200 * 2 * math.pi) * 4;
      p = _wait + Offset(0, bob);
      if (_bounceAt != null) {
        final q = ((ms - _bounceAt!) / 400).clamp(0.0, 1.0);
        scale = 1 + 0.15 * math.sin(q * math.pi) * (1 - q);
      }
    }
    _last = p;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (ripple >= 0 && ripple < 1) _ripple(_from, ripple),
        _pin(p, scale, opacity),
      ],
    );
  }

  Widget _ripple(Offset at, double q) => Positioned(
        left: at.dx - 24,
        top: at.dy - 24,
        width: 48,
        height: 48,
        child: _Ring(q: q),
      );

  /// p = 핀 가운데
  Widget _pin(Offset p, double scale, double opacity) {
    final box = pinBoxSize(PinKind.brand, kAddPinSize);
    return Positioned(
      left: p.dx - box.width / 2,
      top: p.dy - box.height / 2,
      width: box.width,
      height: box.height,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.scale(scale: scale, child: const PinGlyph(kind: PinKind.brand, size: kAddPinSize)),
      ),
    );
  }

  /// 성공: 그 티켓 그루터기로 호 비행(450ms) → 닿으면 끝
  Future<void> flyTo(Offset target) {
    if (_done) return Future.value();
    _flyFrom = _last == Offset.zero ? _wait : _last;
    _flyTo = target;
    _flyAt = _ms;
    return _landed.future;
  }

  /// 시트를 그냥 닫음: 0.4배로 줄며 150ms 사라짐
  void vanish() {
    if (_done || _flyAt != null) return;
    _vanishAt = _ms;
  }

  /// 실패: 핀이 제자리에서 튕김(Springs.pop 근사)
  void failBack() {
    if (_done) return;
    _bounceAt = _ms;
  }

  /// 끝(점프)
  void dispose() {
    if (!_done) _host.jumpFlight(_flight);
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.q});
  final double q;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return CustomPaint(painter: _RingPainter(q, c.accent));
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.q, this.color);
  final double q;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final e = Ease.out.transform(q.clamp(0.0, 1.0));
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: (1 - e) * 0.6);
    canvas.drawOval(Rect.fromCenter(center: size.center(Offset.zero).translate(0, 18), width: 12 + 36 * e, height: (12 + 36 * e) * 0.35), p);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.q != q;
}

// ---------------------------------------------------------------------------
// P5 여행 고르기
// ---------------------------------------------------------------------------

const double _kPickHead = 96, _kTicketRow = 80 + 8, _kPickPad = 24;

/// P5 높이 = min(머리 96 + 미니 티켓 (80+8) × min(여행 수 + 1, 4) + 24, maxSheetH) — 열 때 한 번 정하고 고정
double pickTripHeight(BuildContext context, int tripCount) =>
    math.min(_kPickHead + _kTicketRow * math.min(tripCount + 1, 4) + _kPickPad, maxSheetHeight(context));

/// P5 여행 고르기. pinFrom이 있으면 SM3 핀이 그 자리에서 튀어나와 시트 위 가운데에서 기다린다.
Future<void> showPickTrip(BuildContext context, Save save, {Offset? pinFrom}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final cache = container.read(cacheProvider);
  final geo = SheetGeometry.of(MediaQuery.of(context));
  final width = MediaQuery.sizeOf(context).width;
  Offset waitFor(double h) => Offset(width / 2, geo.bottom - (geo.heightFor(SheetHeight.fixed(h)) ?? h) - 36);
  var cached = cache.peek<List<Trip>>(ResKey.trips);
  // SM3: 핀은 누른 순간 튀어나오고, 120ms 뒤 시트가 열린다 — 앱 시계로 잰다(시험에서는 가짜 시간, 기기 부하와 무관)
  final pressedAt = AppClock.now();
  final pin = pinFrom == null ? null : AddPin.start(context, from: pinFrom, waitAt: waitFor(pickTripHeight(context, cached?.length ?? 3)));
  if (cached == null) {
    // 높이는 여행 수로 한 번 정한다 — 캐시가 비면 핀이 튀어나오는 동안(최대 300ms) 받아 본다(못 받으면 3줄)
    try {
      cached = await cache.load<List<Trip>>(ResKey.trips).timeout(const Duration(milliseconds: 300));
    } catch (_) {}
  }
  if (!context.mounted) {
    pin?.dispose();
    return;
  }
  final height = pickTripHeight(context, cached?.length ?? 3);
  pin?.waitAt = waitFor(height);
  final left = AppClock.remaining(pressedAt, kAddPinLead);
  if (pin != null && left > Duration.zero) await Future<void>.delayed(left);
  if (!context.mounted) {
    pin?.dispose();
    return;
  }
  RouteWatch.keepFlights(); // 기다리는 핀이 시트 열림(라우트 바뀜)에 점프하지 않게
  final done = await showSheet<bool>(
    context,
    height: SheetHeight.fixed(height),
    semanticsLabel: '어느 여행에 담을까요?',
    builder: (sheetCtx) => PickTripBody(save: save, pin: pin, outer: context, initialCount: cached?.length),
  );
  if (done != true) pin?.vanish();
}

class PickTripBody extends ConsumerStatefulWidget {
  const PickTripBody({super.key, required this.save, required this.pin, required this.outer, this.initialCount});

  final Save save;
  final AddPin? pin;

  /// 시트를 연 화면의 context(새 여행 만들기를 이어서 열 때)
  final BuildContext outer;
  final int? initialCount;

  @override
  ConsumerState<PickTripBody> createState() => _PickTripBodyState();
}

class _PickTripBodyState extends ConsumerState<PickTripBody> {
  int? _busy;
  int? _stamped;
  bool _closing = false;
  final Map<int, GlobalKey> _rows = {};
  final GlobalKey _slot = GlobalKey();

  GlobalKey _rowKey(int id) => _rows.putIfAbsent(id, () => GlobalKey(debugLabel: 'pick:$id'));

  Future<void> _pick(Trip trip) async {
    if (_busy != null || _stamped != null || _closing) return;
    setState(() => _busy = trip.id);
    try {
      await ref.read(actionsProvider).addToTrip(widget.save.id, trip.id);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      widget.pin?.failBack();
      reportActionError(e);
      return;
    }
    if (!mounted) return;
    final rect = rectOfKey(_rowKey(trip.id));
    final pin = widget.pin;
    if (pin != null && rect != null) {
      setState(() => _busy = null);
      await pin.flyTo(Offset(rect.right - 36, rect.center.dy));
      if (!mounted) return;
    }
    setState(() {
      _busy = null;
      _stamped = trip.id;
    });
    if (reduceMotion(context)) Haptics.success();
    await Future<void>.delayed(const Duration(milliseconds: 120 + 300));
    if (!mounted) return;
    _closing = true;
    SheetScope.close<bool>(context, true);
    toast('${trip.title}에 담았어요', tone: ToastTone.success);
  }

  void _newTrip() {
    final rect = rectOfKey(_slot);
    final outer = widget.outer;
    final save = widget.save;
    SheetScope.close<bool>(context, false);
    if (!outer.mounted) return;
    unawaited(openNewTrip(
      outer,
      addSaveId: save.id,
      from: rect,
      onCancelAtFirst: () {
        if (outer.mounted) unawaited(showPickTrip(outer, save));
      },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final res = ref.watch(tripsProvider);
    final saves = ref.watch(cachedSavesProvider);
    final live = saves?.where((s) => s.id == widget.save.id).firstOrNull ?? widget.save;
    final inTrips = {...?live.tripIds};
    final trips = res.data;
    final none = trips != null && trips.isEmpty;
    final name = reelPlaceName(live) ?? live.title;

    final head = SheetDragArea(
      child: SizedBox(
        height: _kPickHead,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s5, T.s2, T.s3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ReelThumb(save: live, size: ThumbSize.s),
              const SizedBox(width: T.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(none ? '아직 여행이 없어요' : '어느 여행에 담을까요?',
                          style: t.title2.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text(name, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Widget body;
    if (trips == null) {
      if (res.error != null) {
        body = Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: ErrorView(res.error!, retry: () => ref.read(tripsProvider.notifier).refresh(), inlineTitle: '여행 목록을 불러오지 못했어요'),
        );
      } else {
        final n = widget.initialCount ?? 3;
        body = SkeletonScope(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, _kPickPad),
            physics: const ClampingScrollPhysics(),
            children: [
              for (var i = 0; i < math.max(1, math.min(n, 4)); i++)
                const Padding(padding: EdgeInsets.only(bottom: T.s2), child: SkBox(h: 80, r: T.rLg)),
            ],
          ),
        );
      }
    } else if (none) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, _kPickPad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('여행을 만들면 이 장소를 바로 담아 둘게요.', style: t.body2.copyWith(color: c.text2)),
            const SizedBox(height: T.s3),
            KeyedSubtree(key: _slot, child: TButton('새 여행 만들기', size: TButtonSize.m, full: true, onPressed: _newTrip)),
          ],
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, _kPickPad),
        physics: const ClampingScrollPhysics(),
        children: [
          for (final trip in trips)
            Padding(
              key: _rowKey(trip.id),
              padding: const EdgeInsets.only(bottom: T.s2),
              child: _TicketRow(
                trip: trip,
                added: inTrips.contains(trip.id) && _stamped != trip.id,
                busy: _busy == trip.id,
                stamped: _stamped == trip.id,
                onTap: inTrips.contains(trip.id) && _stamped != trip.id ? null : () => _pick(trip),
              ),
            ),
          KeyedSubtree(key: _slot, child: _MiniSlot(onTap: _newTrip)),
        ],
      );
    }
    return AbsorbPointer(
      absorbing: _busy != null || _closing,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [head, Expanded(child: body)],
      ),
    );
  }
}

/// 미니 티켓 한 줄 + 기다림(그루터기 점 세 개)·도장('담김' 28 쾅)
class _TicketRow extends StatelessWidget {
  const _TicketRow({required this.trip, required this.added, required this.busy, required this.stamped, this.onTap});

  final Trip trip;
  final bool added;
  final bool busy;
  final bool stamped;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final stub = busy || stamped;
    return Stack(
      children: [
        MiniTicket(trip: trip, added: added, onTap: busy || stamped ? null : onTap),
        if (stub)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 72,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
                ),
                child: Center(
                  child: busy
                      ? WaitDots(color: c.text2, semanticsLabel: '담는 중')
                      : const PassportStamp(text: '담김', mark: StampMark.check, size: 28, play: true, onStamp: Haptics.success),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 점선 미니 슬롯 '+ 새 여행 만들기'(80)
class _MiniSlot extends StatelessWidget {
  const _MiniSlot({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      semanticsLabel: '새 여행 만들기',
      child: ExcludeSemantics(
        child: CustomPaint(
          painter: _DashedRRect(color: c.lineStrong, radius: T.rLg),
          child: SizedBox(
            height: 80,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: TripinIcon(TI.plus, size: 20, color: c.text1),
                ),
                const SizedBox(width: T.s2),
                Text('새 여행 만들기', style: t.body2Strong.copyWith(color: c.text1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRRect extends CustomPainter {
  _DashedRRect({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.75), Radius.circular(radius));
    final path = Path()..addRRect(rr);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect old) => old.color != color;
}
