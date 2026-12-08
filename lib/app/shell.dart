// 셸과 탭(명세 §5.1): StatefulNavigationShell + 떠 있는 알약(PillTabBar) + ChromeController(크롬 숨김·키보드·행동 버튼).
// - 셸 = Stack[ navigationShell, Positioned(알약) ]. 본문은 알약 밑까지 그려진다(바닥 여백 T.contentBottom 122).
//   알약 뒤 블러·반투명 없음(불투명 raised + shadow2).
// - 알약: 폭 = 화면 − 32(358), 높이 64, 반경 32, 안쪽 여백 8. 왼쪽 탭 두 칸(각 (폭 − 8 − 48 − 8 − 8) ÷ 2 = 143 × 48, 반경 24),
//   오른쪽 끝(여백 8)에 행동 버튼 원 48(accent 바탕, 흰 아이콘 24). 화면이 바뀌어도 자리·크기는 같고 뜻만 바뀐다.
// - 행동 버튼 = 지금 가지 Navigator의 맨 위 라우트가 ChromeScope(action:)로 등록한 PillAction(없으면 아래 라우트 것을 물려받음).
// - 숨김 정도 h = Σ(지금 가지의 등록 라우트) hides × a × (1 − s) + Σ(루트에서 셸 위 전체 화면 라우트) a × (1 − s) + 키보드, 최대 1.
//   알약은 translateY = h × 96, 투명도 1 − h, h ≥ 0.5면 누름을 막는다.
// - 탭 누름: 잉크 알약이 새 칸으로 미끄러짐(Springs.enter, x만) + 새 탭 아이콘 1 → 1.15 → 1(Springs.pop). 햅틱 없음(화면 이동).
//   지금 탭 다시 누름: 그 가지를 첫 화면까지 pop, 이미 첫 화면이면 맨 위로 스크롤(PrimaryScrollController, 350ms Ease.out).
// - 안드로이드 뒤로(탭 루트): 여행 탭이면 장소 탭으로, 장소 탭이면 앱 나감(§5.5).
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../ui/graphics/flight_host.dart';
import '../ui/icons/tripin_icon.dart';
import '../ui/motion/motion.dart';
import '../ui/routes/covered_scope.dart' show coverAnimationOf;
import '../ui/theme/tokens.dart';
import '../ui/theme/tripin_colors.dart';
import '../ui/theme/tripin_text.dart';
import '../ui/widgets/toast.dart';
import 'route_watch.dart';

/// 알약 행동 버튼의 뜻(§5.1 표). 자리·크기·아이콘 모양은 늘 같고 뜻만 바뀐다.
@immutable
class PillAction {
  const PillAction({required this.semanticsLabel, this.icon = TI.plus, required this.onTap});

  /// 접근 이름('장소 더하기'·'새 여행 만들기'·'장소 담기'·'준비물 추가')
  final String semanticsLabel;
  final String icon;

  /// 누름. buttonRect = 행동 버튼 원(48)의 전역 사각. 알약 사각이 필요하면 T.pillRect(context).
  final void Function(Rect buttonRect) onTap;
}

/// 탭 두 칸
const List<({String label, String icon})> kPillTabs = [
  (label: '장소', icon: TI.tabPlaces),
  (label: '여행', icon: TI.tabTrips),
];

/// 숨김 정도에 따라 알약이 내려가는 거리
const double kPillHideTravel = 96;

class _Reg {
  _Reg(this.scope, this.route, this.depth);
  final _ChromeScopeState scope;
  final ModalRoute<Object?> route;
  final int depth;
  bool get hides => scope.widget.hidesChrome;
  ValueListenable<PillAction?>? get action => scope.widget.action;
  BuildContext get context => scope.context;
}

/// 크롬(알약) 상태 하나(앱에 하나). 화면은 ChromeScope로 자기 라우트를 등록하고, 셸(TabShell)이 이것을 읽어 알약을 그린다.
class ChromeController extends ChangeNotifier {
  ChromeController._();
  static final ChromeController instance = ChromeController._();

  final Map<ModalRoute<Object?>, List<_Reg>> _regs = {};
  final Set<Listenable> _subs = {};

  // 셸이 붙인다
  _TabShellState? _shell;

