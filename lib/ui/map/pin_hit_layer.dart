// 핀 누름 판정 층(명세 §6.3 PinHitLayer): FlutterMap 바깥 위 Stack 형제. hitTestSelf가 핀 머리 가운데에서 반경 22(=44 상자) 안일 때만 참.
// 그래서 핀 위 포인터는 flutter_map의 바깥 Listener·두 번 눌러 확대 인식기에 닿지 않는다 → 핀 누름이 확대와 다투거나 두 번 누름
// 대기만큼 늦어지지 않는다. 그 밖 자리는 지도로 간다. 핀 원 안에서 시작한 끌기는 지도를 움직이지 않는다.
// 핀 화면 좌표는 PinLayer와 같은 카메라 값(MapController.camera)으로 판정 순간에 계산.
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../graphics/pins.dart' show pinHeadFromTip;
import 'map_point.dart';

/// 판정 반경
const double kPinHitRadius = 22;

class PinHitLayer extends StatelessWidget {
  const PinHitLayer({super.key, required this.points, required this.controller, required this.onPinTap, this.isHidden});

  final List<MapPoint> points;
  final MapController controller;
  final void Function(int id) onPinTap;

  /// 숨긴 핀(hold·비행 중)은 판정하지 않음
  final bool Function(int id)? isHidden;

  @override
  Widget build(BuildContext context) => _HitArea(
        hitAt: (local) => _hit(local),
        onTapUp: (local) {
          final id = _hit(local);
          if (id != null) onPinTap(id);
        },
      );

  /// 이 자리(지도 상자 좌표)에 있는 핀 id(겹치면 가장 가까운 것, 같으면 나중에 그린 것)
  int? _hit(Offset local) {
    MapCamera cam;
    try {
      cam = controller.camera;
    } catch (_) {
      return null;
    }
    int? best;
    var bestD = double.infinity;
    for (final p in points) {
      if (isHidden?.call(p.id) ?? false) continue;
      final head = cam.latLngToScreenOffset(p.latLng) + pinHeadFromTip(p.kind, p.size);
      final d = (head - local).distance;
      if (d <= kPinHitRadius && d <= bestD) {
        bestD = d;
        best = p.id;
      }
    }
    return best;
  }
}

class _HitArea extends LeafRenderObjectWidget {
  const _HitArea({required this.hitAt, required this.onTapUp});
  final int? Function(Offset local) hitAt;
  final void Function(Offset local) onTapUp;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHitArea(hitAt, onTapUp);

  @override
  void updateRenderObject(BuildContext context, _RenderHitArea r) {
    r
      ..hitAt = hitAt
      ..onTapUp = onTapUp;
  }
}

class _RenderHitArea extends RenderBox {
  _RenderHitArea(this.hitAt, this.onTapUp) {
    _tap = TapGestureRecognizer(debugOwner: this)..onTapUp = (d) => onTapUp(d.localPosition);
    // 핀 원 안에서 시작한 끌기는 지도로 가지 않게 끌기도 이 층이 가져간다(아무 일도 하지 않음)
    _pan = PanGestureRecognizer(debugOwner: this)..onUpdate = (_) {};
  }

  int? Function(Offset local) hitAt;
  void Function(Offset local) onTapUp;
  late final TapGestureRecognizer _tap;
  late final PanGestureRecognizer _pan;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) => hitAt(position) != null;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position) || !hitTestSelf(position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (event is PointerDownEvent) {
      _tap.addPointer(event);
      _pan.addPointer(event);
    }
  }

  @override
  void dispose() {
    _tap.dispose();
    _pan.dispose();
    super.dispose();
  }
}
