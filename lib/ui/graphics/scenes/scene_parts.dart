// 장면 조각(명세 §6.2-8, 웹 ui/graphics/scenes/parts.tsx): 지도 조각·작은 릴스·핀·티켓 윤곽·루트 조각 터짐.
// 모두 캔버스에 그리는 함수(장면 viewBox 좌표). 색은 토큰만(graphics.css scene-* 규칙 그대로).
// W1(온보딩·완료 장면)도 이 함수들로 조립한다: SceneCanvas(viewBox:, paint: (canvas, c) {...}).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../../data/models/save.dart' show PlaceCategory;
import '../../../util/js_num.dart';
import '../../../util/seeded.dart';
import '../../brand/logo.dart';
import '../../icons/tripin_icon.dart';
import '../../motion/motion.dart';
import '../../theme/tripin_colors.dart';
import '../pattern.dart' show closedPath;

Paint _fill(Color c, [double o = 1]) => Paint()..color = c.withValues(alpha: c.a * o);
Paint _stroke(Color c, double w, {double o = 1, bool round = false}) => Paint()
  ..color = c.withValues(alpha: c.a * o)
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
  ..strokeJoin = round ? StrokeJoin.round : StrokeJoin.miter;

Path _dash(Path p, double on, double off) => dashPath(p, dashArray: CircularIntervalList<double>([on, off]));

/// 지도 조각(종이 위 옅은 지도): 둥근 사각 + 물·공원 얼룩 + 등고선 네 겹 + 흰 길 두 줄
void paintMapPatch(Canvas canvas, Rect r, TripinColors c, {int seed = 3, double radius = 14}) {
  final rnd = seeded(seed);
  final x = r.left, y = r.top, w = r.width, h = r.height;
  final cx = x + w * (0.3 + rnd() * 0.4);
  final cy = y + h * (0.35 + rnd() * 0.3);
  final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
  canvas.drawRRect(rr, _fill(c.g.sandSoft));
  canvas
    ..save()
    ..clipRRect(rr);
  canvas.drawOval(Rect.fromCenter(center: Offset(x + w * 0.82, y + h * 0.18), width: w * 0.44, height: h * 0.32), _fill(c.g.skySoft));
  canvas.drawOval(Rect.fromCenter(center: Offset(x + w * 0.14, y + h * 0.86), width: w * 0.4, height: h * 0.28), _fill(c.g.matchaSoft));
  for (var k = 1; k <= 4; k++) {
    final q0 = math.min(w, h) * 0.12 * k;
    final pts = <(double, double)>[];
    for (var i = 0; i < 14; i++) {
      final t = (i / 14) * math.pi * 2;
      final q = q0 * (1 + 0.14 * math.sin(2 * t + k) + 0.06 * math.sin(3 * t));
      pts.add((cx + math.cos(t) * q * 1.2, cy + math.sin(t) * q * 0.8));
    }
    canvas.drawPath(parseSvgPathData(closedPath(pts)), _stroke(c.g.inkSoft, 1, o: 0.35));
  }
  final road = Path()
    ..moveTo(x, y + h * 0.62)
    ..cubicTo(x + w * 0.35, y + h * 0.5, x + w * 0.6, y + h * 0.78, x + w, y + h * 0.6)
    ..moveTo(x + w * 0.58, y)
    ..lineTo(x + w * 0.46, y + h);
  canvas.drawPath(road, _stroke(c.raised, 5, round: true));
  canvas.restore();
  canvas.drawRRect(rr.deflate(0.5), _stroke(c.line, 1));
}

/// 작은 릴스 카드(세로 9:16): 종류 색 면 + 재생 원 + 길이 알약 + 캡션 막대 + 아래 장소 칩(주홍 핀 점). 가운데 (x, y), 폭 w, 회전(도)
void paintMiniReel(Canvas canvas, Offset center, double w, PlaceCategory cat, TripinColors c, {double rot = 0, int lines = 2}) {
  final h = w * 16 / 9;
  final pr = w * 0.12;
  final left = -w / 2, top = -h / 2, pad = w * 0.09;
  final cc = c.cat(cat);
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..rotate(rot * math.pi / 180);
  canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, h), Radius.circular(w * 0.14)), _fill(cc.bg));
  final pc = Offset(left + pad + pr, top + pad + pr);
  canvas.drawCircle(pc, pr, _fill(c.scrim));
  final t = pr * 0.46;
  canvas.drawPath(
    Path()
      ..moveTo(pc.dx - t * 0.7, pc.dy - t)
      ..lineTo(pc.dx + t, pc.dy)
      ..lineTo(pc.dx - t * 0.7, pc.dy + t)
      ..close(),
    _fill(c.onScrim),
  );
  final dw = w * 0.36, dh = pr * 1.5;
  final dx = -left - pad - dw, dy = pc.dy - dh / 2;
  canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(dx, dy, dw, dh), Radius.circular(dh / 2)), _fill(c.scrim));
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(dx + dw * 0.22, dy + dh * 0.36, dw * 0.56, dh * 0.28), Radius.circular(dh * 0.14)),
    _fill(c.onScrim),
  );
  for (var i = 0; i < lines; i++) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left + w * 0.12, top + h * 0.3 + i * w * 0.16, w * (i == lines - 1 ? 0.5 : 0.74), w * 0.09),
        Radius.circular(w * 0.045),
      ),
      _fill(cc.fg, 0.88),
    );
  }
  final cw = w * 0.66, ch = w * 0.17;
  final cx = left + pad, cy = h / 2 - pad - ch;
  canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx, cy, cw, ch), Radius.circular(ch / 2)), _fill(c.raised));
  canvas.drawCircle(Offset(cx + ch / 2, cy + ch / 2), ch * 0.24, _fill(c.accent));
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(cx + ch * 0.95, cy + ch * 0.38, cw - ch * 1.35, ch * 0.24), Radius.circular(ch * 0.12)),
    _fill(c.text3),
  );
  canvas.restore();
}

