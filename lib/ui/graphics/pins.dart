// 핀(명세 §6.2-7 PinDrop, §6.3 PinBitmaps 모양, 웹 ui/pin-markup.ts·ui/motion/pin-drop.tsx).
// 모양 하나를 painter로 두고 위젯(PinDrop 등)·지도 비트맵(PinBitmaps)·비행(flyPin)이 함께 쓴다.
// - brand: 로고 핀(주홍 + 흰 재생 삼각형), 폭 size, 높이 size × 1.25, 끝점 = 아래 가운데
// - category: 로고 실루엣(종류 색 또는 주홍) + 머리 가운데 종류 아이콘
// - reel: 원(지름 size, 사진 cover 또는 종류 색 + 종류 아이콘 흰색) + 종류 색 테 3 + 아래 꼬리 + 끝점 주홍 점 6
// - number: 원 28 accent + 흰 숫자 caption 700 / stay: 원 28 ink + cat-stay 아이콘
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../data/models/save.dart' show PlaceCategory;
import '../brand/logo.dart';
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

export '../brand/logo.dart' show BrandPin, LogoMark;

enum PinKind { brand, category, reel, number, stay }

/// 핀 색 기준: accent(주홍 몸통) · category(종류 색 몸통)
enum PinTone { accent, category }

/// 핀 상자 크기
Size pinBoxSize(PinKind kind, double size) => switch (kind) {
      PinKind.brand || PinKind.category => Size(size, size * 1.25),
      PinKind.reel => Size(size, size + (size * 0.25).roundToDouble() + 3),
      PinKind.number || PinKind.stay => Size(size, size),
    };

/// 상자 안 좌표가 닿는 점(끝점). 원형 핀은 가운데.
Offset pinAnchor(PinKind kind, double size) {
  final b = pinBoxSize(kind, size);
  return switch (kind) {
    PinKind.brand || PinKind.category => Offset(b.width / 2, b.height),
    PinKind.reel => Offset(b.width / 2, b.height - 3),
    PinKind.number || PinKind.stay => Offset(b.width / 2, b.height / 2),
  };
}

