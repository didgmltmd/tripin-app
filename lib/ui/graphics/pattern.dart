// 보조 질감·바코드(명세 §6.2-4, 웹 ui/graphics/pattern.tsx를 그대로 옮김). 장식.
// 같은 seed(저장 id 등)면 언제나 같은 모양(결정적 — 폴링으로 다시 그려도 바뀌지 않음).
// path 글자는 웹과 글자 하나까지 같다(단위 시험 pattern_vectors·barcode_vectors가 잰다): f1 반올림 + JS 숫자 글자(jsNum).
// 그리기: viewBox 90×160을 상자에 cover(xMidYMid slice). 선(pattern-line·road)은 화면 굵기 고정(non-scaling-stroke),
// 점(pattern-dot)은 viewBox 단위 굵기.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../util/js_num.dart';
import '../../util/seeded.dart';
import '../theme/tripin_colors.dart' show kBlack, kWhite;

enum PatternKind { contour, dots, grid, rings }

/// 무늬 한 조각(웹 SVG 요소와 같은 값)
class PatternElement {
  const PatternElement.path(this.d, this.cls, {this.weight, this.strokeWidth})
      : tag = 'path',
        cx = null,
        cy = null,
        r = null;
  const PatternElement.circle(this.cx, this.cy, this.r, this.cls)
      : tag = 'circle',
        d = null,
        weight = null,
        strokeWidth = null;

  final String tag;
  final String? d;
  final String? cx, cy, r;

  /// 'pattern-line' · 'pattern-road' · 'pattern-dot'
  final String cls;

  /// data-weight('thin')
  final String? weight;

  /// pattern-dot의 stroke-width(글자)
  final String? strokeWidth;
}

String _n(double v) => jsNum(f1(v));
String _raw(double v) => jsNum(v);

/// 닫힌 부드러운 곡선(점들의 가운데를 잇는 2차 베지어) — 웹 closedPath
String closedPath(List<(double, double)> pts) {
  final n = pts.length;
  if (n < 3) return '';
  (double, double) mid((double, double) a, (double, double) b) => ((a.$1 + b.$1) / 2, (a.$2 + b.$2) / 2);
  final m0 = mid(pts[n - 1], pts[0]);
  final sb = StringBuffer('M${_n(m0.$1)} ${_n(m0.$2)}');
  for (var i = 0; i < n; i++) {
    final p = pts[i];
    final m = mid(p, pts[(i + 1) % n]);
    sb.write('Q${_n(p.$1)} ${_n(p.$2)} ${_n(m.$1)} ${_n(m.$2)}');
  }
  sb.write('Z');
  return sb.toString();
}

List<String> _contour(double w, double h, double Function() rnd) {
  final cx = w * (0.25 + rnd() * 0.5);
  final cy = h * (0.3 + rnd() * 0.4);
  final ph1 = rnd() * math.pi * 2;
  final ph2 = rnd() * math.pi * 2;
  final a1 = 0.1 + rnd() * 0.08;
  final a2 = 0.05 + rnd() * 0.06;
  final gap = math.max(w, h) * 0.085;
  final out = <String>[];
  for (var k = 1; k <= 9; k++) {
    final r = gap * k;
    final pts = <(double, double)>[];
    const steps = 20;
    for (var i = 0; i < steps; i++) {
      final t = (i / steps) * math.pi * 2;
      final rr = r * (1 + a1 * math.sin(2 * t + ph1 + k * 0.25) + a2 * math.sin(3 * t + ph2));
      pts.add((cx + math.cos(t) * rr, cy + math.sin(t) * rr * 1.15));
    }
    out.add(closedPath(pts));
  }
  return out;
}

/// 무늬 조각들(웹 Pattern의 SVG 자식과 같은 값)
List<PatternElement> patternElements(PatternKind kind, int seed, {double w = 90, double h = 160}) {
  final rnd = seeded(seed + (kind == PatternKind.contour ? 0 : (kind == PatternKind.grid ? 17 : 31)));
  switch (kind) {
    case PatternKind.contour:
      return [for (final d in _contour(w, h, rnd)) PatternElement.path(d, 'pattern-line')];
    case PatternKind.grid:
      final step = math.max(w, h) / 8;
      final off = rnd() * step;
      final lines = StringBuffer();
      for (var x = off; x < w; x += step) {
        lines.write('M${_n(x)} 0V${_raw(h)}');
      }
      for (var y = off; y < h; y += step) {
        lines.write('M0 ${_n(y)}H${_raw(w)}');
      }
      final y0 = h * (0.2 + rnd() * 0.2);
      final y1 = h * (0.6 + rnd() * 0.25);
      final road = 'M0 ${_n(y0)}C${_n(w * 0.45)} ${_n(y0 + h * 0.05)} ${_n(w * 0.3)} ${_n(y1)} ${_raw(w)} ${_n(y1 - h * 0.08)}';
      return [
        PatternElement.path(lines.toString(), 'pattern-line', weight: 'thin'),
        PatternElement.path(road, 'pattern-road'),
      ];
    case PatternKind.rings:
      final cx = w * (0.3 + rnd() * 0.4);
      final cy = h * (0.55 + rnd() * 0.25);
      final gap = math.max(w, h) * 0.09;
      return [for (var i = 0; i < 9; i++) PatternElement.circle(_n(cx), _n(cy), _n(gap * (i + 1)), 'pattern-line')];
    case PatternKind.dots:
      final step = math.max(w, h) / 14;
      final off = (rnd() * step) / 2;
      final dots = StringBuffer();
      for (var y = off + step / 2; y < h; y += step) {
        for (var x = off + step / 2; x < w; x += step) {
          dots.write('M${_n(x)} ${_n(y)}h0');
        }
      }
      return [PatternElement.path(dots.toString(), 'pattern-dot', strokeWidth: _n(step * 0.18))];
  }
}

