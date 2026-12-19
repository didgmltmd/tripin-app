// V1 몰입 보기 화면(명세 §7 V1, W2). 맥락(ViewerContext)이 내용을 공급하고 이 화면이 넘기기·Hero·위 줄·슬롯을 그린다.
// - 바탕 검정(viewerBg), 사진이 상태 표시줄 밑까지 — 상태 표시줄은 밝은 글자(StatusBarRegion.viewer, 라우트 틀의 base 영역 안에서만). 글자 배율 상한 1.6.
// - 세로 넘기기 PageView: Springs.page 스냅(튐 없음), 끝에서 더 넘기면 고무줄 0.35배.
// - 위 줄(y = 위 안전 영역 + 14, 높이 44): ← 44 · topCenter · topTrailing(88×44, 늘 잡혀 있음) / 그 아래 topExtra 40(있을 때) / 그 아래 오프라인 띠.
//   토스트는 그 아래에서 내려온다(ToastAnchor fromTop).
// - 덮개·레일·막대는 Hero가 끝난 뒤 150ms 페이드 인, 닫기(뒤로·손가락 뒤로 가기)가 시작되면 바로 숨음. 위에 장소 면이 덮이면 150ms에 사라짐(SM18).
// - ViewerControls: pointerDown(화면 전체 Listener) · nextIfIdle(VoiceOver면 아무것도 안 함) · next·prev·jumpTo·close.
// - 페이지가 멈출 때마다 ctx.onSettled + onClosingTo(saveId)(SM1 — 아래 격자가 그 칸이 화면 밖이면 그때 jumpTo).
// - 미리 받기: 지금 ±1 장의 첫 프레임을 precacheImage(화면 폭 디코드) + 다음 장의 영상 파일(ReelVideoStore.prefetch).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/poll/poll_scope.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_video_store.dart';
import '../../ui/reel/session_image.dart';
import '../../ui/theme/theme.dart' show StatusBarRegion;
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/icon_btn.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/toast.dart';
import 'viewer_context.dart';
import 'viewer_page.dart';

/// 위 줄 위 끝(위 안전 영역 + 14)
double viewerTopRowY(BuildContext context) => MediaQuery.paddingOf(context).top + 14;

/// 페이지 스냅: Springs.page(감쇠비 1.0 — 튐 없음) + 끝에서 고무줄 0.35배
class ReelPagePhysics extends PageScrollPhysics {
  const ReelPagePhysics({super.parent});

  @override
  ReelPagePhysics applyTo(ScrollPhysics? ancestor) => ReelPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => Springs.page;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final out = position.pixels < position.minScrollExtent || position.pixels > position.maxScrollExtent;
    final goingOut = (offset > 0 && position.pixels <= position.minScrollExtent) || (offset < 0 && position.pixels >= position.maxScrollExtent);
    return out || goingOut ? offset * 0.35 : offset;
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) => 0; // 고무줄(넘어간 만큼 허용 — 놓으면 스프링으로 돌아옴)
}

