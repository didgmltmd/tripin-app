// 스프링으로 값 몰기 도우미(명세 §2.3 motion/spring_controller.dart).
// controller.springTo(1, Springs.pop) — 움직임 줄이기면 부른 쪽이 reduce: true를 넘겨 바로 끝값(§8.6).
import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

extension SpringDrive on AnimationController {
  /// 지금 값에서 target까지 스프링으로(velocity는 단위/초). 끝나면 정확히 target에 멈춘다.
  TickerFuture springTo(double target, SpringDescription spring, {double velocity = 0, bool reduce = false}) {
    if (reduce) {
      value = target;
      return TickerFuture.complete();
    }
    final sim = _ClampedSpring(SpringSimulation(spring, value, target, velocity), target);
    return animateWith(sim);
  }
}

/// 끝에 target으로 딱 맞추는 스프링(부동소수 찌꺼기 없이 '끝 모습'이 정확히 같게)
class _ClampedSpring extends Simulation {
  _ClampedSpring(this.inner, this.target);
  final SpringSimulation inner;
  final double target;

  @override
  double x(double time) => inner.isDone(time) ? target : inner.x(time);

  @override
  double dx(double time) => inner.isDone(time) ? 0 : inner.dx(time);

  @override
  bool isDone(double time) => inner.isDone(time);
}