  /// 키보드 몫(0~1, 셸이 150ms/250ms로 몬다)
  double _keyboard = 0;

  /// 셸이 붙어 있는지(시험·갤러리에서는 없음)
  bool get attached => _shell != null;

  /// 지금 가지 번호(셸이 없으면 0)
  int get branchIndex => _shell?.widget.shell.currentIndex ?? 0;

  /// 알약이 보이는지(셸이 있고 숨김 < 0.5)
  bool get pillVisible => attached && hidden < 0.5;

  void _register(_Reg r) {
    (_regs[r.route] ??= []).add(r);
    _resubscribe();
    _notifySoon();
  }

  void _unregister(_Reg r) {
    final l = _regs[r.route];
    if (l == null) return;
    l.remove(r);
    if (l.isEmpty) _regs.remove(r.route);
    _resubscribe();
    _notifySoon();
  }

  void _changedReg() => _notifySoon();

  _Reg? _effective(ModalRoute<Object?> route) {
    final l = _regs[route];
    if (l == null || l.isEmpty) return null;
    return l.reduce((a, b) => b.depth >= a.depth ? b : a);
  }

  NavigatorState? get _branchNav => _shell?.branchNavigator(branchIndex);

  static double _a(Route<Object?> r) => r is ModalRoute ? (r.animation?.value ?? 1) : 1;

  static double _s(Route<Object?> r) {
    if (r is! ModalRoute) return 0;
    final sec = r.secondaryAnimation?.value ?? 0;
    final cov = coverAnimationOf(r)?.value ?? 0;
    return math.max(sec, cov);
  }

  /// 숨김 정도(0~1). §5.1 식 그대로.
  double get hidden {
    var h = 0.0;
    final nav = _branchNav;
    if (nav != null) {
      for (final e in _regs.entries) {
        final route = e.key;
        if (!identical(route.navigator, nav)) continue;
        final reg = _effective(route);
        if (reg == null || !reg.hides) continue;
        // pop 중인 라우트도 닫히는 동안 그 진행을 따른다(등록은 라우트가 사라질 때 풀림)
        h += _a(route) * (1 - _s(route));
      }
    }
    final shellRoute = _shell?.route;
    if (shellRoute != null) {
      final stack = RouteWatch.root.stack;
      final i = stack.indexOf(shellRoute);
      if (i >= 0) {
        for (final r in [...stack.skip(i + 1), ...RouteWatch.root.leaving]) {
          if (r is! PageRoute) continue; // 시트·메뉴(PopupRoute)는 그냥 덮는다
          if (r.navigator == null) continue; // 이미 버려진 라우트(애니메이션 없이 빠짐)
          h += _a(r) * (1 - _s(r));
        }
      }
    }
    h += _keyboard;
    return h.clamp(0.0, 1.0);
  }

  /// 지금 행동(맨 위 라우트부터 내려가며 action을 등록한 첫 라우트의 값)
  PillAction? get action {
    final i = branchIndex;
    final stack = RouteWatch.branch(i).stack;
    for (final r in stack.reversed) {
      if (r is! ModalRoute) continue;
      final reg = _effective(r);
      final a = reg?.action;
      if (a != null) return a.value;
    }
    return null;
  }

  /// 지금 가지 맨 위 등록 라우트의 화면 context(맨 위로 스크롤용)
  BuildContext? get topContext {
    final stack = RouteWatch.branch(branchIndex).stack;
    for (final r in stack.reversed) {
      if (r is! ModalRoute) continue;
      final reg = _effective(r);
      if (reg != null && reg.context.mounted) return reg.context;
    }
    return null;
  }

  void _setKeyboard(double v) {
    if (_keyboard == v) return;
    _keyboard = v;
    notifyListeners();
  }

  bool _pending = false;
  void _notifySoon() {
    if (_pending) return;
    _pending = true;
    // 빌드 중(등록·해제가 build 단계에서 일어남)에 알리면 셸이 '빌드 중 setState'가 된다 → 마이크로태스크로 미룸
    scheduleMicrotask(() {
      _pending = false;
      _resubscribe();
      notifyListeners();
    });
  }

