// CoveredScope(명세 §5.3) — 덮인 화면이 몰래 돌지 않게(§0.6-12).
// - F의 모든 페이지·라우트 도우미(go_router 페이지, HeroFadeRoute, PillGrowRoute, coveredCupertinoRoute, 셸 페이지)가 화면을 이것으로 감싼다.
// - covered = (내 라우트의 secondaryAnimation이 completed 또는 나를 덮는 라우트(CoverRoute)의 animation이 completed)
//             이고 navigator.userGestureInProgress가 아님 — 또는 바깥 CoveredScope가 covered(셸 안 가지 화면은 루트의 덮임도 물려받음).
//   'CoverRoute' 기록은 Cupertino 라우트처럼 다음 라우트가 HeroFadeRoute면 보조 애니메이션을 몰지 않는 경우를 메운다
//   (그래서 여행 상세(Cupertino) 위 몰입 보기(opaque: false)에서도 머리 루프가 멈춘다).
// - covered면 아래 내용을 TickerMode(enabled: false) + Visibility(visible: false, maintainState·Animation·Size)로 감싼다
//   → 그리기·누름·의미 정보·틱은 끄고 배치는 남긴다. 두 위젯은 늘 같은 자리에 두고 값만 바꾼다(넣고 빼면 아래 상태가 다시 만들어짐).
// - 정적 CoveredScope.isCovered(context)(의존 등록 — PollScope·AmbientLoop가 씀)와 CoveredScope.onUncovered(context, cb).
// - 상태 표시줄 글자색의 바탕 영역(StatusBarRegion.base — 테마 따라)도 여기서 화면마다 한 번 둔다. 몰입 보기처럼 안쪽에서 밝은 글자로
//   덮어쓴 화면을 나오면 아래 화면의 이 영역이 되돌린다. 덮인 화면은 그리지 않으므로 그 영역도 보이지 않는다(theme.dart).
// - 불투명 라우트(Cupertino) 아래는 Flutter가 어차피 offstage로 만든다 — 거기서도 해가 없다.
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../app/shell.dart' show ChromeScope, PillAction;
import '../theme/theme.dart' show StatusBarRegion;

/// 덮는 라우트 기록: 아래 라우트 → 그 위를 덮는 라우트의 animation.
/// (CoverRouteMixin을 쓰는 라우트가 didChangePrevious에서 적는다.)
final Expando<ValueNotifier<Animation<double>?>> _coverOf = Expando('coverOf');

ValueNotifier<Animation<double>?> _coverSlot(Route<dynamic> below) => _coverOf[below] ??= ValueNotifier<Animation<double>?>(null);

/// 이 라우트를 바로 위에서 덮는 라우트(CoverRouteMixin)의 animation(없으면 null).
/// Cupertino처럼 다음 라우트가 HeroFadeRoute면 secondaryAnimation을 몰지 않는 경우를 메운다(ChromeController가 씀).
Animation<double>? coverAnimationOf(Route<dynamic> route) => _coverOf[route]?.value;

/// '이 라우트가 바로 아래 라우트를 덮는다'를 CoveredScope에 알리는 라우트(HeroFadeRoute·PillGrowRoute·FlowRoute·DoneRoute·coveredCupertinoRoute).
mixin CoverRouteMixin<R> on TransitionRoute<R> {
  Route<dynamic>? _coveredBelow;

  void _coverRelease() {
    final below = _coveredBelow;
    if (below == null) return;
    final slot = _coverOf[below];
    if (slot != null && identical(slot.value, animation)) slot.value = null;
    _coveredBelow = null;
  }

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    if (identical(previousRoute, _coveredBelow)) return;
    _coverRelease();
    if (previousRoute != null && animation != null) {
      _coveredBelow = previousRoute;
      _coverSlot(previousRoute).value = animation;
    }
  }

  @override
  void dispose() {
    _coverRelease();
    super.dispose();
  }
}

