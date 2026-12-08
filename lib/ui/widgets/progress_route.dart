// 루트 모양 진행 막대(명세 §6.1 ProgressRoute): 트랙 lineStrong 점선(굵기 3, dash 2·8, 둥근 끝) / 채움 accent 실선 3 /
// 앞 끝 브랜드 핀 16(pinHead). 값이 바뀌면 이전 값에서 새 값으로 450ms Ease.out. fromZero면 첫 그림에 0부터.
// 접근성: 진행 막대(이름 label, 값 'n%' 또는 valueText).
import 'package:flutter/widgets.dart';

import '../brand/logo.dart';
import '../graphics/route_line.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';

class ProgressRoute extends StatefulWidget {
  const ProgressRoute({
    super.key,
    required this.value,
    this.height = 24,
    this.fromZero = false,
    this.pinHead = true,
    this.label,
    this.valueText,
  });

  /// 0~1
  final double value;
  final double height;
  final bool fromZero;
  final bool pinHead;
  final String? label;

  /// 읽어 줄 값(예 '11개 중 5개'). 없으면 퍼센트
  final String? valueText;

  @override
  State<ProgressRoute> createState() => _ProgressRouteState();
}

class _ProgressRouteState extends State<ProgressRoute> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  double _from = 0, _to = 0;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: Dur.slow, value: 1);
    _to = widget.value.clamp(0.0, 1.0);
    _from = widget.fromZero ? 0 : _to;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.fromZero && _c.value == 1 && _from != _to && !_started) {
      _started = true;
      if (reduceMotion(context)) {
        _from = _to;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  bool _started = false;

  @override
  void didUpdateWidget(ProgressRoute old) {
    super.didUpdateWidget(old);
    final v = widget.value.clamp(0.0, 1.0);
    if (v == _to) return;
    _from = _current;
    _to = v;
    if (reduceMotion(context)) {
      _from = _to;
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  double get _current => _from + (_to - _from) * Ease.out.transform(_c.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Semantics(
      label: widget.label,
      value: widget.valueText ?? '${(_to * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox(
        height: widget.height,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: _ProgressPainter(_current, c.lineStrong, c.accent, c.onAccent, c.bg, widget.pinHead),
          ),
        ),
      ),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.v, this.track, this.fill, this.glyph, this.ring, this.pin);
  final double v;
  final Color track, fill, glyph, ring;
  final bool pin;

  @override
  void paint(Canvas canvas, Size size) {
    const pinW = 16.0;
    final y = size.height - 3;
    final left = pin ? pinW / 2 : 1.5, right = size.width - (pin ? pinW / 2 : 1.5);
    final line = Path()
      ..moveTo(left, y)
      ..lineTo(right, y);
    canvas.drawPath(
      dashedUpTo(line, dash: (2, 8)),
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    final x = left + (right - left) * v;
    if (v > 0) {
      canvas.drawLine(
        Offset(left, y),
        Offset(x, y),
        Paint()
          ..color = fill
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    if (pin) {
      final box = Rect.fromLTWH(x - pinW / 2, y - pinW * 1.25, pinW, pinW * 1.25);
      canvas
        ..save()
        ..translate(box.left, box.top);
      BrandPinPainter(fill: fill, glyph: glyph, ring: ring).paint(canvas, box.size);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ProgressPainter old) => old.v != v || old.fill != fill || old.track != track;
}
