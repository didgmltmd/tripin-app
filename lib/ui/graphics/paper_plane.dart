// 종이비행기(명세 §6.2-7 PaperPlane, 웹 ui/motion/paper-plane.tsx): 경로를 따라 날며 진행 방향으로 기운다.
// progress(0~1)는 경로 위 위치(웹과 같은 경로 — routePath(points, curve)), stopAt까지만 간다. trail이면 지나간 자리에 루트 점선.
// 모양: 웹 'M-10 -7.5 11 0 -10 7.5 -5.5 0Z'(몸통 raised + 잉크 테 1.6) + 접힌 선 'M-5.5 0H11M-5.5 0-7.5 6'(잉크 1.2), 20 단위를 size로.
// 장식. 부른 쪽 Stack에서 상자를 덮게(Positioned.fill) 두고 points는 그 상자 좌표.
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import 'route_line.dart';

final Path _body = parseSvgPathData('M-10 -7.5 11 0 -10 7.5 -5.5 0Z');
final Path _fold = parseSvgPathData('M-5.5 0H11M-5.5 0-7.5 6');

class PaperPlane extends StatelessWidget {
  const PaperPlane({
    super.key,
    required this.points,
    this.progress = 1,
    this.stopAt = 1,
    this.size = 20,
    this.trail = false,
    this.curve = 0.6,
  });

  final List<Offset> points;
  final double progress;
  final double stopAt;
  final double size;
  final bool trail;
  final double curve;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PlanePainter(
          points: points,
          f: Ease.inOut.transform(progress.clamp(0.0, 1.0)) * stopAt,
          size: size,
          trail: trail,
          curve: curve,
          body: c.raised,
          ink: c.ink,
          accent: c.accent,
        ),
      ),
    );
  }
}

class _PlanePainter extends CustomPainter {
  _PlanePainter({
    required this.points,
    required this.f,
    required this.size,
    required this.trail,
    required this.curve,
    required this.body,
    required this.ink,
    required this.accent,
  });

  final List<Offset> points;
  final double f;
  final double size;
  final bool trail;
  final double curve;
  final Color body, ink, accent;

  @override
  void paint(Canvas canvas, Size box) {
    final path = routePath(points, curve: curve);
    if (trail) {
      RoutePainter(points: points, color: accent, curve: curve, progress: f, width: 2.5, path: path).paint(canvas, box);
    }
    final at = pointOnPath(path, f);
    if (at == null) return;
    final (pos, angle) = at;
    final k = size / 20;
    canvas
      ..save()
      ..translate(pos.dx, pos.dy)
      ..rotate(angle)
      ..scale(k);
    canvas.drawPath(_body, Paint()..color = body);
    canvas.drawPath(
      _body,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / k
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      _fold,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 / k
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlanePainter old) => old.f != f || old.points != points || old.body != body || old.trail != trail;
}

/// 날아가는 종이비행기(play면 delay 뒤 duration 동안 0 → stopAt). 움직임 줄이기·play=false면 도착 자리.
class FlyingPaperPlane extends StatefulWidget {
  const FlyingPaperPlane({
    super.key,
    required this.points,
    this.play = false,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 960),
    this.stopAt = 1,
    this.size = 20,
    this.trail = false,
    this.curve = 0.6,
    this.onArrive,
  });

  final List<Offset> points;
  final bool play;
  final Duration delay;
  final Duration duration;
  final double stopAt;
  final double size;
  final bool trail;
  final double curve;
  final VoidCallback? onArrive;

  @override
  State<FlyingPaperPlane> createState() => _FlyingPaperPlaneState();
}

class _FlyingPaperPlaneState extends State<FlyingPaperPlane> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.delay + widget.duration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.play && !reduceMotion(context)) {
      _c.forward().whenComplete(() => widget.onArrive?.call());
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final total = _c.duration!.inMicroseconds;
          final now = _c.value * total;
          final p = total == 0 ? 1.0 : ((now - widget.delay.inMicroseconds) / widget.duration.inMicroseconds).clamp(0.0, 1.0);
          if (p <= 0 && widget.play && _c.value < 1) return const SizedBox.shrink();
          return PaperPlane(
            points: widget.points,
            progress: p,
            stopAt: widget.stopAt,
            size: widget.size,
            trail: widget.trail,
            curve: widget.curve,
          );
        },
      );
}
