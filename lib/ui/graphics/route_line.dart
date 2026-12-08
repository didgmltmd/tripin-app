// 루트 라인(명세 §6.2-7 RouteLine, 웹 ui/motion/route-line.tsx): 주홍 점선(둥근 끝, dot 2·8 / dash 4·8) + 양 끝 원.
// - routePathData: 웹 routePath와 같은 글자(f1 반올림·JS 숫자 글자)로 경로를 만든다 — 같은 곡률·같은 모양.
//   두 점이면 curve만큼 위로 휜 호, 셋 이상이면 Catmull-Rom → 3차 베지어(curve/6).
// - progress 0→1로 그려진다(점선 무늬는 유지 — 실선 마스크 길이만 늘림). flow면 점선이 흐름(8초 루프, AmbientLoop).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../util/js_num.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';

enum RouteDash { dot, dash, solid }

enum RouteTone { accent, ink }

String _n(double v) => jsNum(f1(v));

/// 웹 routePath(points, curve)와 같은 SVG path 글자
String routePathData(List<Offset> points, {double curve = 0.5}) {
  if (points.length < 2) return '';
  final a = points.first, b = points.last;
  if (points.length == 2) {
    if (curve == 0) return 'M${_n(a.dx)} ${_n(a.dy)}L${_n(b.dx)} ${_n(b.dy)}';
    final mx = (a.dx + b.dx) / 2, my = (a.dy + b.dy) / 2;
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    final lift = len * 0.35 * curve;
    final nx = len == 0 ? 0.0 : (dy / len) * lift;
    final ny = len == 0 ? 0.0 : (-dx / len) * lift;
    return 'M${_n(a.dx)} ${_n(a.dy)}Q${_n(mx + nx)} ${_n(my + ny)} ${_n(b.dx)} ${_n(b.dy)}';
  }
  if (curve == 0) {
    final sb = StringBuffer();
    for (var i = 0; i < points.length; i++) {
      sb.write('${i == 0 ? 'M' : 'L'}${_n(points[i].dx)} ${_n(points[i].dy)}');
    }
    return sb.toString();
  }
  final t = curve / 6;
  final sb = StringBuffer('M${_n(points[0].dx)} ${_n(points[0].dy)}');
  for (var i = 0; i < points.length - 1; i++) {
    final p0 = i > 0 ? points[i - 1] : points[i];
    final p1 = points[i];
    final p2 = points[i + 1];
    final p3 = i + 2 < points.length ? points[i + 2] : p2;
    final c1 = Offset(p1.dx + (p2.dx - p0.dx) * t, p1.dy + (p2.dy - p0.dy) * t);
    final c2 = Offset(p2.dx - (p3.dx - p1.dx) * t, p2.dy - (p3.dy - p1.dy) * t);
    sb.write('C${_n(c1.dx)} ${_n(c1.dy)} ${_n(c2.dx)} ${_n(c2.dy)} ${_n(p2.dx)} ${_n(p2.dy)}');
  }
  return sb.toString();
}

/// 경로(Path)
Path routePath(List<Offset> points, {double curve = 0.5}) {
  final d = routePathData(points, curve: curve);
  return d.isEmpty ? Path() : parseSvgPathData(d);
}

/// 점선 간격(길이, 빈칸)
(double, double)? dashOf(RouteDash d) => switch (d) {
      RouteDash.dot => (2, 8),
      RouteDash.dash => (4, 8),
      RouteDash.solid => null,
    };

/// path를 progress(0~1)까지, 점선 무늬(phase만큼 밀림)로 잘라 낸 경로
Path dashedUpTo(Path path, {double progress = 1, (double, double)? dash, double phase = 0}) {
  final out = Path();
  final metrics = path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (s, m) => s + m.length);
  final limit = total * progress.clamp(0.0, 1.0);
  if (limit <= 0) return out;
  var base = 0.0;
  for (final m in metrics) {
    final end = math.min(m.length, limit - base);
    if (end <= 0) break;
    if (dash == null) {
      out.addPath(m.extractPath(0, end), Offset.zero);
    } else {
      final (on, off) = dash;
      final period = on + off;
      // 무늬 시작점: 이 조각의 누적 거리 + phase
      var start = -((base + phase) % period);
      if (start > 0) start -= period;
      for (var s = start; s < end; s += period) {
        final a = math.max(0.0, s), b = math.min(end, s + on);
        if (b > a) out.addPath(m.extractPath(a, b), Offset.zero);
      }
    }
    base += m.length;
    if (base >= limit) break;
  }
  return out;
}

class RoutePainter extends CustomPainter {
  RoutePainter({
    required this.points,
    required this.color,
    this.curve = 0.35,
    this.progress = 1,
    this.dash = RouteDash.dot,
    this.width = 3,
    this.ends = false,
    this.endFill,
    this.phase = 0,
    this.path,
  });

  final List<Offset> points;
  final Color color;
  final double curve;
  final double progress;
  final RouteDash dash;
  final double width;
  final bool ends;
  final Color? endFill;
  final double phase;