class _CoveredInherited extends InheritedWidget {
  const _CoveredInherited({required this.covered, required this.state, required super.child});
  final bool covered;
  final _CoveredScopeState state;

  @override
  bool updateShouldNotify(_CoveredInherited old) => old.covered != covered;
}

class CoveredScope extends StatefulWidget {
  const CoveredScope({super.key, required this.child, this.covered});

  final Widget child;

  /// 값을 직접 정함(시험·특수용). 없으면 라우트에서 계산.
  final bool? covered;

  /// 가장 가까운 CoveredScope가 덮였는지(없으면 false). 의존을 등록하므로 바뀌면 didChangeDependencies가 불린다.
  static bool isCovered(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CoveredInherited>()?.covered ?? false;

  /// 덮임 → 풀림이 될 때 한 번 cb. 지금 덮여 있지 않으면 다음 프레임 끝에 한 번 부른다(이미 보이는 화면도 같은 길로 연출 시작).
  /// CoveredScope가 없으면 다음 프레임 끝에 부른다.
  static void onUncovered(BuildContext context, VoidCallback cb) {
    final s = context.getInheritedWidgetOfExactType<_CoveredInherited>();
    if (s == null || !s.covered) {
      SchedulerBinding.instance.addPostFrameCallback((_) => cb());
      return;
    }
    s.state._waiters.add(cb);
  }

  @override
  State<CoveredScope> createState() => _CoveredScopeState();
}

class _CoveredScopeState extends State<CoveredScope> {
  ModalRoute<Object?>? _route;
  Animation<double>? _secondary;
  ValueNotifier<Animation<double>?>? _coverSlotN;
  Animation<double>? _coverAnim;
  ValueListenable<bool>? _gesture;
  bool _outer = false;
  bool _covered = false;
  final List<VoidCallback> _waiters = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _outer = CoveredScope.isCovered(context);
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _unlisten();
      _route = route;
      _listen();
    }
    _recompute(inBuild: true);
  }

  @override
  void didUpdateWidget(CoveredScope old) {
    super.didUpdateWidget(old);
    if (old.covered != widget.covered) _recompute(inBuild: true);
  }

  void _listen() {
    final r = _route;
    if (r == null) return;
    _secondary = r.secondaryAnimation?..addStatusListener(_onStatus);
    _coverSlotN = _coverSlot(r)..addListener(_onCoverChanged);
    _onCoverChanged(recompute: false);
    _gesture = r.navigator?.userGestureInProgressNotifier?..addListener(_onGesture);
  }

  void _unlisten() {
    _secondary?.removeStatusListener(_onStatus);
    _secondary = null;
    _coverSlotN?.removeListener(_onCoverChanged);
    _coverSlotN = null;
    _coverAnim?.removeStatusListener(_onStatus);
    _coverAnim = null;
    _gesture?.removeListener(_onGesture);
    _gesture = null;
  }

  void _onCoverChanged({bool recompute = true}) {
    _coverAnim?.removeStatusListener(_onStatus);
    _coverAnim = _coverSlotN?.value?..addStatusListener(_onStatus);
    if (recompute) _recompute();
  }

  void _onStatus(AnimationStatus _) => _recompute();

  void _onGesture() => _recompute();

  bool _compute() {
    final forced = widget.covered;
    if (forced != null) return forced || _outer;
    if (_outer) return true;
    final r = _route;
    if (r == null) return false;
    if (_gesture?.value ?? false) return false;
    final sec = _secondary?.isCompleted ?? false;
    final cov = _coverAnim?.isCompleted ?? false;
    return sec || cov;
  }

  void _recompute({bool inBuild = false}) {
    if (!mounted) return;
    final next = _compute();
    if (next == _covered) return;
    if (inBuild) {
      // 의존 변경·위젯 갱신 — 곧 build가 불린다
      _apply(next);
    } else if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      // Navigator 빌드 중 보조 애니메이션이 바뀐 경우 — 프레임 끝에 다시 잰다
      SchedulerBinding.instance.addPostFrameCallback((_) => _recompute());
    } else {
      setState(() => _apply(next));
    }
  }

  void _apply(bool next) {
    final wasCovered = _covered;
    _covered = next;
    if (wasCovered && !next && _waiters.isNotEmpty) {
      final list = List.of(_waiters);
      _waiters.clear();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        for (final cb in list) {
          cb();
        }
      });
    }
  }

  @override
  void dispose() {
    _unlisten();
    _waiters.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covered = _covered;
    return _CoveredInherited(
      covered: covered,
      state: this,
      child: TickerMode(
        enabled: !covered,
        child: Visibility(
          visible: !covered,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: StatusBarRegion.base(child: widget.child),
        ),
      ),
    );
  }
}

