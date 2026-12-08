// 긴 기다림 표시(명세 §6.2-7 RouteLoader, 웹 ui/motion/route-loader.tsx): 핀 둘 사이에 루트가 그려졌다 지워지는 루프.
// m 120×40 · l 168×56. 1.8초 주기(그려짐 0→50%, 지워짐 50→100%, ease-in-out). 움직임 줄이기면 다 그린 루트가 1.2초 깜빡임.
// 그림의 이름은 label(무엇을 기다리는지).
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../brand/logo.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';

enum RouteLoaderSize { m, l }

class RouteLoader extends StatefulWidget {
  const RouteLoader({super.key, required this.label, this.size = RouteLoaderSize.m});

  final String label;
  final RouteLoaderSize size;

  @override
  State<RouteLoader> createState() => _RouteLoaderState();
}

class _RouteLoaderState extends State<RouteLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = reduceMotion(context);
    final d = reduce ? const Duration(milliseconds: 1200) : Dur.wait;
    if (_c.duration != d || !_c.isAnimating) {
      _c.duration = d;
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final l = widget.size == RouteLoaderSize.l;
    final w = l ? 168.0 : 120.0, h = l ? 56.0 : 40.0;
    final reduce = reduceMotion(context);
    return Semantics(
      label: widget.label,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: w,
        height: h,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: _LoaderPainter(c.accent, c.bg, _c.value, reduce: reduce, large: l),
          ),
        ),
      ),
    );
  }
}

class _LoaderPainter extends CustomPainter {
  _LoaderPainter(this.accent, this.bg, this.t, {required this.reduce, required this.large});
  final Color accent, bg;
  final double t;
  final bool reduce, large;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pin = large ? 22.0 : 16.0;
    final y = h - 6;
    final ax = pin / 2 + 2, bx = w - pin / 2 - 2;
    // 웹: M ax (y − pin/2) Q (w/2) (−h·0.35) bx (y − pin/2)
    final d = 'M$ax ${y - pin * 0.5}Q${w / 2} ${-h * 0.35} $bx ${y - pin * 0.5}';
    final path = parseSvgPathData(d);
    final metric = path.computeMetrics().first;
    final len = metric.length;
    // route-wait: dashoffset 1 → 0 → −1 (pathLength 1, dasharray 1 1) — 0~50% 앞에서부터 그려짐, 50~100% 앞에서부터 지워짐
    double a, b;
    var alpha = 1.0;
    if (reduce) {
      a = 0;
      b = len;
      final p = t % 1;
      alpha = p <= 0.4 ? 0.45 + 0.55 * (p / 0.4) : (p <= 0.8 ? 1 - 0.55 * ((p - 0.4) / 0.4) : 0.45);
    } else {
      final e = Ease.inOut.transform(t);
      if (e <= 0.5) {
        a = 0;
        b = len * (e / 0.5);
      } else {
        a = len * ((e - 0.5) / 0.5);
        b = len;
      }
    }
    if (b > a) {
      canvas.drawPath(
        metric.extractPath(a, b),
        Paint()
          ..color = accent.withValues(alpha: accent.a * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final x in [ax, bx]) {
      final box = Rect.fromLTWH(x - pin / 2, y - pin * 1.25, pin, pin * 1.25);
      canvas
        ..save()
        ..translate(box.left, box.top);
      BrandPinPainter(fill: accent, glyph: bg, ring: bg).paint(canvas, box.size);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LoaderPainter old) => old.t != t || old.accent != accent || old.reduce != reduce;
}
