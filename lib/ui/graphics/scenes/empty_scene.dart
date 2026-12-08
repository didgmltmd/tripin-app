// 빈 화면·없는 페이지·오프라인·링크 장면(명세 §6.2-8 EmptyScene, 웹 ui/graphics/scenes/empty-scene.tsx 좌표·안무 그대로).
// 11종(places·trips·plan·check·not-found·offline·server·link-expired·link-invalid·link-used·locked). viewBox 240×140을 상자에 맞춤.
// 크기 m 200×150 · s 160×120. 첫 진입(play)이면 부품이 차례로 올라오고(Springs.enter) 루트가 그려지며(700ms) 핀이 떨어진다.
// 배경 루프는 장면당 하나(점선 흐름 또는 핀 까딱, 8초 — AmbientLoop). 움직임 줄이기면 끝 모습. 장식(뜻은 상태 문구가 말함).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../../data/models/save.dart' show PlaceCategory;
import '../../icons/tripin_icon.dart';
import '../../motion/motion.dart';
import '../../theme/tripin_colors.dart';
import '../route_line.dart';
import 'scene_parts.dart';

enum EmptySceneKind {
  places('places'),
  trips('trips'),
  plan('plan'),
  check('check'),
  notFound('not-found'),
  offline('offline'),
  server('server'),
  linkExpired('link-expired'),
  linkInvalid('link-invalid'),
  linkUsed('link-used'),
  locked('locked');

  const EmptySceneKind(this.wire);
  final String wire;

  static EmptySceneKind? fromWire(String? w) {
    for (final k in values) {
      if (k.wire == w) return k;
    }
    return null;
  }
}

/// 상태 아이콘 → 장면(웹 status.tsx SCENE_BY_ICON)
EmptySceneKind? sceneForIcon(String icon) => switch (icon) {
      'logo' || 'map' => EmptySceneKind.places,
      'tab-trips' => EmptySceneKind.trips,
      'route' => EmptySceneKind.plan,
      'list-checks' => EmptySceneKind.check,
      'offline' => EmptySceneKind.offline,
      'error' => EmptySceneKind.server,
      'area' => EmptySceneKind.notFound,
      'hourglass' => EmptySceneKind.linkExpired,
      'warning' => EmptySceneKind.linkInvalid,
      'lock' => EmptySceneKind.locked,
      _ => null,
    };

enum SceneSize { m, s }

const _vb = Size(240, 140);

class EmptyScene extends StatefulWidget {
  const EmptyScene({super.key, required this.kind, this.play = true, this.size = SceneSize.m});

  final EmptySceneKind kind;
  final bool play;
  final SceneSize size;

  static Size boxOf(SceneSize s) => s == SceneSize.m ? const Size(200, 150) : const Size(160, 120);

  @override
  State<EmptyScene> createState() => _EmptySceneState();
}

class _EmptySceneState extends State<EmptyScene> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || !widget.play || reduceMotion(context)) return;
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final box = EmptyScene.boxOf(widget.size);
    final enter = _c;
    Widget paint(double u) => enter == null
        ? CustomPaint(painter: _EmptyPainter(widget.kind, c, double.infinity, u))
        : AnimatedBuilder(
            animation: enter,
            builder: (context, _) =>
                CustomPaint(painter: _EmptyPainter(widget.kind, c, enter.isCompleted ? double.infinity : enter.value * 1400, u)),
          );
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.fromSize(
          size: box,
          child: AmbientLoop(period: Dur.loop, builder: (context, u, _) => paint(u)),
        ),
      ),
    );
  }
}

final _enterCurve = SpringCurve(Springs.enter);
final _popCurve = SpringCurve(Springs.pop);

class _EmptyPainter extends CustomPainter {
  _EmptyPainter(this.kind, this.c, this.ms, this.loop);
  final EmptySceneKind kind;
  final TripinColors c;

  /// 첫 진입 뒤 지난 시간(ms). infinity = 끝 모습
  final double ms;

  /// 배경 루프 진행(0~1, 8초)
  final double loop;

  // ---------- 안무 도우미 ----------

  /// 올라옴(웹 Rise): (dy, opacity)
  (double, double) _rise(double delayS, {double y = 14}) {
    if (ms.isInfinite) return (0, 1);
    final t = ms - delayS * 1000;
    if (t <= 0) return (y, 0);
    final p = _enterCurve.transform((t / _enterCurve.duration.inMilliseconds).clamp(0.0, 1.0));
    return (y * (1 - p), (t / 200).clamp(0.0, 1.0));
  }

