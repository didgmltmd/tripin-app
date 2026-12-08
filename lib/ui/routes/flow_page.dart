// 흐름·완료 페이지(명세 §5.2·§5.3).
// - FlowPage(O1·F2·F3·X): 들어올 때 페이드 + 아래에서 24 올라옴 300ms Ease.out, 나갈 때 200ms 페이드. 가장자리 밀기 없음
//   (닫기 버튼·끌어 내리기·안드로이드 뒤로). 불투명.
// - DonePage(D1~D4, `/done`): opaque: false — 아래 결과 화면이 배치된 채 남음(CoveredScope로 그리기만 꺼짐 → SM14가 그 자리를 잼).
//   바탕은 화면이 첫 프레임부터 불투명 종이색으로 칠한다(빠지는 흐름 페이지와 같은 바탕이라 이음매 없음) — 그래서 들어올 때 라우트 연출은 없고,
//   걷힐 때 250ms 페이드(아래 결과 화면이 드러남). 가장자리 뒤로 없음.
import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import 'covered_scope.dart';

const Duration kFlowIn = Duration(milliseconds: 300);
const Duration kFlowOut = Duration(milliseconds: 200);
const Duration kDoneOut = Duration(milliseconds: 250);

Widget _flowTransition(BuildContext context, Animation<double> animation, Widget child) {
  if (reduceMotion(context)) return FadeTransition(opacity: animation, child: child);
  // 들어올 때 페이드 + 24 올라옴(Ease.out), 나갈 때 200ms 페이드만(올라옴 없음 — 상태는 매 프레임 읽음)
  final fade = CurvedAnimation(parent: animation, curve: Ease.out, reverseCurve: Curves.linear);
  return AnimatedBuilder(
    animation: animation,
    child: FadeTransition(opacity: fade, child: child),
    builder: (context, child) {
      final out = animation.status == AnimationStatus.reverse;
      return Transform.translate(offset: Offset(0, out ? 0 : Move.rise * (1 - fade.value)), child: child);
    },
  );
}

mixin _FlowBody<R> on PageRoute<R> {
  Widget buildScreen(BuildContext context);

  @override
  bool get opaque => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => kFlowIn;

  @override
  Duration get reverseTransitionDuration => kFlowOut;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => nextRoute is PageRoute;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      CoveredScope(child: Builder(builder: buildScreen));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      _flowTransition(context, animation, child);
}

/// go_router 페이지판(O1 `/onboarding`·F2 `/join`·F3 `/link`·X `/status/:kind`)
class FlowPage<R> extends Page<R> {
  const FlowPage({required this.child, super.key, super.name, super.arguments, super.restorationId});

  final Widget child;

  @override
  Route<R> createRoute(BuildContext context) => _PageFlowRoute<R>(this);
}

class _PageFlowRoute<R> extends PageRoute<R> with CoverRouteMixin<R>, _FlowBody<R> {
  _PageFlowRoute(FlowPage<R> page) : super(settings: page);

  @override
  Widget buildScreen(BuildContext context) => (settings as FlowPage<R>).child;
}

/// 명령형판(이름 없는 흐름 화면이 필요할 때)
class FlowRoute<R> extends PageRoute<R> with CoverRouteMixin<R>, _FlowBody<R> {
  FlowRoute({required this.builder, super.settings});

  final WidgetBuilder builder;

  @override
  Widget buildScreen(BuildContext context) => builder(context);
}

/// `/done` 페이지(DonePage). child가 바탕(종이색)을 첫 프레임부터 칠한다.
class DonePage<R> extends Page<R> {
  const DonePage({required this.child, super.key, super.name, super.arguments});

  final Widget child;

  @override
  Route<R> createRoute(BuildContext context) => DoneRoute<R>._(this);
}

class DoneRoute<R> extends PageRoute<R> with CoverRouteMixin<R> {
  DoneRoute._(DonePage<R> page) : super(settings: page);

  @override
  bool get opaque => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  /// 들어올 때 라우트 연출 없음(첫 프레임부터 불투명 바탕 — 안무는 화면이 SM13으로)
  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => kDoneOut;

  @override
  bool get popGestureEnabled => false;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      CoveredScope(child: (settings as DonePage<R>).child);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      FadeTransition(opacity: animation, child: child);
}
