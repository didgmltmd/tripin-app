// 가장자리 밀어 뒤로 가기(명세 §5.3 EdgeSwipeBack + EdgeBackController, §0.6-3).
// - 페이지 왼쪽 kBackEdge(20pt) 띠(= max(왼쪽 안전 영역, 20) — Cupertino와 같은 폭)에 HorizontalDragGestureRecognizer.
//   띠는 반투명 누름(translucent)이라 띠 안의 누름(탭)은 아래 내용에도 간다. 띠 밖 가로 끌기는 페이지 것.
// - HeroFadeRoute·PillGrowRoute 안에서 Cupertino `_CupertinoBackGestureController`와 같은 방식으로 라우트의 controller를 직접 몬다:
//   끌기 시작 → navigator.didStartUserGesture()(HeroController가 손동작 귀환 Hero를 시작)
//   이동 → value = (value − dx / 화면 폭).clamp(0, 1)
//   놓음 → 오른쪽 속도 800pt/s 넘음 또는 값 < 0.75면 닫기: pop() 뒤 animateBack(0, 350ms × 값, Ease.out)
//          아니면 되돌리기: animateTo(1, 350ms × (1 − 값), Ease.out). 끝나면 didStopUserGesture().
//   이미 다른 이동으로 이 라우트가 isCurrent가 아니면 isActive로 방향을 정한다(Cupertino와 같음).
// - TransitionRoute.handleStart/Update/Commit/CancelBackGesture는 쓰지 않는다(놓는 순간 값이 1.0으로 튐 — §0.6-3).
// - 가드(PopScope(canPop: false) — popDisposition doNotPop)면 끌어도 움직이지 않고 손을 떼는 순간 Navigator.maybePop.
// - 움직임 줄이기: 손가락은 그대로 1:1로 따라가고, 놓은 뒤 남은 구간은 100ms 직선(§8.6).
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import '../theme/tokens.dart';

/// 띠 폭(= kBackEdge). Cupertino `_kBackGestureWidth`와 같다.
const double kBackEdgeWidth = kBackEdge;

/// 닫기로 보는 놓는 속도(pt/s, 오른쪽)
const double kBackFlingVelocity = 800;

/// 이 값보다 작으면(25% 넘게 끎) 닫기
const double kBackCommitValue = 0.75;

/// 놓은 뒤 남은 구간 시간(전체 기준)
const Duration kBackSettle = Duration(milliseconds: 350);

/// 손가락 뒤로 가기 하나를 맡는 작은 컨트롤러. 라우트의 보호 멤버 controller를 받아 직접 몬다.
class EdgeBackController {
  EdgeBackController({required this.route, required this.controller, required this.navigator, this.reduce = false}) {
    navigator.didStartUserGesture();
  }

  final ModalRoute<Object?> route;
  final AnimationController controller;
  final NavigatorState navigator;

  /// 움직임 줄이기(놓은 뒤 100ms 직선)
  final bool reduce;

  bool _ended = false;

  /// 이동: delta는 화면 폭에 대한 비율(오른쪽 +)
  void dragUpdate(double delta) {
    if (_ended) return;
    controller.value = (controller.value - delta).clamp(0.0, 1.0);
  }

  /// 놓음: velocity는 화면 폭/초(오른쪽 +)
  void dragEnd(double velocity, {required double screenWidth}) {
    if (_ended) return;
    _ended = true;
    final v = controller.value;
    final bool close;
    if (!route.isCurrent) {
      close = !route.isActive;
    } else {
      close = velocity * screenWidth > kBackFlingVelocity || v < kBackCommitValue;
    }
    if (close) {
      if (route.isCurrent) navigator.pop();
      final ms = reduce ? 100 : (kBackSettle.inMilliseconds * v).round();
      if (controller.value > 0) {
        controller.animateBack(0, duration: Duration(milliseconds: math.max(ms, 1)), curve: reduce ? Curves.linear : Ease.out);
      }
    } else {
      final ms = reduce ? 100 : (kBackSettle.inMilliseconds * (1 - v)).round();
      if (controller.value < 1) {
        controller.animateTo(1, duration: Duration(milliseconds: math.max(ms, 1)), curve: reduce ? Curves.linear : Ease.out);
      }
    }
    if (controller.isAnimating) {
      late AnimationStatusListener cb;
      cb = (status) {
        if (status.isAnimating) return;
        controller.removeStatusListener(cb);
        if (navigator.mounted) navigator.didStopUserGesture();
      };
      controller.addStatusListener(cb);
    } else {
      navigator.didStopUserGesture();
    }
  }
}

