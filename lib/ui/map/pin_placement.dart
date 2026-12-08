// 핀 배치(명세 §6.3 PinLayer·PinHitLayer가 함께 쓰는 한 계산): 카메라·지도 크기·숨김으로 '보이는 핀'과 '묶음(클러스터)'을 정한다.
// 그림(PinLayer)과 누름 판정(PinHitLayer)이 이 함수 하나만 쓴다 → 보이는 것과 눌리는 것이 어긋나지 않는다
// (전에는 판정 층이 묶음을 몰라, 묶음에 들어간 핀의 원래 자리가 '보이지 않는 누름 자리'로 남았다).
// - 화면 밖 + 48 여유까지만 둔다(그리지 않는 핀은 누를 수도 없다).
// - 묶음: 확대 ≤ 11이고 보이는 점이 40개 넘으면 화면 64pt 칸으로 묶는다. 칸에 하나면 그냥 핀, 둘 이상이면 가운데(평균) 숫자 원(반지름 18.5).
// - 그리는 순서 = marks 순서. 고른 핀은 맨 뒤(맨 위). 판정은 거꾸로(위에 그린 것부터), 겹치면 더 가까운 것.
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../graphics/pins.dart' show pinHeadFromTip;
import 'map_point.dart';

/// 묶음을 쓰는 가장 큰 확대
const double kClusterMaxZoom = 11;

/// 보이는 점이 이보다 많을 때만 묶음
const int kClusterMinPoints = 40;

/// 묶음 칸(화면 pt)
const double kClusterCell = 64;

/// 묶음 원 반지름(바탕 테 포함)
const double kClusterRadius = 18.5;

/// 핀·묶음 누름 반경(= 44 상자)
const double kPinHitRadius = 22;

/// 고른·강조한 핀은 이 배율로 그린다(머리도 그만큼 위로)
const double kPinRaisedScale = 1.15;

/// 그리는 것 하나(핀 또는 묶음)
sealed class PinMark {
  const PinMark();

  /// 누름 판정 중심
  Offset get hitCenter;

  /// 누름 판정 반경
  double get hitRadius;
}

/// 묶이지 않은 핀 하나: 끝점(tip)이 좌표 자리
final class PlacedPin extends PinMark {
  const PlacedPin(this.point, this.tip, {this.raised = false});

  final MapPoint point;
  final Offset tip;

  /// 고름·강조(1.15배)
  final bool raised;

  /// 핀 머리 가운데(누르는 곳)
  Offset get head => tip + pinHeadFromTip(point.kind, point.size) * (raised ? kPinRaisedScale : 1);

  @override
  Offset get hitCenter => head;

  @override
  double get hitRadius => raised ? kPinHitRadius * kPinRaisedScale : kPinHitRadius;
}

/// 묶음 하나: 칸 안 핀 끝점들의 평균 자리에 숫자 원
final class PinCluster extends PinMark {
  const PinCluster(this.center, this.members);

  final Offset center;
  final List<MapPoint> members;

  @override
  Offset get hitCenter => center;

  /// 원(18.5)보다 조금 넓은 44 상자
  @override
  double get hitRadius => kPinHitRadius;
}

class PinPlacement {
  const PinPlacement(this.marks);

  /// 그리는 순서(뒤가 위)
  final List<PinMark> marks;

  bool get clustered => marks.any((m) => m is PinCluster);

  /// 이 자리(지도 상자 좌표)를 누르면 맞는 것. 겹치면 더 가까운 것, 같으면 위에 그린 것. 없으면 null.
  PinMark? hitAt(Offset local) {
    PinMark? best;
    var bestD = double.infinity;
    for (var i = marks.length - 1; i >= 0; i--) {
      final m = marks[i];
      final d = (m.hitCenter - local).distance;
      if (d <= m.hitRadius && d < bestD) {
        bestD = d;
        best = m;
      }
    }
    return best;
  }
}

/// 핀 배치 한 번. hidden = 그리지도 누르지도 않을 핀(hold·비행 중).
PinPlacement placePins({
  required List<MapPoint> points,
  required MapCamera camera,
  required Size size,
  required bool Function(int id) hidden,
  int? selected,
  int? highlighted,
}) {
  final view = (Offset.zero & size).inflate(48);
  final visible = <(MapPoint, Offset)>[];
  for (final p in points) {
    if (hidden(p.id)) continue;
    final o = camera.latLngToScreenOffset(p.latLng);
    if (!view.contains(o)) continue;
    visible.add((p, o));
  }
  bool raised(MapPoint p) => p.id == selected || p.id == highlighted;

  if (camera.zoom <= kClusterMaxZoom && visible.length > kClusterMinPoints) {
    final cells = <(int, int), List<(MapPoint, Offset)>>{};
    for (final v in visible) {
      (cells[((v.$2.dx / kClusterCell).floor(), (v.$2.dy / kClusterCell).floor())] ??= []).add(v);
    }
    final marks = <PinMark>[];
    for (final group in cells.values) {
      if (group.length == 1) {
        final (p, tip) = group.first;
        marks.add(PlacedPin(p, tip, raised: raised(p)));
        continue;
      }
      var sx = 0.0, sy = 0.0;
      for (final g in group) {
        sx += g.$2.dx;
        sy += g.$2.dy;
      }
      marks.add(PinCluster(Offset(sx / group.length, sy / group.length), [for (final g in group) g.$1]));
    }
    return PinPlacement(marks);
  }

  // 고른 핀은 맨 위(나머지 순서는 그대로)
  final rest = <PinMark>[];
  final top = <PinMark>[];
  for (final (p, tip) in visible) {
    (p.id == selected ? top : rest).add(PlacedPin(p, tip, raised: raised(p)));
  }
  return PinPlacement([...rest, ...top]);
}
