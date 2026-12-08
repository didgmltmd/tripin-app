// W1 화면들이 함께 쓰는 시간축 도우미(시작·완료·흐름 화면의 안무). 컨트롤러 하나(0~1 = 0~total ms)에서 구간 진행을 꺼낸다.
// 연출용 컨트롤러는 AnimationBehavior.preserve로 만든다 — iOS '동작 줄이기'가 켜지면 Flutter가 normal 컨트롤러 길이를
// 0.05배로 줄여 '0.3초 뒤 분기' 같은 기다림까지 짧아지기 때문(움직임 줄이기 대체는 화면이 reduceMotion으로 따로 고른다).
import 'package:flutter/widgets.dart';

import '../../ui/motion/motion.dart';

/// 컨트롤러 값(0~1)과 전체 길이로 구간 진행을 꺼낸다.
class Timeline {
  const Timeline(this.value, this.total);

  /// 0~1
  final double value;

  /// 전체 길이(ms)
  final double total;

  /// 지금 시각(ms)
  double get ms => value * total;

  /// [start]ms부터 [dur]ms 동안의 진행(0~1, 곡선 적용)
  double seg(double start, double dur, [Curve curve = Curves.linear]) {
    if (dur <= 0) return ms >= start ? 1 : 0;
    final p = ((ms - start) / dur).clamp(0.0, 1.0);
    return curve.transform(p);
  }

  /// 스프링 곡선 구간(길이는 스프링이 멈추는 시간)
  double spring(double start, SpringCurve curve) => seg(start, curve.duration.inMicroseconds / 1000, curve);
}

/// 연출용 컨트롤러(동작 줄이기에도 길이를 지킴)
AnimationController timelineController(TickerProvider vsync, Duration total, {double value = 0}) =>
    AnimationController(vsync: vsync, duration: total, value: value, animationBehavior: AnimationBehavior.preserve);

/// 아래 [dy]에서 올라오며 나타남(Springs.enter, 투명도 200ms) — 장면 안 글자 줄. play가 아니면 끝 모습.
class RiseIn extends StatefulWidget {
  const RiseIn({super.key, required this.play, this.delay = Duration.zero, this.dy = 8, required this.child});
  final bool play;
  final Duration delay;
  final double dy;
  final Widget child;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  static final _enter = SpringCurve(Springs.enter);
  late final AnimationController _c = timelineController(this, widget.delay + _enter.duration, value: widget.play ? 0 : 1);

  @override
  void initState() {
    super.initState();
    if (widget.play) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      if (_c.value >= 1) return child!;
      final line = Timeline(_c.value, _c.duration!.inMilliseconds.toDouble());
      final d = widget.delay.inMilliseconds.toDouble();
      return Opacity(
        opacity: line.seg(d, 200),
        child: Transform.translate(offset: Offset(0, widget.dy * (1 - line.spring(d, _enter))), child: child),
      );
    },
  );
}
