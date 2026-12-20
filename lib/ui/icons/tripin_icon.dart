// 아이콘(명세 §6.2-1, 웹 ui/icons.tsx). icon_data.g.dart(없으면 앱 전용 icon_extra.dart)의 path를 처음 쓸 때 parseSvgPathData로 한 번 바꿔 캐시한다.
// 24 격자를 size로 늘리고 선 굵기 = stroke × size / 24, 둥근 끝·둥근 이음. fill 조각은 채움. filled면 전체를 채움(재생 삼각형).
// 장식 — 접근 이름은 감싼 버튼이 준다(TIconButton의 label).
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../data/models/save.dart' show PlaceCategory;
import '../theme/tripin_colors.dart' show kBlack;
import 'icon_data.g.dart';
import 'icon_extra.dart';

export 'icon_data.g.dart' show TI, kIconData;
export 'icon_extra.dart' show TX;

final Map<String, List<(Path, bool)>> _cache = {};

/// 이름 → 24 격자 Path 조각(캐시). 모르는 이름은 빈 목록.
List<(Path, bool)> iconPaths(String name) =>
    _cache.putIfAbsent(name, () => [for (final p in kIconData[name] ?? kExtraIconData[name] ?? const <IconPiece>[]) (parseSvgPathData(p.d), p.fill)]);

/// 장소 종류 → 아이콘 이름(웹 categoryIcon). 모르는 종류는 cat-other.
String categoryIcon(PlaceCategory c) => kCategoryIcon[c.name] ?? TI.catOther;

class TripinIcon extends StatelessWidget {
  const TripinIcon(this.name, {super.key, this.size = 24, this.color, this.stroke = 2, this.filled = false});

  final String name;
  final double size;

  /// 없으면 IconTheme 색(그것도 없으면 DefaultTextStyle 색)
  final Color? color;
  final double stroke;

  /// 전체를 채움(웹 Icon filled — 재생 삼각형 등)
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? kBlack;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: IconPainter(name, color: c, stroke: stroke, filled: filled)),
      ),
    );
  }
}

/// 아이콘을 캔버스에 그리는 painter(핀 비트맵·장면 그림에서도 같은 모양을 쓴다).
class IconPainter extends CustomPainter {
  const IconPainter(this.name, {required this.color, this.stroke = 2, this.filled = false});

  final String name;
  final Color color;
  final double stroke;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) => paintIcon(canvas, name, Offset.zero & size, color: color, stroke: stroke, filled: filled);

  @override
  bool shouldRepaint(IconPainter old) =>
      old.name != name || old.color != color || old.stroke != stroke || old.filled != filled;
}

/// 사각 rect 안에 아이콘 하나(24 격자를 rect에 맞춤).
void paintIcon(Canvas canvas, String name, Rect rect, {required Color color, double stroke = 2, bool filled = false}) {
  final k = rect.width / 24;
  canvas.save();
  canvas.translate(rect.left, rect.top);
  canvas.scale(k, rect.height / 24);
  final line = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  final fill = Paint()
    ..color = color
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  for (final (path, isFill) in iconPaths(name)) {
    if (isFill || filled) canvas.drawPath(path, fill);
    canvas.drawPath(path, line);
  }
  canvas.restore();
}