  /// 라우트 애니메이션·행동 값·라우트 목록이 바뀌면 다시 그리도록 구독을 다시 짠다
  void _resubscribe() {
    final want = <Listenable>{RouteWatch.root.changes};
    for (var i = 0; i < 2; i++) {
      want.add(RouteWatch.branch(i).changes);
    }
    for (final e in _regs.entries) {
      final r = e.key;
      final reg = _effective(r);
      if (reg == null) continue;
      if (r.animation != null) want.add(r.animation!);
      if (r.secondaryAnimation != null) want.add(r.secondaryAnimation!);
      final cov = coverAnimationOf(r);
      if (cov != null) want.add(cov);
      final a = reg.action;
      if (a != null) want.add(a);
    }
    for (final r in [...RouteWatch.root.stack, ...RouteWatch.root.leaving]) {
      if (r is! ModalRoute) continue;
      if (r.animation != null) want.add(r.animation!);
      if (r.secondaryAnimation != null) want.add(r.secondaryAnimation!);
      final cov = coverAnimationOf(r);
      if (cov != null) want.add(cov);
    }
    for (final l in _subs.difference(want)) {
      l.removeListener(_onTick);
    }
    for (final l in want.difference(_subs)) {
      l.addListener(_onTick);
    }
    _subs
      ..clear()
      ..addAll(want);
  }

  void _onTick() {
    if (!_tickPending) {
      // 라우트 목록이 바뀌면 구독도 다시(새 라우트의 애니메이션)
      _tickPending = true;
      scheduleMicrotask(() {
        _tickPending = false;
        _resubscribe();
      });
    }
    // 빌드·배치 중(Navigator가 라우트를 넣으며 값을 바꿈)이면 프레임 끝에 알린다
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_frameNotify) return;
      _frameNotify = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _frameNotify = false;
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  bool _tickPending = false;
  bool _frameNotify = false;

  /// 시험·디버그용: 숨김 정도에 더해진 몫(무엇이 알약을 숨기는지)
  @visibleForTesting
  List<String> debugHiddenParts() {
    final out = <String>[];
    final nav = _branchNav;
    for (final e in _regs.entries) {
      final route = e.key;
      final reg = _effective(route);
      if (reg == null || !reg.hides) continue;
      out.add('branch? ${identical(route.navigator, nav)} $route a=${_a(route)} s=${_s(route)}');
    }
    final shellRoute = _shell?.route;
    final stack = RouteWatch.root.stack;
    out.add('root stack=$stack leaving=${RouteWatch.root.leaving} shell=$shellRoute');
    out.add('keyboard=$_keyboard');
    return out;
  }

  /// 시험용: 등록 수
  @visibleForTesting
  int get debugRegistrations => _regs.values.fold(0, (n, l) => n + l.length);
}

class _ChromeDepth extends InheritedWidget {
  const _ChromeDepth({required this.depth, required super.child});
  final int depth;

  @override
  bool updateShouldNotify(_ChromeDepth old) => old.depth != depth;
}

/// 화면이 자기 라우트를 ChromeController에 등록한다(§5.1). F의 페이지·라우트 도우미가 감싸고,
/// 화면 안에서 한 번 더 두면 안쪽이 이긴다(예: 여행 상세가 탭마다 action을 바꿈).
class ChromeScope extends StatefulWidget {
  const ChromeScope({super.key, this.hidesChrome = false, this.action, required this.child});

  /// 이 라우트가 맨 위면 알약을 숨김(몰입 보기·장소 면·여행 지도)
  final bool hidesChrome;

  /// 이 라우트의 행동 버튼(없으면 아래 라우트 것을 물려받음)
  final ValueListenable<PillAction?>? action;
  final Widget child;

  @override
  State<ChromeScope> createState() => _ChromeScopeState();
}

class _ChromeScopeState extends State<ChromeScope> {
  _Reg? _reg;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final depth = (context.dependOnInheritedWidgetOfExactType<_ChromeDepth>()?.depth ?? -1) + 1;
    if (route == null) {
      _drop();
      return;
    }
    final r = _reg;
    if (r != null && identical(r.route, route) && r.depth == depth) return;
    _drop();
    _reg = _Reg(this, route, depth);
    ChromeController.instance._register(_reg!);
  }

  @override
  void didUpdateWidget(ChromeScope old) {
    super.didUpdateWidget(old);
    if (old.hidesChrome != widget.hidesChrome || old.action != widget.action) {
      ChromeController.instance._resubscribe();
      ChromeController.instance._changedReg();
    }
  }

  void _drop() {
    final r = _reg;
    if (r != null) ChromeController.instance._unregister(r);
    _reg = null;
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChromeDepth(depth: _reg?.depth ?? 0, child: widget.child);
}