/// EdgeSwipeBack을 붙이는 라우트(HeroFadeRoute·PillGrowRoute)
mixin EdgeBackRouteMixin<R> on PageRoute<R> {
  /// 손가락으로 끌 수 있는지(Cupertino popGestureEnabled와 같은 조건 + 지금 손동작이 없음)
  bool get edgeBackEnabled => popGestureEnabled && !(navigator?.userGestureInProgress ?? true);

  /// 가드: PopScope(canPop: false)가 막고 있음 — 끌어도 움직이지 않고 떼면 maybePop
  bool get edgeBackGuarded =>
      isCurrent && !isFirst && (animation?.isCompleted ?? false) && popDisposition == RoutePopDisposition.doNotPop;

  /// 손동작 시작(EdgeSwipeBack이 부름)
  EdgeBackController startEdgeBack({bool reduce = false}) =>
      EdgeBackController(route: this, controller: controller!, navigator: navigator!, reduce: reduce);
}

/// 페이지 왼쪽 띠에서 가로 끌기를 받아 뒤로 간다. 라우트의 buildTransitions가 맨 위에 둔다.
class EdgeSwipeBack extends StatefulWidget {
  const EdgeSwipeBack({super.key, required this.route, required this.child});

  final EdgeBackRouteMixin<Object?> route;
  final Widget child;

  @override
  State<EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<EdgeSwipeBack> {
  late final HorizontalDragGestureRecognizer _recognizer = HorizontalDragGestureRecognizer(debugOwner: this)
    ..onStart = _onStart
    ..onUpdate = _onUpdate
    ..onEnd = _onEnd
    ..onCancel = _onCancel;

  EdgeBackController? _ctl;
  bool _guard = false;
  double _guardDx = 0;

  @override
  void dispose() {
    _recognizer.dispose();
    final ctl = _ctl;
    if (ctl != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ctl.navigator.mounted) ctl.navigator.didStopUserGesture();
      });
    }
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent e) {
    final r = widget.route;
    if (r.edgeBackEnabled) {
      _guard = false;
      _recognizer.addPointer(e);
    } else if (r.edgeBackGuarded) {
      _guard = true;
      _guardDx = 0;
      _recognizer.addPointer(e);
    }
  }

  void _onStart(DragStartDetails d) {
    if (_guard) return;
    _ctl = widget.route.startEdgeBack(reduce: reduceMotion(context));
  }

  double get _width => context.size?.width ?? MediaQuery.sizeOf(context).width;

  void _onUpdate(DragUpdateDetails d) {
    final dx = d.primaryDelta ?? 0;
    if (_guard) {
      _guardDx += dx;
      return;
    }
    _ctl?.dragUpdate(dx / _width);
  }

  void _onEnd(DragEndDetails d) {
    if (_guard) {
      _guard = false;
      if (_guardDx > 0) widget.route.navigator?.maybePop();
      return;
    }
    final w = _width;
    _ctl?.dragEnd(d.velocity.pixelsPerSecond.dx / w, screenWidth: w);
    _ctl = null;
  }

  void _onCancel() {
    if (_guard) {
      _guard = false;
      return;
    }
    _ctl?.dragEnd(0, screenWidth: _width);
    _ctl = null;
  }

  @override
  Widget build(BuildContext context) {
    final edge = math.max(MediaQuery.paddingOf(context).left, kBackEdgeWidth);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned(
          left: 0,
          width: edge,
          top: 0,
          bottom: 0,
          child: Listener(onPointerDown: _onPointerDown, behavior: HitTestBehavior.translucent),
        ),
      ],
    );
  }
}
