// 핀 한 층(명세 §6.3 PinLayer): 한 CustomPainter가 보이는 핀만 그린다(화면 밖 + 48 여유). 핀 위젯을 점마다 만들지 않는다.
// 떨어지기·물결은 핀별 시작 시각을 painter에 넘겨 그린다. 낮은 확대(≤ 11)에서 점이 40개 넘으면 화면 64pt 칸으로 묶음(종류 색 원 + 숫자).
// 루트 층(RouteLayer)도 여기: 경로(LatLngLite 목록)를 카메라로 옮겨 RoutePainter(dash 4·8)로 그린다.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/models/save.dart' show PlaceCategory;
import '../graphics/pins.dart' show pinDropFrame;
import '../graphics/route_line.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'map_point.dart';
import 'pin_bitmaps.dart';

/// 핀 층이 그릴 상태(PaperMap이 바꾼다)
class PinLayerState extends ChangeNotifier {
  Set<int> held = {};
  int? selected;
  int? highlighted;

  /// 떨어지는 중인 핀: id → 시작 뒤 지난 ms
  Map<int, double> drops = {};

  void changed() => notifyListeners();
}

class PinLayer extends StatelessWidget {
  const PinLayer({super.key, required this.points, required this.bitmaps, required this.state, this.extraHeld});

  final List<MapPoint> points;
  final PinBitmaps bitmaps;
  final PinLayerState state;

  /// 비행 중이라 숨길 핀(PinHolds)
  final ValueListenable<Set<int>>? extraHeld;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final c = TripinColors.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: Listenable.merge([state, bitmaps, ?extraHeld]),
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: _PinPainter(
              points: points,
              camera: camera,
              bitmaps: bitmaps,
              state: state,
              extraHeld: extraHeld?.value ?? const {},
              colors: c,
              dpr: dpr,
              numStyle: TripinText.tabular(TripinText.of(context).captionStrong.copyWith(fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  _PinPainter({
    required this.points,
    required this.camera,
    required this.bitmaps,
    required this.state,
    required this.extraHeld,
    required this.colors,
    required this.dpr,
    required this.numStyle,
  });

  final List<MapPoint> points;
  final MapCamera camera;
  final PinBitmaps bitmaps;
  final PinLayerState state;
  final Set<int> extraHeld;
  final TripinColors colors;
  final double dpr;
  final TextStyle numStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final view = (Offset.zero & size).inflate(48);
    final visible = <(MapPoint, Offset)>[];
    for (final p in points) {
      if (state.held.contains(p.id) || extraHeld.contains(p.id)) continue;
      final o = camera.latLngToScreenOffset(p.latLng);
      if (!view.contains(o)) continue;
      visible.add((p, o));
    }
    // 묶음: 낮은 확대에서 점이 많으면
    if (camera.zoom <= 11 && visible.length > 40) {
      final cells = <(int, int), List<(MapPoint, Offset)>>{};
      for (final v in visible) {
        (cells[((v.$2.dx / 64).floor(), (v.$2.dy / 64).floor())] ??= []).add(v);
      }
      for (final group in cells.values) {
        if (group.length == 1) {
          _pin(canvas, group.first.$1, group.first.$2);
          continue;
        }
        var sx = 0.0, sy = 0.0;
        for (final g in group) {
          sx += g.$2.dx;
          sy += g.$2.dy;
        }
        final center = Offset(sx / group.length, sy / group.length);
        final cat = colors.cat(group.first.$1.category ?? PlaceCategory.other);
        canvas.drawCircle(center, 18.5, Paint()..color = colors.bg);
        canvas.drawCircle(center, 17, Paint()..color = cat.bg);
        final tp = TextPainter(
          text: TextSpan(text: '${group.length}', style: numStyle.copyWith(color: cat.fg)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
        tp.dispose();
      }
      return;
    }
    // 고른 핀은 맨 위에
    visible.sort((a, b) => (a.$1.id == state.selected ? 1 : 0) - (b.$1.id == state.selected ? 1 : 0));
    for (final v in visible) {
      _pin(canvas, v.$1, v.$2);
    }
  }

  void _pin(Canvas canvas, MapPoint p, Offset tip) {
    final sel = p.id == state.selected || p.id == state.highlighted;
    final img = bitmaps.imageFor(p, dpr: dpr, dark: colors.isDark, selected: sel);
    final anchor = PinBitmaps.anchorInImage(p, selected: sel);
    final ms = state.drops[p.id];
    final f = ms == null ? null : pinDropFrame(ms);
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    if (f != null) {
      final r = f.ripple;
      if (r != null) {
        final col = colors.cat(p.category ?? PlaceCategory.other).bg;
        canvas.save();
        canvas.scale(1.6 * r);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.32),
          Paint()
            ..color = col.withValues(alpha: 0.35 * (1 - r))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 / (1.6 * r + 0.001),
        );
        canvas.restore();
      }
      canvas.translate(0, f.dy);
      canvas.scale(f.sx, f.sy);
    }
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (f != null && f.opacity < 1) paint.color = Color.fromRGBO(0, 0, 0, f.opacity);
    // 그림은 dpr배 + 바깥 3px 여백
    canvas.scale(1 / dpr);
    canvas.drawImage(img, Offset(-anchor.dx * dpr - 3, -anchor.dy * dpr - 3), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PinPainter old) => true;
}

/// 루트 층: LatLng 경로를 화면 좌표로 옮겨 점선(dash 4·8)으로 그린다. progress로 그려짐.
class RouteLayer extends StatelessWidget {
  const RouteLayer({super.key, required this.route, this.progress, this.width = 3});

  final List<LatLng> route;
  final ValueListenable<double>? progress;
  final double width;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final c = TripinColors.of(context);
    Widget paint(double p) => CustomPaint(
          size: Size.infinite,
          painter: _RoutePainterLayer([for (final l in route) camera.latLngToScreenOffset(l)], c.accent, p, width),
        );
    final pr = progress;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: pr == null ? paint(1) : ValueListenableBuilder<double>(valueListenable: pr, builder: (context, v, _) => paint(v)),
      ),
    );
  }
}

class _RoutePainterLayer extends CustomPainter {
  _RoutePainterLayer(this.pts, this.color, this.progress, this.width);
  final List<Offset> pts;
  final Color color;
  final double progress, width;

  @override
  void paint(Canvas canvas, Size size) {
    if (pts.length < 2) return;
    final path = ui.Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    RoutePainter(points: pts, color: color, dash: RouteDash.dash, width: width, progress: progress, path: path, ends: false)
        .paint(canvas, size);
  }

  @override
  bool shouldRepaint(_RoutePainterLayer old) => true;
}
