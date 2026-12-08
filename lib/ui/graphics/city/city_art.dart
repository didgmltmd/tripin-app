// 도시 그림(명세 §6.2-5, 웹 ui/graphics/city/city-art.tsx). 9종(tokyo·osaka·kyoto·fukuoka·sapporo·okinawa·nagoya·yokohama·fuji)
// × 5변형(band 320×140 · wide 320×92 · strip 352×64 · square 200×200 · badge 64×64). 그림 자료는 웹에서 덤프한 city_art_data.g.dart.
// - 맞춤: 웹 preserveAspectRatio="xMidYMax slice" — 배율 max(W/w, H/h), 가로 가운데, 바닥 맞춤.
// - 순서: 하늘(옅은 바탕 + 같은 계열 2색 그라데이션 — 앱 유일한 그라데이션) → 해(halo, sun) → 구름(badge 제외) → 원경 →
//   랜드마크 → 바닥 → 수평선 → near → 눈(snowy, badge 제외).
// - play: 레이어 시차 등장(해 0·아래 10 / 구름 120ms·왼쪽 16 / 원경 180ms·아래 12 / 랜드마크 300ms·아래 30 Springs.enter /
//   눈 360ms·위 8, 그 밖 Springs.soft, 투명도 200ms). loop: 해 위아래 ±3(8초), 구름 좌우 ±8(12초) — AmbientLoop.
// - 이름표: semanticsLabel을 주면 그림(이름 읽음), 없으면 장식.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../../util/format.dart' show CityKey, cityKey;
import '../../motion/motion.dart';
import '../../theme/tripin_colors.dart';
import 'city_art_data.g.dart';
import 'city_style.dart';

enum CityVariant { band, wide, strip, square, badge }

/// 변형 비율(w, h)
Size cityVariantSize(CityVariant v) => switch (v) {
      CityVariant.band => const Size(320, 140),
      CityVariant.wide => const Size(320, 92),
      CityVariant.strip => const Size(352, 64),
      CityVariant.square => const Size(200, 200),
      CityVariant.badge => const Size(64, 64),
    };

/// 도시 그림 이름('도쿄 타워와 스카이트리')
String cityArtLabel(String? city) => (kCityArtData[cityKey(city).name]!['label'] as String?) ?? '';

// ---------- 자료 → 그리기 목록(한 번만) ----------

class _Op {
  _Op(this.path, this.style, {this.clip});
  final Path path;
  final CityPaint style;
  final Path? clip;
  late final double strokeScale;
}

class _Compiled {
  _Compiled({
    required this.w,
    required this.h,
    required this.gy,
    required this.sky,
    required this.ground,
    required this.sun,
    required this.halo,
    required this.clouds,
    required this.far,
    required this.mark,
    required this.groundRect,
    required this.horizon,
    required this.near,
    required this.snow,
  });
  final double w, h, gy;
  final String sky, ground;
  final Path sun, halo, clouds, snow;
  final List<_Op> far, mark, near;
  final Rect groundRect, horizon;
}

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

/// a × b(새 목록 — fromFloat64List는 목록을 그대로 쓰므로 복사해야 형제 조각이 부모 행렬을 바꾸지 않는다)
Float64List _mul(Float64List a, Float64List b) =>
    (Matrix4.fromFloat64List(Float64List.fromList(a))..multiply(Matrix4.fromFloat64List(b))).storage;

/// 'translate(a b)' · 'translate(a b) scale(k)' · 'scale(k)' · 'rotate(d)' → 행렬과 배율
(Float64List, double) _parseTf(String? tf) {
  final m = Matrix4.identity();
  var k = 1.0;
  if (tf == null) return (m.storage, k);
  for (final g in RegExp(r'(translate|scale|rotate)\(([^)]*)\)').allMatches(tf)) {
    final args = g.group(2)!.trim().split(RegExp(r'[\s,]+')).map(double.parse).toList();
    switch (g.group(1)) {
      case 'translate':
        m.translateByDouble(args[0], args.length > 1 ? args[1] : 0, 0, 1);
      case 'scale':
        final sx = args[0], sy = args.length > 1 ? args[1] : args[0];
        m.scaleByDouble(sx, sy, 1, 1);
        k *= sx;
      case 'rotate':
        m.rotateZ(args[0] * math.pi / 180);
    }
  }
  return (m.storage, k);
}