enum ScenePinTone { accent, category, ghost }

/// 핀(로고 실루엣) — 끝점 tip, 폭 size. accent·category(+ 종류 아이콘)·ghost(빈 핀 점선 윤곽)
void paintScenePin(
  Canvas canvas,
  Offset tip,
  double size,
  TripinColors c, {
  ScenePinTone tone = ScenePinTone.accent,
  PlaceCategory? category,
  bool icon = true,
  bool brand = false,
}) {
  final s = size / 16.8;
  final h = 21 * s;
  canvas
    ..save()
    ..translate(tip.dx - size / 2, tip.dy - h)
    ..scale(s)
    ..translate(-3.6, -1);
  final sil = logoSilhouettePath;
  final cat = c.cat(category ?? PlaceCategory.other);
  if (tone == ScenePinTone.ghost) {
    canvas.drawPath(_dash(sil, 3 / s, 3 / s), _stroke(c.g.inkSoft, 1.4 / s, round: true));
  } else {
    final fill = tone == ScenePinTone.category ? cat.bg : c.accent;
    canvas.drawPath(sil, _stroke(c.raised, 2.8 / s, round: true));
    canvas.drawPath(sil, _fill(fill));
    if (brand) {
      canvas.drawPath(logoPlayPath, _fill(c.onAccent));
    } else if (icon) {
      paintIcon(canvas, categoryIcon(category ?? PlaceCategory.restaurant), const Rect.fromLTWH(7.8, 5.8, 8.4, 8.4),
          color: tone == ScenePinTone.category ? cat.fg : c.onAccent);
    }
  }
  canvas.restore();
}

/// 티켓 윤곽(빈 자리·잠김·찢김): 둥근 사각 + 위아래 홈 + 절취선
void paintTicketOutline(Canvas canvas, Rect r, TripinColors c, {double stub = 0.26, bool dashed = false}) {
  final x = r.left, y = r.top, w = r.width, h = r.height;
  final px = x + w * (1 - stub);
  const rr = 6.0;
  final d = 'M${jsNum(x + 10)} ${jsNum(y)}H${jsNum(px - rr)}A$rr $rr 0 0 0 ${jsNum(px + rr)} ${jsNum(y)}H${jsNum(x + w - 10)}'
      'Q${jsNum(x + w)} ${jsNum(y)} ${jsNum(x + w)} ${jsNum(y + 10)}V${jsNum(y + h - 10)}Q${jsNum(x + w)} ${jsNum(y + h)} ${jsNum(x + w - 10)} ${jsNum(y + h)}'
      'H${jsNum(px + rr)}A$rr $rr 0 0 0 ${jsNum(px - rr)} ${jsNum(y + h)}H${jsNum(x + 10)}Q${jsNum(x)} ${jsNum(y + h)} ${jsNum(x)} ${jsNum(y + h - 10)}'
      'V${jsNum(y + 10)}Q${jsNum(x)} ${jsNum(y)} ${jsNum(x + 10)} ${jsNum(y)}Z';
  final p = parseSvgPathData(d);
  canvas.drawPath(p, _fill(c.raised));
  canvas.drawPath(dashed ? _dash(p, 6, 4) : p, _stroke(c.lineStrong, 1.4));
  canvas.drawPath(_dash(Path()..moveTo(px, y + rr + 3)..lineTo(px, y + h - rr - 3), 3, 3), _stroke(c.lineStrong, 1.4));
}