  void _withRise(Canvas canvas, double delayS, void Function() draw, {double y = 14}) {
    final (dy, o) = _rise(delayS, y: y);
    if (o <= 0) return;
    if (o < 1) {
      canvas.saveLayer(null, Paint()..color = Color.fromARGB((o * 255).round(), 0, 0, 0));
    } else {
      canvas.save();
    }
    canvas.translate(0, dy);
    draw();
    canvas.restore();
  }

  double _draw(double delayS, {double durS = 0.7}) {
    if (ms.isInfinite) return 1;
    final t = ms - delayS * 1000;
    if (t <= 0) return 0;
    return Ease.inOut.transform((t / (durS * 1000)).clamp(0.0, 1.0));
  }

  /// 흐름 위상(웹 route-flow: 8초에 −120)
  double get _phase => -loop * 120;

  void _route(Canvas canvas, List<Offset> pts, {double curve = 0.5, double delay = 0, bool flow = false, bool endsStart = false, Path? path, double dur = 0.7}) {
    final p = _draw(delay, durS: dur);
    if (p <= 0) return;
    RoutePainter(
      points: pts,
      color: c.accent,
      curve: curve,
      progress: p,
      path: path,
      phase: flow ? _phase : 0,
    ).paint(canvas, Size.zero);
    if (endsStart) {
      final a = pts.first;
      canvas.drawCircle(a, 4.8, Paint()..color = c.raised);
      canvas.drawCircle(
        a,
        4.8,
        Paint()
          ..color = c.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }
  }

  void _pinDrop(Canvas canvas, Offset tip, double size, double delayS,
      {ScenePinTone tone = ScenePinTone.accent, PlaceCategory? category, bool brand = false, bool bob = false}) {
    double dy = 0, sx = 1, sy = 1, o = 1;
    double? ripple;
    if (!ms.isInfinite) {
      final t = ms - delayS * 1000;
      if (t <= 0) return;
      if (t < 200) {
        dy = -28 * (1 - Curves.easeIn.transform(t / 200));
        o = (t / 60).clamp(0.0, 1.0);
      } else if (t < 280) {
        final q = (t - 200) / 80;
        sx = 1 + 0.15 * q;
        sy = 1 - 0.2 * q;
        ripple = (t - 200) / 450;
      } else {
        final q = _popCurve.transform(((t - 280) / _popCurve.duration.inMilliseconds).clamp(0.0, 1.0));
        sx = 1.15 - 0.15 * q;
        sy = 0.8 + 0.2 * q;
        final r = (t - 200) / 450;
        ripple = r < 1 ? r : null;
      }
    }
    var rot = 0.0;
    if (bob && ms.isInfinite) {
      final u = loop;
      if (u < 0.05) {
        dy = -4 * u / 0.05;
        rot = -5 * u / 0.05;
      } else if (u < 0.09) {
        final q = (u - 0.05) / 0.04;
        dy = -4 * (1 - q);
        rot = -5 + 7 * q;
      } else if (u < 0.14) {
        rot = 2 * (1 - (u - 0.09) / 0.05);
      }
    }
    final rp = ripple;
    if (rp != null) {
      final col = tone == ScenePinTone.category ? c.cat(category ?? PlaceCategory.other).bg : c.accent;
      canvas.save();
      canvas.translate(tip.dx, tip.dy);
      canvas.scale(1.6 * Ease.out.transform(rp));
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: size * 0.9, height: size * 0.3),
        Paint()
          ..color = col.withValues(alpha: 0.35 * (1 - rp))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.restore();
    }
    canvas.save();
    if (o < 1) canvas.saveLayer(null, Paint()..color = Color.fromARGB((o * 255).round(), 0, 0, 0));
    canvas
      ..translate(tip.dx, tip.dy + dy)
      ..rotate(rot * math.pi / 180)
      ..scale(sx, sy);
    paintScenePin(canvas, Offset.zero, size, c, tone: tone, category: category, brand: brand);
    if (o < 1) canvas.restore();
    canvas.restore();
  }