Path? _shapePath(Map<String, Object?> s) {
  switch (s['tag']) {
    case 'path':
      final p = parseSvgPathData(s['d'] as String);
      if (s['fillRule'] == 'evenodd') p.fillType = PathFillType.evenOdd;
      return p;
    case 'circle':
      return Path()..addOval(Rect.fromCircle(center: Offset(_d(s['cx']), _d(s['cy'])), radius: _d(s['r'])));
    case 'rect':
      final r = Rect.fromLTWH(_d(s['x']), _d(s['y']), _d(s['w']), _d(s['h']));
      final rx = _d(s['rx']);
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(rx)));
    case 'ellipse':
      final cx = _d(s['cx']), cy = _d(s['cy']), rx = _d(s['rx']), ry = _d(s['ry']);
      return Path()..addOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2));
  }
  return null;
}

CityPaint _styleOf(String? cls, String? weight, CityPaint? inherited) {
  if (cls == null) return inherited ?? kCityStyle['city-ink']!;
  // 여러 클래스가 붙으면 앞에서부터 아는 것
  for (final c in cls.split(' ')) {
    final key = weight == null ? c : '$c/$weight';
    final st = kCityStyle[key] ?? kCityStyle[c];
    if (st != null) return st;
  }
  return inherited ?? kCityStyle['city-ink']!;
}

void _walk(List<Object?> shapes, Float64List m, double k, CityPaint? inherited, Path? clip, List<_Op> out) {
  for (final raw in shapes) {
    final s = (raw as Map).cast<String, Object?>();
    final (tf, tk) = _parseTf(s['tf'] as String?);
    final mm = _mul(m, tf);
    final kk = k * tk;
    final style = _styleOf(s['cls'] as String?, s['weight'] as String?, inherited);
    if (s['tag'] == 'g') {
      var c = clip;
      final clipShapes = s['clip'] as List<Object?>?;
      if (clipShapes != null) {
        final cp = Path();
        for (final cr in clipShapes) {
          final p = _shapePath((cr as Map).cast<String, Object?>());
          if (p != null) cp.addPath(p.transform(mm), Offset.zero);
        }
        c = c == null ? cp : Path.combine(PathOperation.intersect, c, cp);
      }
      _walk((s['children'] as List<Object?>?) ?? const [], mm, kk, s['cls'] == null ? inherited : style, c, out);
      continue;
    }
    final p = _shapePath(s);
    if (p == null) continue;
    out.add(_Op(p.transform(mm), style, clip: clip)..strokeScale = kk);
  }
}

final Map<(CityKey, CityVariant), _Compiled> _cache = {};

_Compiled _compile(CityKey key, CityVariant v) => _cache.putIfAbsent((key, v), () {
      final def = kCityArtData[key.name]!;
      final vv = ((def['variants'] as Map)[v.name] as Map).cast<String, Object?>();
      final frame = (vv['frame'] as Map).cast<String, Object?>();
      final sun = (vv['sun'] as Map).cast<String, Object?>();
      final id = Matrix4.identity().storage;
      // 구름: 자리마다 translate(tx ty) scale(k) 안에 kCloudShapes
      final clouds = Path();
      for (final cr in (vv['clouds'] as List<Object?>)) {
        final cl = (cr as Map).cast<String, Object?>();
        final m = (Matrix4.identity()
              ..translateByDouble(_d(cl['tx']), _d(cl['ty']), 0, 1)
              ..scaleByDouble(_d(cl['scale']), _d(cl['scale']), 1, 1))
            .storage;
        for (final sh in kCloudShapes) {
          final p = _shapePath(sh);
          if (p != null) clouds.addPath(p.transform(m), Offset.zero);
        }
      }
      final far = <_Op>[];
      _walk(vv['far'] as List<Object?>, id, 1, null, null, far);
      final markDef = (vv['mark'] as Map).cast<String, Object?>();
      final mk = _d(markDef['scale']);
      final markM = (Matrix4.identity()
            ..translateByDouble(_d(markDef['tx']), _d(markDef['ty']), 0, 1)
            ..scaleByDouble(mk, mk, 1, 1))
          .storage;
      final mark = <_Op>[];
      _walk(markDef['shapes'] as List<Object?>, markM, mk, null, null, mark);
      final near = <_Op>[];
      _walk(vv['near'] as List<Object?>, id, 1, null, null, near);
      final snow = Path();
      for (final sr in (vv['snow'] as List<Object?>)) {
        final sn = (sr as Map).cast<String, Object?>();
        snow.addOval(Rect.fromCircle(center: Offset(_d(sn['cx']), _d(sn['cy'])), radius: _d(sn['r'])));
      }
      Rect rectOf(String k) {
        final r = (vv[k] as Map).cast<String, Object?>();
        return Rect.fromLTWH(0, _d(r['y']), _d(r['w']), _d(r['h']));
      }

      final sc = Offset(_d(sun['cx']), _d(sun['cy']));
      return _Compiled(
        w: _d(frame['w']),
        h: _d(frame['h']),
        gy: _d(frame['gy']),
        sky: def['sky'] as String,
        ground: def['ground'] as String,
        sun: Path()..addOval(Rect.fromCircle(center: sc, radius: _d(sun['r']))),
        halo: Path()..addOval(Rect.fromCircle(center: sc, radius: _d(sun['haloR']))),
        clouds: clouds,
        far: far,
        mark: mark,
        groundRect: rectOf('groundRect'),
        horizon: rectOf('horizon'),
        near: near,
        snow: snow,
      );
    });