  /// points 대신 직접 경로
  final Path? path;

  @override
  void paint(Canvas canvas, Size size) {
    final p = path ?? routePath(points, curve: curve);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(dashedUpTo(p, progress: progress, dash: dashOf(dash), phase: phase), line);
    if (ends && points.length >= 2 && progress > 0) {
      final r = width * 1.6;
      final fill = Paint()..color = endFill ?? kWhite;
      final ring = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.8;
      for (final (o, show) in [(points.first, true), (points.last, progress >= 0.92)]) {
        if (!show) continue;
        canvas.drawCircle(o, r, fill);
        canvas.drawCircle(o, r, ring);
      }
    }
  }

  @override
  bool shouldRepaint(RoutePainter old) =>
      old.progress != progress ||
      old.phase != phase ||
      old.color != color ||
      old.points != points ||
      old.curve != curve ||
      old.dash != dash ||
      old.width != width ||
      old.ends != ends ||
      old.path != path;
}

/// 루트 라인(상자 좌표의 점들). progress는 부른 쪽이 정한다(그려지기 연출은 [AnimatedRouteLine]).
class RouteLine extends StatelessWidget {
  const RouteLine({
    super.key,
    required this.points,
    this.curve = 0.35,
    this.progress = 1,
    this.dash = RouteDash.dot,
    this.width = 3,
    this.tone = RouteTone.accent,
    this.ends = false,
    this.flow = false,
    this.color,
  });

  final List<Offset> points;
  final double curve;
  final double progress;
  final RouteDash dash;
  final double width;
  final RouteTone tone;
  final bool ends;

  /// 점선 흐르기(배경 루프 — 화면당 최대 2개)
  final bool flow;

  /// tone 대신 직접 색
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final col = color ?? (tone == RouteTone.ink ? c.ink : c.accent);
    RoutePainter painter(double phase) => RoutePainter(
          points: points,
          color: col,
          curve: curve,
          progress: progress,
          dash: dash,
          width: width,
          ends: ends,
          endFill: c.raised,
          phase: phase,
        );
    if (!flow) return ExcludeSemantics(child: CustomPaint(painter: painter(0), size: Size.infinite));
    // 웹 route-flow: 8초에 dashoffset −120
    return ExcludeSemantics(
      child: AmbientLoop(
        period: Dur.loop,
        builder: (context, t, _) => CustomPaint(painter: painter(-t * 120), size: Size.infinite),
      ),
    );
  }
}

/// 그려지기 연출을 가진 루트 라인(play면 delay 뒤 duration 동안 0→1, Ease.inOut). 움직임 줄이기·play=false면 다 그린 모습.
class AnimatedRouteLine extends StatefulWidget {
  const AnimatedRouteLine({
    super.key,
    required this.points,
    this.play = false,
    this.delay = Duration.zero,
    this.duration = Dur.draw,
    this.curve = 0.35,
    this.dash = RouteDash.dot,
    this.width = 3,
    this.tone = RouteTone.accent,
    this.ends = false,
    this.flow = false,
    this.color,
    this.onDrawn,
  });

  final List<Offset> points;
  final bool play;
  final Duration delay;
  final Duration duration;
  final double curve;
  final RouteDash dash;
  final double width;
  final RouteTone tone;
  final bool ends;
  final bool flow;
  final Color? color;
  final VoidCallback? onDrawn;

  @override
  State<AnimatedRouteLine> createState() => _AnimatedRouteLineState();
}

class _AnimatedRouteLineState extends State<AnimatedRouteLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.delay + widget.duration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.play && !reduceMotion(context)) {
      _c.forward().whenComplete(() => widget.onDrawn?.call());
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double get _progress {
    final total = _c.duration!.inMicroseconds;
    if (total == 0) return 1;
    final now = _c.value * total;
    final d = widget.delay.inMicroseconds;
    final p = ((now - d) / widget.duration.inMicroseconds).clamp(0.0, 1.0);
    return Ease.inOut.transform(p);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => RouteLine(
          points: widget.points,
          curve: widget.curve,
          progress: _progress,
          dash: widget.dash,
          width: widget.width,
          tone: widget.tone,
          ends: widget.ends,
          flow: widget.flow && _c.isCompleted,
          color: widget.color,
        ),
      );
}

/// 경로 위 거리 비율 f(0~1)의 점과 접선 각도(라디안) — 종이비행기·핀 비행
(Offset, double)? pointOnPath(Path path, double f) {
  final metrics = path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (s, m) => s + m.length);
  if (total == 0) return null;
  var d = total * f.clamp(0.0, 1.0);
  for (final m in metrics) {
    if (d <= m.length) {
      final tan = m.getTangentForOffset(d);
      if (tan == null) return null;
      return (tan.position, -tan.angle);
    }
    d -= m.length;
  }
  final last = metrics.last.getTangentForOffset(metrics.last.length);
  return last == null ? null : (last.position, -last.angle);
}
