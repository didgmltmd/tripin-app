// 조작 없는 작은 지도(명세 §6.3 StaticMap): 위치 블록 160 · 지도 띠 88 · 하루 지도 260. 같은 타일·핀 층, interactive false,
// 미니 행렬(§3.6). 누름은 상자 전체(onTap). 이름은 semanticsLabel.
import 'package:flutter/widgets.dart';

import '../../data/models/plan.dart' show LatLngLite;
import '../theme/tokens.dart';
import '../widgets/pressable.dart';
import 'paper_map.dart';

class StaticMap extends StatelessWidget {
  const StaticMap({
    super.key,
    required this.points,
    this.route,
    this.height = 160,
    this.zoom = 15,
    this.onTap,
    required this.semanticsLabel,
    this.radius = T.rLg,
  });

  final List<MapPoint> points;
  final List<LatLngLite>? route;
  final double height;
  final double zoom;
  final VoidCallback? onTap;
  final String semanticsLabel;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final map = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        child: AbsorbPointer(
          child: PaperMap(points: points, route: route, interactive: false, mini: true, initialZoom: zoom, padding: const EdgeInsets.all(28)),
        ),
      ),
    );
    if (onTap == null) return Semantics(label: semanticsLabel, image: true, excludeSemantics: true, child: map);
    return Pressable(onTap: onTap, scale: 0.98, semanticsLabel: semanticsLabel, child: ExcludeSemantics(child: map));
  }
}