class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key, required this.ctx, required this.initialIndex, this.onClosingTo});

  final ViewerContext ctx;
  final int initialIndex;
  final ValueChanged<int>? onClosingTo;

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> with TickerProviderStateMixin implements ViewerControls {
  late final PageController _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  int _count = 0;
  final ValueNotifier<bool> _down = ValueNotifier(false);
  final Set<int> _pointers = {};
  Timer? _idle;
  late final AnimationController _chrome = AnimationController(vsync: this, duration: Dur.fast);
  ModalRoute<Object?>? _route;
  Animation<double>? _routeAnim;
  Animation<double>? _cover;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _settled(_index));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _routeAnim?.removeStatusListener(_onRouteStatus);
      _routeAnim?.removeListener(_onRouteValue);
      _route = route;
      _routeAnim = route?.animation;
      _cover = route?.secondaryAnimation;
      _routeAnim?.addStatusListener(_onRouteStatus);
      _routeAnim?.addListener(_onRouteValue);
      // 첫 빌드 순간에는 상태가 잠깐 completed로 보이다가 곧 forward가 온다 — 한 프레임 뒤에도 완료면(이미 열린 화면) 바로 보인다
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final a = _routeAnim;
        if (!mounted) return;
        if (a == null || (a.status == AnimationStatus.completed && !_chrome.isAnimating)) _chrome.value = 1;
      });
    }
  }

  void _onRouteStatus(AnimationStatus s) {
    if (!mounted) return;
    if (s == AnimationStatus.completed) {
      if (reduceMotion(context)) {
        _chrome.value = 1;
      } else {
        _chrome.forward();
      }
    } else {
      // 열리는 중(Hero가 나는 동안)·닫히는 중에는 덮개·레일·막대를 숨긴다
      _chrome.value = 0;
    }
  }

  void _onRouteValue() {
    final nav = _route?.navigator;
    if (nav != null && nav.userGestureInProgress && (_routeAnim?.value ?? 1) < 1) _chrome.value = 0;
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_onRouteStatus);
    _routeAnim?.removeListener(_onRouteValue);
    _idle?.cancel();
    _pages.dispose();
    _down.dispose();
    _chrome.dispose();
    super.dispose();
  }

  // ---------- ViewerControls ----------

  @override
  int get index => _index;

  @override
  int get count => _count;

  @override
  ValueListenable<bool> get pointerDown => _down;

  @override
  void next() => _go(_index + 1);

  @override
  void prev() => _go(_index - 1);

  @override
  void jumpTo(int i) {
    if (!_pages.hasClients || _count == 0) return;
    _pages.jumpToPage(i.clamp(0, _count - 1));
  }

  @override
  Future<void> close() => Navigator.of(context).maybePop();

  @override
  void nextIfIdle(Duration after) {
    _idle?.cancel();
    if (MediaQuery.accessibleNavigationOf(context)) return;
    final at = _index;
    _idle = Timer(after, () {
      if (!mounted || _down.value || _index != at) return;
      next();
    });
  }

  void _go(int i) {
    if (!_pages.hasClients || _count == 0) return;
    final to = i.clamp(0, _count - 1);
    if (to == _index) return;
    if (reduceMotion(context)) {
      _pages.jumpToPage(to);
    } else {
      final ms = springSettle(Springs.page).inMilliseconds;
      _pages.animateToPage(to, duration: Duration(milliseconds: ms.clamp(250, 400)), curve: SpringCurve(Springs.page));
    }
  }

  /// 마지막으로 멈춘 장(같은 장에 다시 멈추면 알리지 않음)
  int? _lastSettled;

  void _settled(int i) {
    if (!mounted) return;
    final items = widget.ctx.items(ref);
    if (i < 0 || i >= items.length || i == _lastSettled) return;
    _lastSettled = i;
    widget.ctx.onSettled(context, items[i], i);
    widget.onClosingTo?.call(items[i].save.id);
    _precache(items, i);
  }

  void _precache(List<ViewerItem> items, int i) {
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    for (final j in [i - 1, i + 1]) {
      if (j < 0 || j >= items.length) continue;
      final f = items[j].save.frames;
      if (f.isEmpty || SessionImage.recentlyFailed(f.first)) continue;
      unawaited(precacheImage(SessionImage(f.first, width: size.width, dpr: dpr), context, onError: (_, _) {}));
    }
    // 다음 장의 영상은 미리 받아 둔다(넘기자마자 재생). 이전 장은 방금 본 것이라 이미 있다.
    if (i + 1 < items.length) ReelVideoStore.prefetch(items[i + 1].save.videoUrl);
  }

  void _onPageChanged(int i) {
    _idle?.cancel();
    setState(() => _index = i);
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollEndNotification && n.depth == 0) {
      final p = _pages.hasClients ? (_pages.page ?? _index.toDouble()) : _index.toDouble();
      final i = p.round();
      if ((p - i).abs() < 0.01) _settled(i);
    }
    return false;
  }

  void _pointer(PointerEvent e, bool down) {
    if (down) {
      _pointers.add(e.pointer);
      _idle?.cancel();
    } else {
      _pointers.remove(e.pointer);
    }
    _down.value = _pointers.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final ctx = widget.ctx;
    final items = ctx.items(ref);
    final end = ctx.endCard(context, ref, this);
    _count = items.length + (end != null ? 1 : 0);
    if (_count > 0 && _index >= _count) _index = _count - 1;
    final onItem = _index < items.length;
    final item = onItem ? items[_index] : (items.isNotEmpty ? items.last : null);
    final topY = viewerTopRowY(context);
    final extra = item == null || !onItem ? null : ctx.topExtra(context, ref, item, this);
    final trailing = item == null ? null : ctx.topTrailing(context, ref, item, this);
    final bandTop = topY + 44 + (extra != null ? 40 : 0);
    final toastTop = bandTop + OfflineBand.inset(context) + T.s2;

    // 위에 장소 면이 덮이면 덮개 글자는 150ms에 사라짐(SM18)
    final cover = _cover;
    final Animation<double> chromeOpacity = cover == null
        ? _chrome
        : _ChromeOpacity(_chrome, cover);

    final top = FadeTransition(
      opacity: chromeOpacity,
      child: Stack(
        children: [
          Positioned(
            top: topY,
            left: 4,
            right: 4,
            height: 44,
            child: Row(
              children: [
                TIconButton(TI.back, label: '뒤로', color: c.onScrim, onPressed: close),
                Expanded(
                  child: Center(
                    child: Semantics(
                      liveRegion: false,
                      child: ctx.topCenter(context, ref, _index, items.length),
                    ),
                  ),
                ),
                SizedBox(width: 88, height: 44, child: trailing),
              ],
            ),
          ),
          if (extra != null) Positioned(top: topY + 44, left: 0, right: 0, height: 40, child: extra),
          Positioned(top: bandTop, left: 0, right: 0, child: const OfflineBand()),
        ],
      ),
    );

    // 상태 표시줄: 바탕이 언제나 검정 → 밝은 글자(라우트 틀의 base 영역 안에서만 덮어씀 — theme.dart StatusBarRegion)
    return StatusBarRegion.viewer(
      child: PollScope(
        resKey: ctx.kind == ViewerKind.readonly ? null : ctx.pollKey,
        every: ctx.pollEvery,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.6,
          child: ToastAnchor(
            bottom: toastTop,
            fromTop: true,
            child: ColoredBox(
              color: c.viewerBg,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) => _pointer(e, true),
                onPointerUp: (e) => _pointer(e, false),
                onPointerCancel: (e) => _pointer(e, false),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _onScroll,
                        child: PageView.builder(
                          controller: _pages,
                          scrollDirection: Axis.vertical,
                          physics: const ReelPagePhysics(),
                          onPageChanged: _onPageChanged,
                          itemCount: _count,
                          itemBuilder: (context, i) {
                            if (i >= items.length) return end ?? const SizedBox.shrink();
                            return ViewerPage(
                              key: ValueKey(items[i].key),
                              ctx: ctx,
                              item: items[i],
                              index: i,
                              total: items.length,
                              active: i == _index,
                              controls: this,
                              chrome: chromeOpacity,
                            );
                          },
                        ),
                      ),
                    ),
                    Positioned.fill(child: top),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// chrome × (1 − 덮임 진행/0.33) — 위 라우트(장소 면)가 덮기 시작하면 150ms 안에 사라짐
class _ChromeOpacity extends CompoundAnimation<double> {
  _ChromeOpacity(Animation<double> chrome, Animation<double> cover) : super(first: chrome, next: cover);

  @override
  double get value {
    final hide = (next.value / 0.33).clamp(0.0, 1.0);
    return first.value * (1 - hide);
  }
}
