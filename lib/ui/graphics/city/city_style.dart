// 도시 그림 클래스 → 칠(웹 styles/components/graphics.css의 .city-* 규칙을 그대로 옮김, 명세 §6.2-5).
// 색은 그래픽 팔레트 토큰(TripinColors.g)·accent만. 다크는 같은 도형에 다크 토큰(해 → 달).
import 'package:flutter/painting.dart';

import '../../theme/tripin_colors.dart';

/// 칠 하나: fill 또는 stroke(굵기·둥근 끝), 투명도
class CityPaint {
  const CityPaint({this.fill, this.stroke, this.width = 1, this.round = false, this.opacity = 1});
  final Color Function(TripinColors c)? fill;
  final Color Function(TripinColors c)? stroke;
  final double width;
  final bool round;
  final double opacity;
}

Color _ink(TripinColors c) => c.g.ink;
Color _inkSoft(TripinColors c) => c.g.inkSoft;
Color _cloud(TripinColors c) => c.g.cloud;

/// .city-* 클래스 표(graphics.css 31~280행)
final Map<String, CityPaint> kCityStyle = {
  'city-sun': CityPaint(fill: (c) => c.g.sun),
  'city-halo': CityPaint(fill: (c) => c.g.sunSoft, opacity: 0.75),
  'city-cloud': const CityPaint(fill: _cloud, opacity: 0.95),
  'city-far': const CityPaint(fill: _inkSoft, opacity: 0.4),
  'city-ink': const CityPaint(fill: _ink),
  'city-ink-soft': const CityPaint(fill: _inkSoft),
  'city-mount': const CityPaint(fill: _inkSoft),
  'city-trunk': const CityPaint(fill: _inkSoft),
  'city-white': const CityPaint(fill: _cloud),
  'city-edge': const CityPaint(stroke: _inkSoft, width: 1),
  'city-line': const CityPaint(stroke: _inkSoft, width: 1.4),
  'city-sea': CityPaint(fill: (c) => c.g.sea),
  'city-wave': CityPaint(stroke: (c) => c.g.seaSoft, width: 1.2, round: true),
  'city-gold': CityPaint(fill: (c) => c.g.sun),
  'city-sakura': CityPaint(fill: (c) => c.g.sakura),
  'city-matcha': CityPaint(fill: (c) => c.g.matcha),
  'city-skyfill': CityPaint(fill: (c) => c.g.sky),
  'city-accent': CityPaint(fill: (c) => c.accent),
  'city-stone': const CityPaint(stroke: _ink, width: 0.8, opacity: 0.22),
  'city-ring': const CityPaint(stroke: _ink, width: 1.4, round: true),
  'city-hand': const CityPaint(stroke: _ink, width: 1.4, round: true),
  'city-facet': const CityPaint(stroke: _cloud, width: 1, opacity: 0.6),
  'city-rim': const CityPaint(stroke: _ink, width: 2.2),
  'city-rim/thin': const CityPaint(stroke: _ink, width: 1),
  'city-spoke': const CityPaint(stroke: _inkSoft, width: 0.8),
};

/// 바닥 종류 → 색(.city-ground-*)
Color groundColor(String ground, TripinColors c) => switch (ground) {
      'snowy' => c.g.cloud,
      'matcha' => c.g.matcha,
      'sea' => c.g.sea,
      _ => c.g.sand,
    };

/// 수평선(.city-horizon): ink 12%
CityPaint get horizonPaint => const CityPaint(fill: _ink, opacity: 0.12);

/// 하늘 그라데이션 위 끝 투명도(.city-sky-top stop-opacity)
const double kSkyTopOpacity = 0.62;

/// 그라데이션이 끝나는 자리(stop offset 0.85)
const double kSkyStop = 0.85;
