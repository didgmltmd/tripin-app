// 여권 도장(명세 §6.2-7 PassportStamp, 웹 ui/motion/passport-stamp.tsx).
// 이중 원(바깥 3·안 1.5, accent) + 위 둥근 글자(micro 800 accentText, 원을 따라) + 가운데 마크(로고 핀·체크·도시 코드)
// + 아래 날짜(micro 700, YYYY.MM.DD). 회전 = seed로 −8°~+8°. 28·64는 96 그림을 그대로 줄인다.
// play: 1.4배·투명도 0.6에서 120ms 가속(easeInCubic)으로 1배에 닿음 → 닿는 프레임에 onStamp(햅틱은 부른 쪽 — heavy)
//       → 0.96 → 1(Springs.pop) → 잉크 번짐(같은 원 1 → 1.08배, 투명도 0.25 → 0, 300ms).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../util/seeded.dart';
import '../brand/logo.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

/// 가운데 마크
sealed class StampMark {
  const StampMark();
  static const logo = _LogoMark();
  static const check = _CheckMark();
  const factory StampMark.code(String code) = _CodeMark;
}

class _LogoMark extends StampMark {
  const _LogoMark();
}

class _CheckMark extends StampMark {
  const _CheckMark();
}

class _CodeMark extends StampMark {
  const _CodeMark(this.code);
  final String code;
}

/// 도장 그림 기준 지름(이 크기로 그린 뒤 size로 줄임 — 글자가 12 아래로 그려지지 않게)
const double _kBase = 96;

class PassportStamp extends StatefulWidget {
  const PassportStamp({
    super.key,
    required this.text,
    this.date,
    this.mark = StampMark.logo,
    this.size = 96,
    this.play = false,
    this.delay = Duration.zero,
    this.semanticsLabel,
    this.seed = 0,
    this.onStamp,
    this.decorative = false,
  });

  final String text;

  /// 'YYYY.MM.DD'
  final String? date;
  final StampMark mark;

  /// 28 · 64 · 96
  final double size;
  final bool play;
  final Duration delay;
  final String? semanticsLabel;
  final int seed;

  /// 종이에 닿는 프레임(부른 쪽이 Haptics.heavy)
  final VoidCallback? onStamp;

  /// 장면이 이미 말하면 장식
  final bool decorative;

  /// 회전(도) — seed로 −8~+8
  static double angleOf(int seed) => seeded(seed)() * 16 - 8;

  @override
  State<PassportStamp> createState() => _PassportStampState();
}

class _PassportStampState extends State<PassportStamp> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  static final _pop = SpringCurve(Springs.pop);
  static const _hit = Duration(milliseconds: 120);
  static const _bleed = Duration(milliseconds: 300);
  bool _started = false;
  bool _hitFired = false;

  Duration get _total {
    final after = _pop.duration > _bleed ? _pop.duration : _bleed;
    return widget.delay + _hit + after;
  }

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _total)..addListener(_watchHit);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.play && !reduceMotion(context)) {
      _c.forward();
    } else {
      // 끝 모습으로 바로. play:false(이미 찍힌 도장)면 onStamp를 부르지 않는다 — 값을 넣기 전에 막아야 리스너가 안 부름(I 통합, W1 보고).
      // play인데 움직임 줄이기면 '닿는 순간' = 첫 프레임 뒤 한 번(그리는 중에 부른 쪽 setState가 나지 않게).
      _hitFired = true;
      _c.value = 1;
      if (widget.play) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onStamp?.call();
        });
      }
    }
  }

  void _watchHit() {
    if (_hitFired) return;
    if (_ms >= (widget.delay + _hit).inMicroseconds / 1000) {
      _hitFired = true;
      widget.onStamp?.call();
    }
  }

  double get _ms => _c.value * _total.inMicroseconds / 1000;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // (scale, opacity, bleed 0~1 또는 null)
  (double, double, double?) _frame() {
    if (_c.value >= 1) return (1, 1, null);
    final t = _ms - widget.delay.inMicroseconds / 1000;
    if (t < 0) return (1.4, 0, null);
    if (t < 120) {
      final p = Curves.easeInCubic.transform(t / 120);
      return (1.4 - 0.4 * p, 0.6 + 0.4 * p, null);
    }
    final after = t - 120;
    final sp = (after / _pop.duration.inMilliseconds).clamp(0.0, 1.0);
    // 닿은 뒤 0.96 → 1
    final s = sp < 0.15 ? 1 - 0.04 * (sp / 0.15) : 0.96 + 0.04 * _pop.transform(((sp - 0.15) / 0.85).clamp(0.0, 1.0));
    final b = (after / 300).clamp(0.0, 1.0);
    return (s, 1, b >= 1 ? null : b);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final angle = PassportStamp.angleOf(widget.seed) * math.pi / 180;
    final k = widget.size / _kBase;
    _StampPainter painterOf(double? bleed) => _StampPainter(
          ring: c.accent,
          text: c.accentText,
          label: widget.text,
          date: widget.date,
          mark: widget.mark,
          textStyle: t.micro,
          codeStyle: t.title2,
          bleed: bleed,
        );
    final body = AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final (s, o, b) = _frame();
        return Opacity(
          opacity: o,
          child: Transform.rotate(
            angle: angle,
            child: Transform.scale(
              scale: s * k,
              child: SizedBox.square(dimension: _kBase, child: CustomPaint(painter: painterOf(b))),
            ),
          ),
        );
      },
    );
    final sized = RepaintBoundary(
      child: SizedBox.square(dimension: widget.size, child: OverflowBox(maxWidth: _kBase, maxHeight: _kBase, child: body)),
    );
    if (widget.decorative) return ExcludeSemantics(child: sized);
    return Semantics(label: widget.semanticsLabel ?? widget.text, image: true, excludeSemantics: true, child: sized);
  }
}