/// 행동 버튼 값을 고정으로 줄 때(ValueNotifier를 만들 필요 없이)
class FixedAction implements ValueListenable<PillAction?> {
  const FixedAction(this.value);
  @override
  final PillAction? value;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

// ---------------------------------------------------------------------------
// 셸
// ---------------------------------------------------------------------------

/// 탭 셸(go_router StatefulShellRoute.indexedStack의 builder가 만든다)
class TabShell extends StatefulWidget {
  const TabShell({super.key, required this.shell, required this.branchKeys});

  final StatefulNavigationShell shell;

  /// 가지 Navigator 키(0 장소 · 1 여행)
  final List<GlobalKey<NavigatorState>> branchKeys;

  @override
  State<TabShell> createState() => _TabShellState();
}

class _TabShellState extends State<TabShell> with SingleTickerProviderStateMixin {
  late final AnimationController _kb;
  bool _kbUp = false;
  ModalRoute<Object?>? route;

  NavigatorState? branchNavigator(int i) => i < widget.branchKeys.length ? widget.branchKeys[i].currentState : null;

  void _onKb() => ChromeController.instance._setKeyboard(_kb.value);

  @override
  void initState() {
    super.initState();
    _kb = AnimationController(vsync: this)..addListener(_onKb);
    ChromeController.instance._shell = this;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    route = ModalRoute.of(context);
    final up = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (up != _kbUp) {
      _kbUp = up;
      final reduce = reduceMotion(context);
      if (up) {
        if (reduce) {
          _kb.value = 1;
        } else {
          _kb.animateTo(1, duration: Dur.fast, curve: Ease.out);
        }
      } else {
        _kb.springTo(0, Springs.enter, reduce: reduce);
      }
    }
    ChromeController.instance._notifySoon();
  }

  @override
  void didUpdateWidget(TabShell old) {
    super.didUpdateWidget(old);
    ChromeController.instance._shell = this;
    if (old.shell.currentIndex != widget.shell.currentIndex) {
      ChromeController.instance._notifySoon();
    }
  }

  @override
  void dispose() {
    if (identical(ChromeController.instance._shell, this)) {
      ChromeController.instance._shell = null;
      ChromeController.instance._setKeyboard(0);
    }
    _kb.dispose();
    super.dispose();
  }

  void _onTab(int i) {
    final shell = widget.shell;
    if (i != shell.currentIndex) {
      FlightHost.jumpAll(); // 탭 가지가 바뀜 → 진행 중 비행은 끝 모습(§6.0)
      shell.goBranch(i);
      return;
    }
    // 지금 탭 다시 누름
    final nav = branchNavigator(i);
    if (nav != null && nav.canPop()) {
      FlightHost.jumpAll();
      nav.popUntil((r) => r.isFirst);
      return;
    }
    scrollToTop();
  }

