// 핀 한 층(명세 §6.3 PinLayer): 한 CustomPainter가 보이는 핀만 그린다(화면 밖 + 48 여유). 핀 위젯을 점마다 만들지 않는다.
// 무엇을 어디에 그릴지(보이는 핀·묶음)는 placePins(pin_placement.dart) — 누름 판정 층(PinHitLayer)과 같은 계산이다.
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
import 'pin_placement.dart';

/// 핀 층이 그릴 상태(PaperMap이 바꾼다). 그림 층과 누름 판정 층이 같은 값을 읽는다.
class PinLayerState extends ChangeNotifier {
  Set<int> held = {};
  int? selected;
  int? highlighted;

  /// 떨어지는 중인 핀: id → 시작 뒤 지난 ms
  Map<int, double> drops = {};

  void changed() => notifyListeners();

  /// 그리지도 누르지도 않는 핀(hold + 비행 중)
  bool isHidden(int id, Set<int> extraHeld) => held.contains(id) || extraHeld.contains(id);

  /// 지금 카메라·크기에서의 배치(그림·판정 공용)
  PinPlacement place(List<MapPoint> points, MapCamera camera, Size size, Set<int> extraHeld) => placePins(
        points: points,
        camera: camera,
        size: size,
        hidden: (id) => isHidden(id, extraHeld),
        selected: selected,
        highlighted: highlighted,
      );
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
    for (final m in state.place(points, camera, size, extraHeld).marks) {
      switch (m) {
        case PlacedPin():
          _pin(canvas, m);
        case PinCluster():
          _cluster(canvas, m);
      }
    }
  }

  void _cluster(Canvas canvas, PinCluster m) {
    final cat = colors.cat(m.members.first.category ?? PlaceCategory.other);
    canvas.drawCircle(m.center, kClusterRadius, Paint()..color = colors.bg);
    canvas.drawCircle(m.center, kClusterRadius - 1.5, Paint()..color = cat.bg);
    final tp = TextPainter(
      text: TextSpan(text: '${m.members.length}', style: numStyle.copyWith(color: cat.fg)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, m.center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  void _pin(Canvas canvas, PlacedPin m) {
    final p = m.point;
    final tip = m.tip;
    final sel = m.raised;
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
