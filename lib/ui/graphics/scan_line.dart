// 스캔 선(명세 §6.2-7 ScanLine, 웹 ui/motion/scan-line.tsx): 장소를 찾는 중 — 감싼 상자 위를 흰 빛 선이 위아래로 훑는다.
// 선 높이 2(흰 70%) + 위아래 8은 같은 선의 투명도 0.2 띠 두 개(그라데이션 아님). 1.6초에 위 → 아래, 왕복 반복(ease-in-out).
// 움직임 줄이기면 가운데 멈춘 선이 1.2초 깜빡임. 장식('장소 찾는 중' 글자는 카드가 따로 씀). 부모 Stack에 Positioned.fill로 넣는다.
import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import '../theme/tripin_colors.dart';

class ScanLine extends StatefulWidget {
  const ScanLine({super.key});

  @override
  State<ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<ScanLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  bool? _reduce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = reduceMotion(context);
    if (_reduce == r) return;
    _reduce = r;
    if (r) {
      _c.duration = const Duration(milliseconds: 1200);
      _c.repeat();
    } else {
      _c.duration = Dur.scan;
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final white = TripinColors.of(context).onScrim;
    final reduce = _reduce ?? false;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              painter: _ScanPainter(white, reduce ? 0.5 : Ease.inOut.transform(_c.value), reduce ? _blink(_c.value) : 1),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }

  static double _blink(double p) => p <= 0.4 ? 0.35 + 0.65 * (p / 0.4) : (p <= 0.8 ? 1 - 0.65 * ((p - 0.4) / 0.4) : 0.35);
}

class _ScanPainter extends CustomPainter {
  _ScanPainter(this.color, this.y, this.alpha);
  final Color color;
  final double y;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * y;
    final band = Paint()..color = color.withValues(alpha: 0.2 * alpha);
    canvas.drawRect(Rect.fromLTWH(0, cy - 1 - 8, size.width, 8), band);
    canvas.drawRect(Rect.fromLTWH(0, cy + 1, size.width, 8), band);
    canvas.drawRect(Rect.fromLTWH(0, cy - 1, size.width, 2), Paint()..color = color.withValues(alpha: 0.7 * alpha));
  }

  @override
  bool shouldRepaint(_ScanPainter old) => old.y != y || old.alpha != alpha || old.color != color;
}