// ---------- 위젯 ----------

class CityArt extends StatefulWidget {
  const CityArt({
    super.key,
    this.city,
    this.cityKey,
    this.variant = CityVariant.band,
    this.play = false,
    this.delay = Duration.zero,
    this.loop = false,
    this.semanticsLabel,
  });

  /// 도시 이름('도쿄') — 목록 밖이면 기본 후지산
  final String? city;

  /// 도시 그림 종류를 바로 줄 때(city보다 우선). 명세의 `key`는 Widget.key와 겹쳐 이 이름으로 둔다.
  final CityKey? cityKey;
  final CityVariant variant;
  final bool play;
  final Duration delay;
  final bool loop;
  final String? semanticsLabel;

  CityKey get resolvedKey => cityKey ?? _cityKeyOf(city);

  @override
  State<CityArt> createState() => _CityArtState();
}

CityKey _cityKeyOf(String? city) => cityKey(city);

class _CityArtState extends State<CityArt> with SingleTickerProviderStateMixin {
  AnimationController? _enter;
  static final _springEnter = SpringCurve(Springs.enter);
  static final _springSoft = SpringCurve(Springs.soft);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_enter != null || !widget.play || reduceMotion(context)) return;
    final longest = _springSoft.duration > _springEnter.duration ? _springSoft.duration : _springEnter.duration;
    _enter = AnimationController(vsync: this, duration: widget.delay + const Duration(milliseconds: 360) + longest)..forward();
  }

  @override
  void dispose() {
    _enter?.dispose();
    super.dispose();
  }

  /// 레이어 i의 (진행 0~1, 투명도)
  (double, double) _layer(double startMs, {bool spring = false}) {
    final c = _enter;
    if (c == null || c.isCompleted) return (1, 1);
    final total = c.duration!.inMicroseconds / 1000;
    final now = c.value * total - widget.delay.inMicroseconds / 1000 - startMs;
    if (now <= 0) return (0, 0);
    final curve = spring ? _springEnter : _springSoft;
    final p = curve.transform((now / curve.duration.inMilliseconds).clamp(0.0, 1.0));
    return (p, (now / 200).clamp(0.0, 1.0));
  }

  _Anim _anim(double sunLoop, double cloudLoop) {
    final (sp, so) = _layer(0);
    final (cp, co) = _layer(120);
    final (fp, fo) = _layer(180);
    final (mp, mo) = _layer(300, spring: true);
    final (np, no) = _layer(360);
    return _Anim(
      sun: Offset(0, 10 * (1 - sp) + sunLoop),
      sunO: so,
      cloud: Offset(-16 * (1 - cp) + cloudLoop, 0),
      cloudO: co,
      far: Offset(0, 12 * (1 - fp)),
      farO: fo,
      mark: Offset(0, 30 * (1 - mp)),
      markO: mo,
      snow: Offset(0, -8 * (1 - np)),
      snowO: no,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final data = _compile(widget.resolvedKey, widget.variant);
    final ratio = cityVariantSize(widget.variant);
    Widget paint(double sunLoop, double cloudLoop) => CustomPaint(
          size: Size.infinite,
          painter: _CityPainter(data, c, widget.variant, _anim(sunLoop, cloudLoop)),
        );
    Widget body;
    final enter = _enter;
    if (widget.loop) {
      // 한 루프(24초)에서 해 8초·구름 12초 주기
      body = AmbientLoop(
        period: const Duration(seconds: 24),
        builder: (context, t, _) {
          final sunY = 3 * math.sin(t * 2 * math.pi * 3);
          final cloudX = 8 * math.sin(t * 2 * math.pi * 2);
          return enter == null ? paint(sunY, cloudX) : AnimatedBuilder(animation: enter, builder: (_, _) => paint(sunY, cloudX));
        },
      );
    } else {
      body = enter == null ? paint(0, 0) : AnimatedBuilder(animation: enter, builder: (_, _) => paint(0, 0));
    }
    // 상자가 정해져 있으면 그 크기(그림은 slice로 채움), 높이가 없으면 변형 비율. LayoutBuilder를 쓰지 않는다(IntrinsicHeight 안에서도 됨).
    body = RepaintBoundary(child: AspectRatio(aspectRatio: ratio.width / ratio.height, child: body));
    final label = widget.semanticsLabel;
    if (label == null) return ExcludeSemantics(child: body);
    return Semantics(label: label, image: true, excludeSemantics: true, child: body);
  }
}