  /// 지금 가지 첫 화면을 맨 위로(350ms Ease.out)
  void scrollToTop() {
    final ctx = ChromeController.instance.topContext;
    if (ctx == null) return;
    final pc = PrimaryScrollController.maybeOf(ctx);
    if (pc == null) return;
    final reduce = reduceMotion(ctx);
    for (final p in pc.positions) {
      if (reduce) {
        p.jumpTo(p.minScrollExtent);
      } else {
        p.animateTo(p.minScrollExtent, duration: Dur.pop, curve: Ease.out);
      }
    }
  }

  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    if (widget.shell.currentIndex == 1) {
      FlightHost.jumpAll();
      widget.shell.goBranch(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // 토스트 기본 기준선(알약이 있음): 아래 끝 = 알약 위 − 8(§6.1 Toast). 화면이 ToastAnchor를 두면 그것이 이긴다.
    return ToastAnchor(
      bottom: mq.padding.bottom + T.pillGap + T.tabBar + T.pillGap,
      child: PopScope(
      canPop: widget.shell.currentIndex == 0,
      onPopInvokedWithResult: _onBack,
      child: Stack(
        children: [
          Positioned.fill(child: widget.shell),
          Positioned(
            left: 16,
            right: 16,
            bottom: mq.padding.bottom + T.pillGap,
            height: T.tabBar,
            child: AnimatedBuilder(
              animation: ChromeController.instance,
              builder: (context, _) {
                final ctl = ChromeController.instance;
                final h = ctl.hidden;
                return IgnorePointer(
                  ignoring: h >= 0.5,
                  child: ExcludeSemantics(
                    excluding: h >= 0.5,
                    child: Transform.translate(
                      offset: Offset(0, h * kPillHideTravel),
                      child: Opacity(
                        opacity: (1 - h).clamp(0.0, 1.0),
                        child: PillTabBar(
                          index: widget.shell.currentIndex,
                          onTab: _onTab,
                          action: ctl.action,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 알약 그림(셸·PillSheet 유령·갤러리가 함께 씀)
// ---------------------------------------------------------------------------

/// 탭 한 칸 폭(알약 폭 w에서)
double pillTabWidth(double pillWidth) => (pillWidth - T.s2 - 48 - T.s2 - T.s2) / 2;

/// 떠 있는 알약(64 높이, 반경 32). 탭 두 칸 + 행동 버튼 48.
class PillTabBar extends StatefulWidget {
  const PillTabBar({super.key, required this.index, required this.onTab, this.action, this.ghost = false, this.bare = false});

  final int index;
  final ValueChanged<int> onTab;
  final PillAction? action;

  /// 누를 수 없는 그림(PillSheet가 알약 자리에서 변신할 때)
  final bool ghost;

  /// 바탕·그림자 없이 내용만(시트 면 위에 그릴 때)
  final bool bare;

  @override
  State<PillTabBar> createState() => _PillTabBarState();
}

class _PillTabBarState extends State<PillTabBar> with TickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(vsync: this, lowerBound: -1, upperBound: 2);
  late final AnimationController _pop = AnimationController(vsync: this, lowerBound: 0, upperBound: 2);
  final GlobalKey _actionKey = GlobalKey();
  int? _peek;

  @override
  void initState() {
    super.initState();
    _slide.value = widget.index.toDouble(); // 처음 그릴 때는 튀지 않는다
    _pop.value = 1;
  }

  @override
  void didUpdateWidget(PillTabBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      final reduce = reduceMotion(context);
      _slide.springTo(widget.index.toDouble(), Springs.enter, reduce: reduce);
      if (!reduce) {
        // 1 → 1.15 → 1: 1.15에서 출발해 pop 스프링으로 1
        _pop.value = 1.15;
        _pop.springTo(1, Springs.pop);
      }
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    _pop.dispose();
    super.dispose();
  }

  Rect _actionRect() {
    final box = _actionKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final iconOnly = MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.6;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth.isFinite ? box.maxWidth : MediaQuery.sizeOf(context).width - 32;
        final tabW = pillTabWidth(w);
        final action = widget.action;
        return DecoratedBox(
          decoration: widget.bare
              ? const BoxDecoration()
              : BoxDecoration(
                  color: c.raised,
                  borderRadius: BorderRadius.circular(T.rPill),
                  boxShadow: c.shadow2,
                  border: c.outline,
                ),
          child: SizedBox(
            height: T.tabBar,
            width: w,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 고른 탭 뒤 잉크 알약
                AnimatedBuilder(
                  animation: _slide,
                  builder: (context, _) => Positioned(
                    left: T.s2 + _slide.value * tabW,
                    top: T.s2,
                    width: tabW,
                    height: 48,
                    child: DecoratedBox(decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(24))),
                  ),
                ),
                Positioned(
                  left: T.s2,
                  top: T.s2,
                  height: 48,
                  width: tabW * 2,
                  child: Semantics(
                    role: ui.SemanticsRole.tabBar,
                    container: true,
                    explicitChildNodes: true,
                    child: Row(
                      children: [
                        for (var i = 0; i < kPillTabs.length; i++)
                          _PillTab(
                            width: tabW,
                            selected: i == widget.index,
                            label: kPillTabs[i].label,
                            icon: kPillTabs[i].icon,
                            semanticsLabel: '${kPillTabs[i].label} 탭, ${kPillTabs.length}개 중 ${i + 1}번째',
                            iconOnly: iconOnly,
                            pop: i == widget.index ? _pop : null,
                            onTap: widget.ghost ? null : () => widget.onTab(i),
                            onPeek: widget.ghost || !iconOnly ? null : (on) => setState(() => _peek = on ? i : null),
                            textStyle: t.micro.copyWith(fontWeight: FontWeight.w600),
                            onColor: c.onInk,
                            offColor: c.text2,
                          ),
                      ],
                    ),
                  ),
                ),
                // 행동 버튼 원 48
                Positioned(
                  right: T.s2,
                  top: T.s2,
                  width: 48,
                  height: 48,
                  child: _ActionButton(
                    key: _actionKey,
                    action: action,
                    ghost: widget.ghost,
                    onTap: action == null || widget.ghost ? null : () => action.onTap(_actionRect()),
                  ),
                ),
                // 글자 크게(1.6 이상): 꾹 누르면 큰 이름표
                if (_peek != null)
                  Positioned(
                    left: T.s2 + _peek! * tabW,
                    width: tabW,
                    bottom: T.tabBar + T.s2,
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s2),
                          decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(T.rLg)),
                          child: Text(kPillTabs[_peek!].label, style: t.title2.copyWith(color: c.onInk)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PillTab extends StatelessWidget {
  const _PillTab({
    required this.width,
    required this.selected,
    required this.label,
    required this.icon,
    required this.semanticsLabel,
    required this.iconOnly,
    required this.pop,
    required this.onTap,
    required this.onPeek,
    required this.textStyle,
    required this.onColor,
    required this.offColor,
  });

  final double width;
  final bool selected;
  final String label;
  final String icon;
  final String semanticsLabel;
  final bool iconOnly;
  final Animation<double>? pop;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onPeek;
  final TextStyle textStyle;
  final Color onColor;
  final Color offColor;

  @override
  Widget build(BuildContext context) {
    final color = selected ? onColor : offColor;
    Widget glyph = TripinIcon(icon, size: 22, color: color);
    final p = pop;
    if (p != null) glyph = ScaleTransition(scale: p, child: glyph);
    // 탭 글자는 알약 높이 안에 묶는다(글자 배율이 커도 알약 높이 고정 — 1.6 이상은 아이콘만)
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        glyph,
        if (!iconOnly) ...[
          const SizedBox(width: 6),
          Flexible(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Text(label, style: textStyle.copyWith(color: color), maxLines: 1, overflow: TextOverflow.clip, softWrap: false),
            ),
          ),
        ],
      ],
    );
    return Semantics(
      role: ui.SemanticsRole.tab,
      container: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: semanticsLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        onLongPressStart: onPeek == null ? null : (_) => onPeek!(true),
        onLongPressEnd: onPeek == null ? null : (_) => onPeek!(false),
        onLongPressCancel: onPeek == null ? null : () => onPeek!(false),
        child: SizedBox(width: width, height: 48, child: content),
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({super.key, required this.action, required this.ghost, required this.onTap});
  final PillAction? action;
  final bool ghost;
  final VoidCallback? onTap;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> with SingleTickerProviderStateMixin {
  // initState에서 만든다(dispose에서 처음 만들어지면 TickerMode 조회 오류)
  late final AnimationController _press;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(vsync: this, value: 1, lowerBound: 0, upperBound: 2);
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down() {
    if (widget.onTap == null) return;
    // 행동 버튼 0.92배(SM9)
    if (reduceMotion(context)) return;
    _press.animateTo(0.92, duration: const Duration(milliseconds: 80), curve: Ease.out);
  }

  void _up() {
    if (reduceMotion(context)) {
      _press.value = 1;
      return;
    }
    _press.springTo(1, Springs.pop);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final a = widget.action;
    final circle = DecoratedBox(
      decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
      child: Center(child: TripinIcon(a?.icon ?? TI.plus, size: 24, color: c.onAccent)),
    );
    if (widget.ghost) return ExcludeSemantics(child: circle);
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: a?.semanticsLabel,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: (_) => _down(),
        onTapUp: (_) => _up(),
        onTapCancel: _up,
        onTap: widget.onTap,
        child: ScaleTransition(scale: _press, child: circle),
      ),
    );
  }
}
