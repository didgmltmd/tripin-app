// 브랜드(명세 §6.2-2, 웹 ui/brand.tsx): 로고 마크 = 둥근 사각 '릴스 프레임' 머리 + 핀 꼬리 + 뚫린 재생 삼각형(evenodd).
// LogoMark: 정사각 size 상자에 24 격자 그대로(상단 바·스플래시·도장 가운데). 장식 — 이름은 감싼 쪽이 준다.
// BrandPin: 핀으로 쓰는 로고(높이 = size × 1.25, 끝점 = 상자 아래 가운데). 주홍 바탕 + 흰 재생 삼각형.
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme/tripin_colors.dart';
import 'brand_data.g.dart';

export 'brand_data.g.dart';

final Path _logo = parseSvgPathData(kLogoPath)..fillType = PathFillType.evenOdd;
final Path _silhouette = parseSvgPathData(kLogoSilhouette);
final Path _play = parseSvgPathData(kLogoPlay);

/// 로고 실루엣(24 격자, 재생 구멍 없음) — 핀 몸통
Path get logoSilhouettePath => _silhouette;

/// 재생 삼각형(24 격자)
Path get logoPlayPath => _play;

/// 실루엣이 차지하는 영역(웹 PIN_VIEWBOX '3.6 1 16.8 21' — 끝점(12,22)이 아래 가운데)
const Rect kPinViewBox = Rect.fromLTWH(3.6, 1, 16.8, 21);

class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 24, this.color});

  final double size;

  /// 기본 accent
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? TripinColors.of(context).accent;
    return ExcludeSemantics(
      child: SizedBox.square(dimension: size, child: CustomPaint(painter: _LogoPainter(c))),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / kLogoViewBox, size.height / kLogoViewBox);
    canvas.drawPath(_logo, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color;
}

/// 핀 모양 로고(물방울 + 재생 삼각형). 폭 size, 높이 size × 1.25, 끝점 = 아래 가운데.
class BrandPin extends StatelessWidget {
  const BrandPin({super.key, this.size = 32, this.fill, this.glyph, this.ring = true});

  final double size;

  /// 몸통 색(기본 accent)
  final Color? fill;

  /// 재생 삼각형 색(기본 onAccent)
  final Color? glyph;

  /// 바탕색 테(지도·사진 위에서 떠 보이게)
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size * 1.25,
        child: CustomPaint(
          painter: BrandPinPainter(fill: fill ?? c.accent, glyph: glyph ?? c.onAccent, ring: ring ? c.bg : null),
        ),
      ),
    );
  }
}

/// 핀 그리기(상자 = 폭 w, 높이 w × 1.25, 실루엣 viewBox를 상자에 맞춤). 아이콘을 얹을 때는 [iconRect]를 쓴다.
class BrandPinPainter extends CustomPainter {
  const BrandPinPainter({required this.fill, this.glyph, this.ring, this.icon});

  final Color fill;

  /// 재생 삼각형 색(null이면 삼각형 없음)
  final Color? glyph;

  /// 테 색(null이면 테 없음)
  final Color? ring;

  /// 머리 가운데에 얹을 그림(종류 아이콘 등). 머리 사각을 받는다.
  final void Function(Canvas canvas, Rect head)? icon;

  /// 상자 크기에서 머리 사각(24 격자 4~20 × 2~18)
  static Rect headRect(Size size) {
    final k = size.width / kPinViewBox.width;
    return Rect.fromLTWH((4 - kPinViewBox.left) * k, (2 - kPinViewBox.top) * k, 16 * k, 16 * k);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / kPinViewBox.width;
    canvas.save();
    canvas.scale(k, size.height / kPinViewBox.height);
    canvas.translate(-kPinViewBox.left, -kPinViewBox.top);
    if (ring != null) {
      canvas.drawPath(
        _silhouette,
        Paint()
          ..color = ring!
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3 / k,
      );
    }
    canvas.drawPath(_silhouette, Paint()..color = fill);
    if (glyph != null) canvas.drawPath(_play, Paint()..color = glyph!);
    canvas.restore();
    icon?.call(canvas, headRect(size));
  }

  @override
  bool shouldRepaint(BrandPinPainter old) =>
      old.fill != fill || old.glyph != glyph || old.ring != ring || old.icon != icon;
}