  void _rotAround(Canvas canvas, double deg, Offset o) {
    canvas
      ..translate(o.dx, o.dy)
      ..rotate(deg * math.pi / 180)
      ..translate(-o.dx, -o.dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / _vb.width, size.height / _vb.height);
    canvas
      ..save()
      ..translate((size.width - _vb.width * s) / 2, (size.height - _vb.height * s) / 2)
      ..scale(s);
    final patch = kind != EmptySceneKind.check;
    if (patch) paintMapPatch(canvas, const Rect.fromLTWH(16, 12, 208, 116), c, seed: kind.wire.length + 3);
    switch (kind) {
      case EmptySceneKind.places:
        _withRise(canvas, 0.05, () => paintMiniReel(canvas, const Offset(60, 74), 34, PlaceCategory.restaurant, c, rot: -10));
        _withRise(canvas, 0.12, () => paintMiniReel(canvas, const Offset(92, 68), 36, PlaceCategory.cafe, c));
        _withRise(canvas, 0.19, () => paintMiniReel(canvas, const Offset(124, 76), 34, PlaceCategory.sight, c, rot: 9));
        _route(canvas, const [Offset(138, 44), Offset(196, 70)], curve: 0.7, delay: 0.35, flow: true, endsStart: true);
        paintScenePin(canvas, const Offset(196, 100), 24, c, tone: ScenePinTone.ghost);
      case EmptySceneKind.trips:
        _withRise(canvas, 0.05, y: 20, () {
          canvas.save();
          _rotAround(canvas, -4, const Offset(120, 72));
          paintTicketOutline(canvas, const Rect.fromLTWH(50, 42, 140, 62), c, dashed: true);
          canvas.drawCircle(const Offset(98, 73), 13, SceneInk.plus(c));
          canvas.drawCircle(const Offset(98, 73), 13, SceneInk.plusRing(c));
          canvas.drawPath(
            Path()
              ..moveTo(98, 67)
              ..lineTo(98, 79)
              ..moveTo(92, 73)
              ..lineTo(104, 73),
            SceneInk.plusMark(c),
          );
          canvas.restore();
        });
        _route(canvas, const [Offset(22, 30), Offset(62, 40)], curve: 0.5, delay: 0.25);
        _pinDrop(canvas, const Offset(166, 64), 22, 0.4, tone: ScenePinTone.accent, category: PlaceCategory.sight, bob: true);
      case EmptySceneKind.plan:
        _route(canvas, const [Offset(46, 98), Offset(92, 58), Offset(146, 86), Offset(196, 46)], curve: 0.6, delay: 0.1, flow: true);
        SceneInk.stop(canvas, const Offset(92, 58), 7, c);
        SceneInk.stop(canvas, const Offset(146, 86), 7, c);
        _pinDrop(canvas, const Offset(46, 98), 20, 0.05, brand: true);
        _pinDrop(canvas, const Offset(196, 46), 20, 0.6, brand: true);
      case EmptySceneKind.check:
        _withRise(canvas, 0.05, () {
          final card = RRect.fromRectAndRadius(const Rect.fromLTWH(66, 14, 108, 114), const Radius.circular(14));
          canvas.drawRRect(card, SceneInk.card(c));
          canvas.drawRRect(card, SceneInk.cardLine(c));
          for (var i = 0; i < 3; i++) {
            SceneInk.stop(canvas, Offset(88, 42.0 + i * 30), 8, c);
            canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTWH(104, 38.0 + i * 30, i == 1 ? 40 : 52, 8), const Radius.circular(4)),
              SceneInk.bar(c),
            );
          }
        });
        _withRise(canvas, 0.3, y: -10, () {
          canvas.save();
          _rotAround(canvas, -8, const Offset(176, 98));
          SceneInk.dashedCircle(canvas, const Offset(176, 98), 26, SceneInk.stamp(c), 4, 3);
          canvas.drawCircle(const Offset(176, 98), 19, SceneInk.stamp(c, width: 1));
          canvas.drawPath(
            Path()
              ..moveTo(167, 98)
              ..relativeLineTo(6, 6)
              ..relativeLineTo(11, -12),
            SceneInk.stampMark(c),
          );
          canvas.restore();
        });
      case EmptySceneKind.notFound:
        _route(
          canvas,
          const [Offset(36, 104), Offset(196, 86)],
          path: parseRoute('M36 104C60 104 70 70 100 70S136 92 150 74C162 58 140 42 128 54C116 66 150 84 196 86'),
          delay: 0.1,
          dur: 0.9,
          flow: true,
          endsStart: true,
        );
        paintScenePin(canvas, const Offset(196, 86), 24, c, tone: ScenePinTone.ghost);
      case EmptySceneKind.offline:
      case EmptySceneKind.server:
        _route(canvas, const [Offset(56, 94), Offset(104, 74)], curve: 0.4, delay: 0.2, flow: true);
        _route(canvas, const [Offset(136, 70), Offset(184, 58)], curve: 0.4, delay: 0.35, flow: true);
        canvas.drawPath(
          Path()
            ..moveTo(114, 62)
            ..relativeLineTo(8, 22)
            ..moveTo(124, 60)
            ..relativeLineTo(8, 22),
          SceneInk.breakMark(c),
        );
        _pinDrop(canvas, const Offset(56, 94), 22, 0.05, brand: true);
        final server = kind == EmptySceneKind.server;
        _pinDrop(canvas, const Offset(184, 58), 22, 0.15,
            brand: server, tone: server ? ScenePinTone.accent : ScenePinTone.category, category: PlaceCategory.sight);
      case EmptySceneKind.linkExpired:
        _withRise(canvas, 0.05, () => paintMiniReel(canvas, const Offset(58, 76), 40, PlaceCategory.restaurant, c, rot: -6));
        final f = ms.isInfinite ? 1.0 : ((ms - 250) / 960).clamp(0.0, 1.0);
        if (f > 0) {
          _PlaneProxy.paint(canvas, c, const [Offset(80, 52), Offset(150, 30), Offset(196, 66)], f, 0.78);
        }
        SceneInk.stop(canvas, const Offset(198, 84), 10, c);
      case EmptySceneKind.linkInvalid:
        _withRise(canvas, 0.05, () {
          canvas.save();
          _rotAround(canvas, -6, const Offset(90, 74));
          canvas.clipPath(parseRoute('M40 30H118L112 44L120 58L112 72L120 86L112 100L118 118H40Z'));
          paintTicketOutline(canvas, const Rect.fromLTWH(44, 44, 150, 60), c);
          canvas.restore();
        });
        _withRise(canvas, 0.18, () {
          canvas.save();
          canvas.translate(14, 6);
          _rotAround(canvas, 8, const Offset(160, 74));
          canvas.clipPath(parseRoute('M118 30H200V118H118L112 100L120 86L112 72L120 58L112 44Z'));
          paintTicketOutline(canvas, const Rect.fromLTWH(44, 44, 150, 60), c);
          canvas.restore();
        });
      case EmptySceneKind.linkUsed:
        _withRise(canvas, 0.05, () => paintMiniReel(canvas, const Offset(84, 72), 34, PlaceCategory.cafe, c, rot: -8));
        _withRise(canvas, 0.12, () => paintMiniReel(canvas, const Offset(112, 68), 36, PlaceCategory.restaurant, c, rot: 4));
        _withRise(canvas, 0.3, y: -10, () {
          canvas.save();
          _rotAround(canvas, -8, const Offset(162, 92));
          canvas.drawCircle(const Offset(162, 92), 22, SceneInk.stamp(c));
          canvas.drawCircle(const Offset(162, 92), 16, SceneInk.stamp(c, width: 1));
          canvas.drawPath(
            Path()
              ..moveTo(154, 92)
              ..relativeLineTo(5, 5)
              ..relativeLineTo(10, -11),
            SceneInk.stampMark(c),
          );
          canvas.restore();
        });
      case EmptySceneKind.locked:
        _withRise(canvas, 0.05, y: 20, () {
          paintTicketOutline(canvas, const Rect.fromLTWH(46, 44, 148, 60), c);
          canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(62, 58, 56, 8), const Radius.circular(4)), SceneInk.bar(c));
          canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(62, 74, 38, 6), const Radius.circular(3)), SceneInk.bar(c));
          paintIcon(canvas, TI.lock, const Rect.fromLTWH(160, 63, 22, 22), color: c.g.ink);
        });
        _pinDrop(canvas, const Offset(74, 40), 18, 0.35, brand: true, bob: true);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EmptyPainter old) => old.ms != ms || old.loop != loop || old.c != c || old.kind != kind;
}