/// 장면 칠 묶음(scene-* 클래스)
abstract final class SceneInk {
  static Paint plus(TripinColors c) => _fill(c.raised);
  static Paint plusRing(TripinColors c) => _stroke(c.ink, 1.5);
  static Paint plusMark(TripinColors c) => _stroke(c.ink, 2, round: true);
  static Paint breakMark(TripinColors c) => _stroke(c.ink, 2, round: true, o: 0.5);
  static Paint stopFill(TripinColors c) => _fill(c.raised);
  static Paint card(TripinColors c) => _fill(c.raised);
  static Paint cardLine(TripinColors c) => _stroke(c.line, 1);
  static Paint bar(TripinColors c) => _fill(c.g.inkSoft, 0.35);
  static Paint stamp(TripinColors c, {double width = 2.5}) => _stroke(c.accent, width);
  static Paint stampMark(TripinColors c) => _stroke(c.accent, 3, round: true);

  /// 정류장 빈 원(점선 테)
  static void stop(Canvas canvas, Offset o, double r, TripinColors c) {
    canvas.drawCircle(o, r, stopFill(c));
    canvas.drawPath(_dash(Path()..addOval(Rect.fromCircle(center: o, radius: r)), 2, 2.4), _stroke(c.g.inkSoft, 1.4));
  }

  /// 점선 원
  static void dashedCircle(Canvas canvas, Offset o, double r, Paint p, double on, double off) =>
      canvas.drawPath(_dash(Path()..addOval(Rect.fromCircle(center: o, radius: r)), on, off), p);
}

/// viewBox 좌표로 그리는 장면 상자(가운데 맞춤 contain). paint는 viewBox 좌표.
class SceneCanvas extends StatelessWidget {
  const SceneCanvas({super.key, required this.viewBox, required this.painter});
  final Size viewBox;
  final void Function(Canvas canvas, TripinColors c) painter;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(painter: _ScenePainter(viewBox, painter, TripinColors.of(context)), size: Size.infinite),
      );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.vb, this.fn, this.c);
  final Size vb;
  final void Function(Canvas canvas, TripinColors c) fn;
  final TripinColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / vb.width, size.height / vb.height);
    canvas
      ..save()
      ..translate((size.width - vb.width * s) / 2, (size.height - vb.height * s) / 2)
      ..scale(s);
    fn(canvas, c);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => true;
}

/// 루트 조각 터짐(완료 장면 — 이모지·색종이 아님): 가운데에서 점선 조각 10개(셋째마다 작은 핀)가 사방으로 퍼졌다 사라짐(0.8초, 한 번).
/// play가 아니거나 움직임 줄이기면 아무것도 그리지 않는다(끝 모습 = 없음). 상자 = 360×360, 주인공 뒤에 겹쳐 둔다.
class RouteBurst extends StatefulWidget {
  const RouteBurst({super.key, this.play = false, this.delay = Duration.zero, this.size = 360});
  final bool play;
  final Duration delay;
  final double size;

  @override
  State<RouteBurst> createState() => _RouteBurstState();
}

class _RouteBurstState extends State<RouteBurst> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || !widget.play || reduceMotion(context)) return;
    _c = AnimationController(vsync: this, duration: widget.delay + const Duration(milliseconds: 860))..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = _c;
    if (a == null) return SizedBox.square(dimension: widget.size);
    final c = TripinColors.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedBuilder(
            animation: a,
            builder: (context, _) {
              if (a.isCompleted) return const SizedBox.shrink();
              final ms = a.value * a.duration!.inMilliseconds - widget.delay.inMilliseconds;
              return CustomPaint(painter: _BurstPainter(ms, c));
            },
          ),
        ),
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.ms, this.c);
  final double ms;
  final TripinColors c;

  @override
  void paint(Canvas canvas, Size size) {
    if (ms <= 0) return;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.width / 200);
    for (var i = 0; i < 10; i++) {
      final t = (i / 10) * math.pi * 2 + 0.2;
      final pin = i % 3 == 1;
      final d0 = 34.0, d1 = 78.0 + (i % 2) * 14;
      final local = ms - (i % 3) * 30;
      final p = Ease.out.transform((local / 800).clamp(0.0, 1.0));
      final q = (ms / 800).clamp(0.0, 1.0);
      final o = q < 0.15 ? q / 0.15 : (q < 0.6 ? 1.0 : 1 - (q - 0.6) / 0.4);
      final d = d0 + (d1 - d0) * p;
      final sc = 0.6 + 0.4 * p;
      canvas
        ..save()
        ..translate(math.cos(t) * d, math.sin(t) * d)
        ..scale(sc);
      if (pin) {
        canvas
          ..save()
          ..translate(-6, -15)
          ..scale(0.72)
          ..translate(-3.6, -1);
        canvas.drawPath(logoSilhouettePath, _fill(c.accent, o));
        canvas.restore();
      } else {
        canvas.rotate(t);
        canvas.drawPath(
          _dash(Path()..moveTo(-9, 0)..lineTo(9, 0), 1, 6),
          _stroke(c.accent, 3, o: o, round: true),
        );
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.ms != ms;
}