class _StampPainter extends CustomPainter {
  _StampPainter({
    required this.ring,
    required this.text,
    required this.label,
    required this.date,
    required this.mark,
    required this.textStyle,
    required this.codeStyle,
    this.bleed,
  });

  final Color ring, text;
  final String label;
  final String? date;
  final StampMark mark;
  final TextStyle textStyle, codeStyle;
  final double? bleed;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final center = Offset(cx, cx);
    final rOut = cx - 2;
    final rIn = cx - 24;
    final outer = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final inner = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final b = bleed;
    if (b != null) {
      canvas.drawCircle(
        center,
        rOut * (1 + 0.08 * Ease.out.transform(b)),
        Paint()
          ..color = ring.withValues(alpha: ring.a * 0.25 * (1 - b))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
    }
    canvas.drawCircle(center, rOut, outer);
    canvas.drawCircle(center, rIn, inner);
    final ts = textStyle.copyWith(color: text, fontWeight: FontWeight.w800, letterSpacing: 12 * 0.14);
    _arcText(canvas, center, cx - 17, label, ts, top: true);
    final d = date;
    if (d != null) {
      _arcText(canvas, center, cx - 8, d, TripinText.tabular(ts.copyWith(fontWeight: FontWeight.w700, letterSpacing: 12 * 0.08)), top: false);
    }
    switch (mark) {
      case _LogoMark():
        final ms = (rIn * 1.05).roundToDouble();
        canvas
          ..save()
          ..translate(cx - ms / 2, cx - ms / 2)
          ..scale(ms / 24);
        canvas.drawPath(
          Path.from(parseLogo())..fillType = PathFillType.evenOdd,
          Paint()..color = ring,
        );
        canvas.restore();
      case _CheckMark():
        final p = Path()
          ..moveTo(cx - rIn * 0.45, cx)
          ..relativeLineTo(rIn * 0.3, rIn * 0.3)
          ..relativeLineTo(rIn * 0.6, -rIn * 0.6);
        canvas.drawPath(
          p,
          Paint()
            ..color = ring
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      case _CodeMark(:final code):
        final tp = TextPainter(
          text: TextSpan(text: code, style: codeStyle.copyWith(color: text, fontWeight: FontWeight.w800, letterSpacing: 22 * 0.06)),
          textDirection: TextDirection.ltr,
        )..layout();
        // 안쪽 원(지름 2·rIn)에 들어가게 줄임
        final fit = (rIn * 1.7 / tp.width).clamp(0.0, 1.0);
        canvas
          ..save()
          ..translate(center.dx, center.dy)
          ..scale(fit);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
        tp.dispose();
    }
  }

  /// 원을 따라 글자를 놓는다. top이면 위쪽 호(왼쪽 → 오른쪽, 글자 머리가 바깥), 아니면 아래쪽 호(왼쪽 → 오른쪽, 머리가 안쪽).
  void _arcText(Canvas canvas, Offset c, double r, String s, TextStyle style, {required bool top}) {
    final glyphs = s.characters.toList();
    final painters = [
      for (final g in glyphs)
        TextPainter(text: TextSpan(text: g, style: style), textDirection: TextDirection.ltr)..layout(),
    ];
    final spacing = style.letterSpacing ?? 0;
    final widths = [for (final p in painters) p.width];
    final total = widths.fold<double>(0, (a, w) => a + w) - spacing;
    // 글자 기준선이 반지름 r 위에 오게. 위 호는 −90°에서, 아래 호는 +90°에서 가운데 맞춤
    var acc = -total / 2;
    for (var i = 0; i < painters.length; i++) {
      final w = widths[i];
      final mid = acc + (w - spacing) / 2;
      final theta = mid / r; // 호 길이 → 각도
      canvas.save();
      if (top) {
        canvas.translate(c.dx, c.dy);
        canvas.rotate(theta);
        canvas.translate(0, -r);
        final p = painters[i];
        p.paint(canvas, Offset(-(w - spacing) / 2, -p.height * 0.72));
      } else {
        canvas.translate(c.dx, c.dy);
        canvas.rotate(-theta);
        canvas.translate(0, r);
        final p = painters[i];
        p.paint(canvas, Offset(-(w - spacing) / 2, -p.height * 0.62));
      }
      canvas.restore();
      acc += w;
    }
    for (final p in painters) {
      p.dispose();
    }
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.bleed != bleed || old.ring != ring || old.label != label || old.date != date || old.mark != mark;
}

/// 로고 path(24 격자, evenodd)
Path parseLogo() => _logoPath;
final Path _logoPath = () {
  final p = Path.from(logoSilhouettePath)..addPath(logoPlayPath, Offset.zero);
  return p;
}();
