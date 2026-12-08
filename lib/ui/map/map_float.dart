// 지도 위에 뜬 줄(명세 §7 T2 칩 줄·상태 알약 줄·캐러셀 같은 것)의 틀: 줄의 내용(칩·알약·카드)을 맞으면 줄이 받고,
// 내용 사이 빈 틈·옆 여백은 아래 지도로 넘긴다.
// 왜 틀이 필요한가: Flutter 스크롤(ListView·SingleChildScrollView)은 판정 기본값이 opaque라, 칩·카드 사이 틈까지 줄이 먹는다
// (iPhone 15에서 지도를 끌 수 있는 곳이 화면 높이의 약 41~45%뿐이던 원인). 줄을 만드는 쪽마다 hitTestBehavior를 고치는 대신
// 지도 위에 띄우는 쪽이 이 틀 하나로 감싼다 — 줄 부품(ChipRow 등)을 몰라도 같은 규칙이 적용된다.
// 규칙: 판정이 '스크롤 줄 그 자체'에서 멈추면(그 안의 내용은 안 맞음) 빈 틈으로 보고 지도로 넘긴다.
//       단, 줄이 관성으로 굴러가는 중이면(Scrollable이 안쪽 누름을 잠시 막음) 줄이 받는다 — 손가락을 대서 멈출 수 있게.
//       (HitTestBehavior.deferToChild만 주면 이때 손가락이 지도로 새어 줄을 멈출 수 없다.)
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class MapFloat extends SingleChildRenderObjectWidget {
  const MapFloat({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderMapFloat();
}

class RenderMapFloat extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null || !size.contains(position)) return false;
    // 먼저 버리는 결과에 판정해 보고(부작용 없음), 내용이 맞았을 때만 진짜 결과에 넣는다
    final probe = BoxHitTestResult();
    if (!c.hitTest(probe, position: position)) return false;
    final deepest = probe.path.isEmpty ? null : probe.path.first.target;
    if (deepest is RenderObject && isScrollGap(deepest)) return false;
    return super.hitTest(result, position: position);
  }

  /// 가장 깊이 맞은 것이 스크롤 줄의 바깥 껍질(그 아래 외길로 viewport가 있음)이면 빈 틈.
  /// 그 길에 켜진 IgnorePointer가 있으면 줄이 굴러가는 중 → 틈이 아님(줄이 받아 멈춤).
  @visibleForTesting
  static bool isScrollGap(RenderObject o) {
    RenderObject? n = o;
    while (n != null) {
      if (n is RenderAbstractViewport) return true;
      if (n is RenderIgnorePointer && n.ignoring) return false;
      if (n is! RenderObjectWithChildMixin) return false;
      n = n.child;
    }
    return false;
  }
}