class _Anim {
  const _Anim({
    required this.sun,
    required this.sunO,
    required this.cloud,
    required this.cloudO,
    required this.far,
    required this.farO,
    required this.mark,
    required this.markO,
    required this.snow,
    required this.snowO,
  });
  final Offset sun, cloud, far, mark, snow;
  final double sunO, cloudO, farO, markO, snowO;
}

class _CityPainter extends CustomPainter {
  _CityPainter(this.d, this.c, this.variant, this.a);
  final _Compiled d;
  final TripinColors c;
  final CityVariant variant;
  final _Anim a;

  Paint _fill(Color col, double opacity) => Paint()..color = col.withValues(alpha: col.a * opacity);

  void _ops(Canvas canvas, List<_Op> ops, double layerO) {
    if (layerO <= 0) return;
    for (final op in ops) {
      final st = op.style;
      if (op.clip != null) {
        canvas
          ..save()
          ..clipPath(op.clip!);
      }
      final f = st.fill, s = st.stroke;
      if (f != null) canvas.drawPath(op.path, _fill(f(c), st.opacity * layerO));
      if (s != null) {
        final col = s(c);
        canvas.drawPath(
          op.path,
          Paint()
            ..color = col.withValues(alpha: col.a * st.opacity * layerO)
            ..style = PaintingStyle.stroke
            ..strokeWidth = st.width * op.strokeScale
            ..strokeCap = st.round ? StrokeCap.round : StrokeCap.butt,
        );
      }
      if (op.clip != null) canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.max(size.width / d.w, size.height / d.h);
    final dx = (size.width - d.w * s) / 2;
    final dy = size.height - d.h * s;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(dx, dy)
      ..scale(s);
    final (sky, skySoft) = c.g.family(d.sky);
    // 하늘: 옅은 바탕 + 바닥선까지 같은 계열 그라데이션(위 0.62 → 85% 지점 0)
    canvas.drawRect(Rect.fromLTWH(0, 0, d.w, d.h), Paint()..color = skySoft);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, d.w, d.gy),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.withValues(alpha: kSkyTopOpacity), sky.withValues(alpha: 0)],
          stops: const [0, kSkyStop],
        ).createShader(Rect.fromLTWH(0, 0, d.w, d.gy)),
    );
    // 해(halo + sun)
    if (a.sunO > 0) {
      canvas
        ..save()
        ..translate(a.sun.dx, a.sun.dy);
      canvas.drawPath(d.halo, _fill(c.g.sunSoft, 0.75 * a.sunO));
      canvas.drawPath(d.sun, _fill(c.g.sun, a.sunO));
      canvas.restore();
    }
    // 구름(badge 제외 — 자료에 이미 빠져 있음)
    if (variant != CityVariant.badge && a.cloudO > 0) {
      canvas
        ..save()
        ..translate(a.cloud.dx, a.cloud.dy);
      canvas.drawPath(d.clouds, _fill(c.g.cloud, 0.95 * a.cloudO));
      canvas.restore();
    }
    canvas
      ..save()
      ..translate(a.far.dx, a.far.dy);
    _ops(canvas, d.far, a.farO);
    canvas.restore();
    canvas
      ..save()
      ..translate(a.mark.dx, a.mark.dy);
    _ops(canvas, d.mark, a.markO);
    canvas.restore();
    canvas.drawRect(d.groundRect, Paint()..color = groundColor(d.ground, c));
    canvas.drawRect(d.horizon, _fill(c.g.ink, horizonPaint.opacity));
    _ops(canvas, d.near, 1);
    if (variant != CityVariant.badge && a.snowO > 0) {
      canvas
        ..save()
        ..translate(a.snow.dx, a.snow.dy);
      canvas.drawPath(d.snow, _fill(c.g.cloud, a.snowO));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CityPainter old) => old.d != d || old.c != c || old.a != a;
}
