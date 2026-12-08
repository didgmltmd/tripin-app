// 움직임 토큰(명세 §3.5 — 웹 ui/motion/presets.ts DUR_MS·SPRING·STAGGER와 같은 값)과 움직임 줄이기 도우미(§8.6).
// 원칙: 연출은 '처음 들어올 때'와 '사용자가 한 일의 결과'에만. 튀는 스프링(pop·enter)은 핀·도장·아이콘·카드 등장에만,
// 글자가 실린 면은 page 또는 soft. 움직이는 속성은 Transform·FadeTransition·선 길이·색 알파뿐.
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

export 'ambient_loop.dart';
export 'spring_controller.dart';

abstract final class Dur {
  // 웹 presets.ts DUR_MS·tokens.css --dur-*와 같은 값
  static const fast = Duration(milliseconds: 150), exit = Duration(milliseconds: 200),
      base = Duration(milliseconds: 250), pop = Duration(milliseconds: 350), slow = Duration(milliseconds: 450),
      flash = Duration(milliseconds: 600), draw = Duration(milliseconds: 700), scene = Duration(milliseconds: 1200),
      scan = Duration(milliseconds: 1600), wait = Duration(milliseconds: 1800),
      loop = Duration(seconds: 8), loopSlow = Duration(seconds: 12);
}

abstract final class Ease {
  /// 나가기·작은 페이드·라우트
  static const out = Cubic(0.2, 0.8, 0.2, 1);

  /// 그리기(루트·체크·막대)
  static const inOut = Cubic(0.65, 0, 0.35, 1);

  /// CSS 대체(스프링을 못 쓰는 곳만)
  static const springy = Cubic(0.34, 1.3, 0.64, 1);
}

abstract final class Springs {
  // SpringDescription(mass, stiffness, damping) — 감쇠비
  /// 0.76 들어오기(웹 SPRING.enter)
  static const enter = SpringDescription(mass: 0.9, stiffness: 380, damping: 28);

  /// 0.43 핀·도장·아이콘 튐(웹 SPRING.pop)
  static const pop = SpringDescription(mass: 0.7, stiffness: 560, damping: 17);

  /// 0.97 시트·티켓 같은 큰 면(웹 SPRING.soft)
  static const soft = SpringDescription(mass: 1, stiffness: 240, damping: 30);

  /// 1.00 글자가 실린 면의 스냅(튀지 않음)
  static const page = SpringDescription(mass: 1, stiffness: 439, damping: 41.9);
}

abstract final class Stagger {
  static const item = Duration(milliseconds: 40), card = Duration(milliseconds: 60), scene = Duration(milliseconds: 120);

  /// 상한 뒤 항목은 마지막과 같은 때
  static const maxItem = 5, maxCard = 8, maxScene = 6;
  static Duration of(int i, {Duration step = card, int max = maxCard}) => step * (i.clamp(0, max));
}

abstract final class Move {
  static const y = 8.0, x = 24.0, drop = 28.0, rise = 24.0;
}

/// 움직임 줄이기(iOS '동작 줄이기'). 켜져 있으면 연출은 끝 모습, 루프는 끔(§8.6).
bool reduceMotion(BuildContext c) => MediaQuery.maybeDisableAnimationsOf(c) ?? false;

/// 장면 안무의 기준 박자(웹 BEAT): 배경 → 주인공 → 제목 → 버튼(0.5초 안에 누를 수 있게)
abstract final class Beat {
  static const bg = Duration.zero, hero = Duration(milliseconds: 120), title = Duration(milliseconds: 300),
      sub = Duration(milliseconds: 400), cta = Duration(milliseconds: 500), end = Dur.scene;
}

/// 스프링이 사실상 멈추는 시간(시간축 시험·overlay 길이 계산용). 0.001 안으로 들어오는 첫 시각.
Duration springSettle(SpringDescription s, {double from = 0, double to = 1}) {
  final sim = SpringSimulation(s, from, to, 0);
  var t = 0.0;
  while (t < 3 && !sim.isDone(t)) {
    t += 1 / 120;
  }
  return Duration(microseconds: (t * 1e6).round());
}

/// 스프링 곡선(0→1)을 Curve로 — 시간이 정해진 AnimationController에 스프링 모양을 그대로 쓰고 싶을 때.
/// [duration]은 [springSettle]로 잰 값과 같게 쓴다.
class SpringCurve extends Curve {
  SpringCurve(this.spring) : _settle = springSettle(spring).inMicroseconds / 1e6;
  final SpringDescription spring;
  final double _settle;
  late final SpringSimulation _sim = SpringSimulation(spring, 0, 1, 0);

  /// 이 곡선이 끝나는 데 걸리는 시간
  Duration get duration => Duration(microseconds: (_settle * 1e6).round());

  @override
  double transformInternal(double t) => _sim.x(t * _settle);
}
