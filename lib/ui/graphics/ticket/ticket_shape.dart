// 보딩 티켓 모양(명세 §6.2-6 TicketShape): 반경 20, 그루터기 경계(오른쪽에서 stubWidth) 위·아래에 반지름 9 반원 홈이 실제로 잘림.
// 경계선(절취선) = lineStrong 점선(굵기 1.5, dash 4·6)은 TicketPerforation이 그린다.
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

class TicketShape extends ShapeBorder {
  const TicketShape({this.stubWidth = 96, this.radius = 20, this.notch = 9, this.side = BorderSide.none, this.dashed = false});

  final double stubWidth;
  final double radius;
  final double notch;
  final BorderSide side;

  /// 테두리를 점선으로(빈 티켓 자리 TicketSlot — dash 6·6)
  final bool dashed;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  Path _shape(Rect rect) {
    final outer = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    if (stubWidth <= 0 || notch <= 0) return outer;
    final x = rect.right - stubWidth;
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(x, rect.top), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(x, rect.bottom), radius: notch));
    return Path.combine(PathOperation.difference, outer, holes);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _shape(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _shape(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    final p = _shape(rect.deflate(side.width / 2));
    final paint = side.toPaint()..strokeJoin = StrokeJoin.round;
    canvas.drawPath(dashed ? dashPath(p, dashArray: CircularIntervalList<double>([6, 6])) : p, paint);
  }

  @override
  ShapeBorder scale(double t) =>
      TicketShape(stubWidth: stubWidth * t, radius: radius * t, notch: notch * t, side: side.scale(t), dashed: dashed);
}

/// 절취선(그루터기 경계 점선 — 홈 사이만)
class TicketPerforation extends CustomPainter {
  const TicketPerforation({required this.stubWidth, required this.color, this.notch = 9, this.width = 1.5});
  final double stubWidth;
  final Color color;
  final double notch;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - stubWidth;
    final p = Path()
      ..moveTo(x, notch + 3)
      ..lineTo(x, size.height - notch - 3);
    canvas.drawPath(
      dashPath(p, dashArray: CircularIntervalList<double>([4, 6])),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(TicketPerforation old) => old.stubWidth != stubWidth || old.color != color;
}