/// id로 포스터 질감 고르기(장소마다 언제나 같은 모양) — 웹 patternFor
PatternKind patternFor(int seed) {
  const kinds = [PatternKind.contour, PatternKind.dots, PatternKind.rings, PatternKind.grid];
  return kinds[seed.abs() % kinds.length];
}

// ---------- 그리기 ----------

class _Parsed {
  _Parsed(this.lines, this.thin, this.roads, this.dots, this.dotWidth);
  final Path lines, thin, roads, dots;
  final double dotWidth;
}

final Map<(PatternKind, int), _Parsed> _cache = {};

_Parsed _parsed(PatternKind kind, int seed) => _cache.putIfAbsent((kind, seed), () {
      final lines = Path(), thin = Path(), roads = Path(), dots = Path();
      var dw = 0.0;
      for (final e in patternElements(kind, seed)) {
        if (e.tag == 'circle') {
          lines.addOval(Rect.fromCircle(center: Offset(double.parse(e.cx!), double.parse(e.cy!)), radius: double.parse(e.r!)));
          continue;
        }
        final p = parseSvgPathData(e.d!);
        switch (e.cls) {
          case 'pattern-road':
            roads.addPath(p, Offset.zero);
          case 'pattern-dot':
            dots.addPath(p, Offset.zero);
            dw = double.parse(e.strokeWidth!);
          default:
            (e.weight == 'thin' ? thin : lines).addPath(p, Offset.zero);
        }
      }
      return _Parsed(lines, thin, roads, dots, dw);
    });

class Pattern extends StatelessWidget {
  const Pattern({super.key, required this.kind, required this.seed, this.color = kWhite, this.opacity = 1});

  final PatternKind kind;
  final int seed;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(painter: PatternPainter(kind, seed, color.withValues(alpha: color.a * opacity)), size: Size.infinite),
      );
}

class PatternPainter extends CustomPainter {
  const PatternPainter(this.kind, this.seed, this.color);
  final PatternKind kind;
  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const vw = 90.0, vh = 160.0;
    final s = math.max(size.width / vw, size.height / vh);
    final dx = (size.width - vw * s) / 2, dy = (size.height - vh * s) / 2;
    final p = _parsed(kind, seed);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(dx, dy)
      ..scale(s);
    Paint stroke(double px) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = px / s
      ..isAntiAlias = true;
    canvas.drawPath(p.lines, stroke(1));
    canvas.drawPath(p.thin, stroke(0.6));
    if (p.roads.computeMetrics().isNotEmpty) {
      canvas.drawPath(
        dashPath(p.roads, dashArray: CircularIntervalList<double>([2 / s, 6 / s])),
        stroke(2)..strokeCap = StrokeCap.round,
      );
    }
    if (p.dotWidth > 0) {
      canvas.drawPath(
        p.dots,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = p.dotWidth,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PatternPainter old) => old.kind != kind || old.seed != seed || old.color != color;
}

// ---------- 바코드 ----------

/// 바코드 막대 하나(웹 {d, strokeWidth})
class BarcodeBar {
  const BarcodeBar(this.d, this.w, this.x);
  final String d;
  final int w;

  /// 가운데 x
  final double x;
}

/// 웹 Barcode({seed, w = 64, h = 22})의 막대들
List<BarcodeBar> barcodeBars(int seed, {int w = 64, int h = 22}) {
  final rnd = seeded(seed);
  final out = <BarcodeBar>[];
  var x = 0;
  for (;;) {
    final bw = 1 + (rnd() * 3).floor();
    if (x + bw > w) break;
    final cx = x + bw / 2;
    out.add(BarcodeBar('M${jsNum(cx)} 0V$h', bw, cx));
    x += bw + 1 + (rnd() * 2).floor();
  }
  return out;
}

/// 바코드 줄무늬(보딩 티켓 그루터기). seedText(여행 이름 등)가 같으면 같은 무늬. 장식. 상자 폭에 맞춰 64 단위를 늘림.
class Barcode extends StatelessWidget {
  const Barcode({super.key, required this.seedText, this.height = 22, this.width = 64, this.color});

  final String seedText;
  final double height;
  final double width;

  /// 기본 DefaultTextStyle 색
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final col = color ?? DefaultTextStyle.of(context).style.color ?? kBlack;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: _BarcodePainter(barcodeBars(hashSeed(seedText)), col)),
      ),
    );
  }
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter(this.bars, this.color);
  final List<BarcodeBar> bars;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 64;
    final p = Paint()..color = color;
    for (final b in bars) {
      canvas.drawRect(Rect.fromLTWH((b.x - b.w / 2) * k, 0, b.w * k, size.height), p);
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) => old.color != color || old.bars != bars;
}