/// 핀 한 개를 box(상자) 안에 그린다. photo가 있으면 릴스 핀 머리를 사진으로.
void paintPin(
  Canvas canvas,
  Rect box,
  PinKind kind,
  TripinColors c, {
  PlaceCategory? category,
  PinTone tone = PinTone.accent,
  int? num,
  ui.Image? photo,
  TextStyle? numStyle,
  bool selected = false,
}) {
  final cat = c.cat(category ?? PlaceCategory.other);
  switch (kind) {
    case PinKind.brand:
      canvas
        ..save()
        ..translate(box.left, box.top);
      BrandPinPainter(fill: c.accent, glyph: c.onAccent, ring: c.bg).paint(canvas, box.size);
      canvas.restore();
    case PinKind.category:
      final fill = tone == PinTone.category ? cat.bg : c.accent;
      final fg = tone == PinTone.category ? cat.fg : c.onAccent;
      canvas
        ..save()
        ..translate(box.left, box.top);
      BrandPinPainter(
        fill: fill,
        ring: c.bg,
        icon: (cv, head) {
          final s = head.width * 0.6;
          paintIcon(cv, categoryIcon(category ?? PlaceCategory.other), Rect.fromCenter(center: head.center, width: s, height: s), color: fg);
        },
      ).paint(canvas, box.size);
      canvas.restore();
    case PinKind.reel:
      final d = box.width;
      final head = Rect.fromLTWH(box.left, box.top, d, d);
      final tail = (d * 0.25).roundToDouble();
      // 바깥 바탕색 테 1.5(꼬리보다 먼저 — 꼬리가 테를 덮어 머리와 이어지게)
      canvas.drawCircle(head.center, d / 2 + 1.5, Paint()..color = c.bg);
      // 꼬리(종류 색 삼각형)
      final tw = (d * 0.36).roundToDouble();
      final tx = box.left + (d - tw) / 2;
      final ty = box.top + d - 2;
      canvas.drawPath(
        Path()
          ..moveTo(tx, ty)
          ..lineTo(tx + tw, ty)
          ..lineTo(tx + tw / 2, ty + tail + 2)
          ..close(),
        Paint()..color = cat.bg,
      );
      // 종류 색 테 3 + 안
      canvas.drawCircle(head.center, d / 2, Paint()..color = cat.bg);
      final inner = head.deflate(3);
      if (photo != null) {
        canvas.save();
        canvas.clipPath(Path()..addOval(inner));
        paintImage(canvas: canvas, rect: inner, image: photo, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
        canvas.restore();
      } else {
        final iw = (d * 0.5).roundToDouble();
        paintIcon(canvas, categoryIcon(category ?? PlaceCategory.other), Rect.fromCenter(center: head.center, width: iw, height: iw), color: cat.fg);
      }
      // 끝점 주홍 점 6(바탕 테 1.5)
      final tip = Offset(box.left + d / 2, box.bottom - 3);
      canvas.drawCircle(tip, 4.5, Paint()..color = c.bg);
      canvas.drawCircle(tip, 3, Paint()..color = c.accent);
    case PinKind.number:
    case PinKind.stay:
      final center = box.center;
      final r = box.width / 2;
      canvas.drawCircle(center, r + (selected ? 3 : 1.5), Paint()..color = c.bg);
      canvas.drawCircle(center, r, Paint()..color = kind == PinKind.number ? c.accent : c.ink);
      if (kind == PinKind.stay) {
        final iw = box.width * 0.57;
        paintIcon(canvas, TI.catStay, Rect.fromCenter(center: center, width: iw, height: iw), color: c.onInk);
      } else if (num != null) {
        final tp = TextPainter(
          text: TextSpan(text: '$num', style: (numStyle ?? const TextStyle()).copyWith(color: c.onAccent)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
        tp.dispose();
      }
  }
}

/// 핀 그림 위젯(움직임 없음)
class PinGlyph extends StatelessWidget {
  const PinGlyph({super.key, this.kind = PinKind.brand, this.category, this.tone = PinTone.accent, this.size = 32, this.num});

  final PinKind kind;
  final PlaceCategory? category;
  final PinTone tone;
  final double size;
  final int? num;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: pinBoxSize(kind, size),
        child: CustomPaint(
          painter: _PinPainter(kind, c, category: category, tone: tone, num: num, numStyle: TripinText.tabular(t.captionStrong.copyWith(fontWeight: FontWeight.w700))),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  const _PinPainter(this.kind, this.c, {this.category, this.tone = PinTone.accent, this.num, this.numStyle});
  final PinKind kind;
  final TripinColors c;
  final PlaceCategory? category;
  final PinTone tone;
  final int? num;
  final TextStyle? numStyle;

  @override
  void paint(Canvas canvas, Size size) =>
      paintPin(canvas, Offset.zero & size, kind, c, category: category, tone: tone, num: num, numStyle: numStyle);

  @override
  bool shouldRepaint(_PinPainter old) =>
      old.kind != kind || old.c != c || old.category != category || old.tone != tone || old.num != num;
}

/// 종류 핀(로고 실루엣 + 종류 아이콘)
class CategoryPin extends StatelessWidget {
  const CategoryPin({super.key, required this.category, this.size = 32, this.tone = PinTone.category});
  final PlaceCategory category;
  final double size;
  final PinTone tone;

  @override
  Widget build(BuildContext context) => PinGlyph(kind: PinKind.category, category: category, size: size, tone: tone);
}

/// 번호 핀(원 28 accent + 흰 숫자)
class NumberPin extends StatelessWidget {
  const NumberPin(this.num, {super.key, this.size = 28});
  final int num;
  final double size;

  @override
  Widget build(BuildContext context) => PinGlyph(kind: PinKind.number, num: num, size: size);
}

/// 떨어지는 핀(명세 §6.2-7): 위 28에서 떨어짐(200ms easeIn) → 닿으면 scaleY 0.8·scaleX 1.15(80ms) → Springs.pop으로 1
/// → 바닥 물결(원 0 → 1.6배, 450ms, 투명도 0.35 → 0). bob이면 선 뒤 가끔 까딱(8초 배경 루프).
/// 상자 = 핀 상자(끝점 = 아래 가운데). 움직임 줄이기·play=false면 선 모습.
class PinDrop extends StatefulWidget {
  const PinDrop({
    super.key,
    this.kind = PinKind.brand,
    this.category,
    this.tone = PinTone.accent,
    this.size = 40,
    this.play = false,
    this.delay = Duration.zero,
    this.ripple = true,
    this.bob = false,
    this.onLanded,
    this.semanticsLabel,
    this.num,
  });

  final PinKind kind;
  final PlaceCategory? category;
  final PinTone tone;
  final double size;
  final bool play;
  final Duration delay;
  final bool ripple;
  final bool bob;
  final VoidCallback? onLanded;
  final String? semanticsLabel;
  final int? num;

  /// 떨어짐 200 + 찌그러짐 80 + 스프링 + 물결 450 — 전체 길이
  static const fall = Duration(milliseconds: 200), squash = Duration(milliseconds: 80), rippleLen = Duration(milliseconds: 450);

  @override
  State<PinDrop> createState() => _PinDropState();
}

class _PinDropState extends State<PinDrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  static final _pop = SpringCurve(Springs.pop);
  late final Duration _total;
  bool _started = false;
  bool _landed = false;

  @override
  void initState() {
    super.initState();
    final spring = _pop.duration;
    final afterLand = spring > PinDrop.rippleLen ? spring : PinDrop.rippleLen;
    _total = widget.delay + PinDrop.fall + PinDrop.squash + afterLand;
    _c = AnimationController(vsync: this, duration: _total)..addListener(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.play && !reduceMotion(context)) {
      _c.forward();
    } else {
      _c.value = 1;
      _landed = true;
    }
  }

  void _tick() {
    if (_landed) return;
    if (_ms >= (widget.delay + PinDrop.fall).inMicroseconds / 1000) {
      _landed = true;
      widget.onLanded?.call();
    }
  }

  double get _ms => _c.value * _total.inMicroseconds / 1000;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // (dy, sx, sy, opacity, ripple 0~1 또는 null)
  (double, double, double, double, double?) _frame() {
    if (_c.value >= 1) return (0, 1, 1, 1, null);
    final t = _ms - widget.delay.inMicroseconds / 1000;
    if (t < 0) return (-28, 1, 1, 0, null);
    const fall = 200.0, sq = 80.0;
    if (t < fall) {
      final p = Curves.easeIn.transform(t / fall);
      return (-28 * (1 - p), 1, 1, (t / 60).clamp(0.0, 1.0), null);
    }
    final r = ((t - fall) / 450).clamp(0.0, 1.0);
    if (t < fall + sq) {
      final p = (t - fall) / sq;
      return (0, 1 + 0.15 * p, 1 - 0.2 * p, 1, r);
    }
    final p = _pop.transform(((t - fall - sq) / _pop.duration.inMilliseconds).clamp(0.0, 1.0));
    return (0, 1.15 + (1 - 1.15) * p, 0.8 + (1 - 0.8) * p, 1, r >= 1 ? null : r);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final box = pinBoxSize(widget.kind, widget.size);
    final anchor = pinAnchor(widget.kind, widget.size);
    Widget pin = PinGlyph(kind: widget.kind, category: widget.category, tone: widget.tone, size: widget.size, num: widget.num);
    if (widget.bob) {
      pin = AmbientLoop(
        period: Dur.loop,
        builder: (context, t, child) {
          // 웹 @keyframes bob: 0·14·100% 제자리, 5% 위 4 + −5°, 9% 제자리 + 2°
          double y = 0, r = 0;
          if (t < 0.05) {
            y = -4 * t / 0.05;
            r = -5 * t / 0.05;
          } else if (t < 0.09) {
            final p = (t - 0.05) / 0.04;
            y = -4 * (1 - p);
            r = -5 + 7 * p;
          } else if (t < 0.14) {
            r = 2 * (1 - (t - 0.09) / 0.05);
          }
          return Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.translationValues(0, y, 0)..rotateZ(r * 3.14159265 / 180),
            child: child,
          );
        },
        child: pin,
      );
    }
    final rippleColor = widget.tone == PinTone.category ? c.cat(widget.category ?? PlaceCategory.other).bg : c.accent;
    final body = AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final (dy, sx, sy, o, rip) = _frame();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (widget.ripple && rip != null)
              Positioned(
                left: anchor.dx - widget.size * 0.5,
                top: anchor.dy - widget.size * 0.16,
                width: widget.size,
                height: widget.size * 0.32,
                child: Transform.scale(
                  scale: 1.6 * Ease.out.transform(rip),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: OvalBorder(side: BorderSide(color: rippleColor.withValues(alpha: 0.35 * (1 - rip)), width: 2)),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: Opacity(
                opacity: o,
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.translationValues(0, dy, 0)..scaleByDouble(sx, sy, 1, 1),
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
      child: pin,
    );
    final sized = RepaintBoundary(child: SizedBox.fromSize(size: box, child: body));
    if (widget.semanticsLabel == null) return ExcludeSemantics(child: sized);
    return Semantics(label: widget.semanticsLabel, image: true, excludeSemantics: true, child: sized);
  }
}

/// 핀 머리 가운데(끝점 기준 오프셋) — 누름 판정 원(반경 22)의 가운데
Offset pinHeadFromTip(PinKind kind, double size) {
  final b = pinBoxSize(kind, size);
  final a = pinAnchor(kind, size);
  return switch (kind) {
    PinKind.reel => Offset(0, size / 2 - a.dy),
    PinKind.brand || PinKind.category => Offset(0, BrandPinPainter.headRect(b).center.dy - a.dy),
    PinKind.number || PinKind.stay => Offset.zero,
  };
}

final _dropPop = SpringCurve(Springs.pop);

/// 핀 떨어짐 시간축(명세 §6.2-7): 위 28에서 200ms easeIn → 찌그러짐 80ms(1.15·0.8) → Springs.pop으로 1, 물결 450ms.
/// ms = 시작 뒤 지난 시간. 끝나면 null(그냥 선 모습).
({double dy, double sx, double sy, double opacity, double? ripple})? pinDropFrame(double ms) {
  if (ms < 0) return (dy: -28, sx: 1, sy: 1, opacity: 0, ripple: null);
  if (ms < 200) {
    return (dy: -28 * (1 - Curves.easeIn.transform(ms / 200)), sx: 1, sy: 1, opacity: (ms / 60).clamp(0.0, 1.0), ripple: null);
  }
  final r = (ms - 200) / 450;
  if (ms < 280) {
    final q = (ms - 200) / 80;
    return (dy: 0, sx: 1 + 0.15 * q, sy: 1 - 0.2 * q, opacity: 1, ripple: r);
  }
  final sp = (ms - 280) / _dropPop.duration.inMilliseconds;
  if (sp >= 1 && r >= 1) return null;
  final q = _dropPop.transform(sp.clamp(0.0, 1.0));
  return (dy: 0, sx: 1.15 - 0.15 * q, sy: 0.8 + 0.2 * q, opacity: 1, ripple: r < 1 ? r : null);
}