// ---------- Cupertino 라우트(언제나 이 도우미로 — 화면 작업자는 CupertinoPageRoute를 직접 쓰지 않는다) ----------

class _CoveredCupertinoPageRoute<R> extends CupertinoPageRoute<R> with CoverRouteMixin<R> {
  _CoveredCupertinoPageRoute({
    required WidgetBuilder builder,
    this.hidesChrome = false,
    this.action,
    super.settings,
  }) : super(builder: (c) => builder(c));

  final bool hidesChrome;
  final ValueListenable<PillAction?>? action;

  @override
  Widget buildContent(BuildContext context) =>
      CoveredScope(child: ChromeScope(hidesChrome: hidesChrome, action: action, child: super.buildContent(context)));
}

/// 명령형 Cupertino push(여행 상세(장소 면에서)·R3 여행 지도). 오른쪽에서 밀려 오고 가장자리 밀기(20)로 뒤로.
/// hidesChrome·action은 이 라우트의 ChromeScope(§5.1). 화면 안에서 ChromeScope를 또 두면 안쪽이 이긴다.
PageRoute<R> coveredCupertinoRoute<R>(
  WidgetBuilder builder, {
  bool hidesChrome = false,
  ValueListenable<PillAction?>? action,
  RouteSettings? settings,
}) =>
    _CoveredCupertinoPageRoute<R>(builder: builder, hidesChrome: hidesChrome, action: action, settings: settings);

/// go_router 페이지판(`/trips/:id`(티켓 밖에서)·`/connect`). 페이지가 바뀌면 같은 라우트가 새 child로 다시 그린다.
class CoveredCupertinoPage<R> extends Page<R> {
  const CoveredCupertinoPage({required this.child, this.hidesChrome = false, super.key, super.name, super.arguments, super.restorationId});

  final Widget child;
  final bool hidesChrome;

  @override
  Route<R> createRoute(BuildContext context) => _PageBasedCoveredCupertinoRoute<R>(page: this);
}

class _PageBasedCoveredCupertinoRoute<R> extends PageRoute<R> with CupertinoRouteTransitionMixin<R>, CoverRouteMixin<R> {
  _PageBasedCoveredCupertinoRoute({required CoveredCupertinoPage<R> page}) : super(settings: page);

  CoveredCupertinoPage<R> get _page => settings as CoveredCupertinoPage<R>;

  @override
  Widget buildContent(BuildContext context) =>
      CoveredScope(child: ChromeScope(hidesChrome: _page.hidesChrome, child: _page.child));

  @override
  String? get title => null;

  @override
  bool get maintainState => true;

  @override
  bool get fullscreenDialog => false;

  @override
  String get debugLabel => '${super.debugLabel}(${_page.name})';
}

/// go_router 페이지판 도우미(라우트 표의 `coveredCupertinoPage`)
Page<R> coveredCupertinoPage<R>(Widget child, {LocalKey? key, String? name, bool hidesChrome = false}) =>
    CoveredCupertinoPage<R>(child: child, key: key, name: name, hidesChrome: hidesChrome);