/// SVG path 글자 → Path(장면 안 고정 경로)
Path parseRoute(String d) => _routeCache.putIfAbsent(d, () => parseSvgPathData(d));
final Map<String, Path> _routeCache = {};

/// 종이비행기를 장면 캔버스에 직접 그리는 도우미(위젯 PaperPlane과 같은 모양·같은 경로)
abstract final class _PlaneProxy {
  static void paint(Canvas canvas, TripinColors c, List<Offset> pts, double progress, double stopAt) {
    final path = routePath(pts, curve: 0.6);
    final f = Ease.inOut.transform(progress) * stopAt;
    RoutePainter(points: pts, color: c.accent, curve: 0.6, progress: f, width: 2.5, path: path).paint(canvas, Size.zero);
    final at = pointOnPath(path, f);
    if (at == null) return;
    final (pos, angle) = at;
    const k = 18 / 20;
    canvas
      ..save()
      ..translate(pos.dx, pos.dy)
      ..rotate(angle)
      ..scale(k);
    final body = parseSvgPathData('M-10 -7.5 11 0 -10 7.5 -5.5 0Z');
    canvas.drawPath(body, Paint()..color = c.raised);
    canvas.drawPath(
      body,
      Paint()
        ..color = c.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / k
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      parseSvgPathData('M-5.5 0H11M-5.5 0-7.5 6'),
      Paint()
        ..color = c.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 / k
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }
}
