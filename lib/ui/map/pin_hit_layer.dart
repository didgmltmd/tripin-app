// 핀 누름 판정 층(명세 §6.3 PinHitLayer): FlutterMap 바깥 위 Stack 형제. '누름만 받고 손동작은 지도로 보낸다'.
// - 무엇이 어디 있는지는 PinLayerState.place(= placePins) — 그림 층과 같은 계산(묶음 원도 그대로 판정).
// - hitTest: 핀 머리(반경 22)나 묶음 원 위면 자기 항목을 결과에 넣되 false를 돌려준다 → Stack이 아래 FlutterMap까지 판정을 잇는다.
//   그래서 핀 위에서 시작한 끌기·핀치·두 손가락 이동·관성은 모두 지도가 받는다(전에는 이 층이 포인터를 독점해 끌기가 막혔다).
// - 이 층은 탭 인식기 하나만 둔다(끌기 인식기 없음). 경기장에 지도 인식기보다 먼저 들어가므로(판정 경로 순서),
//   손을 그냥 떼면 정리(sweep)에서 이 탭이 이긴다 → 핀 누름은 즉시이고 지도의 두 번 눌러 확대와 다투지 않는다.
//   터치 허용치(18)를 넘게 움직이면 탭이 스스로 물러나고 지도 끌기가 이긴다. 꾹 누름(500ms)은 지도 것(핀 누름 아님).
// - 무엇을 눌렀는지는 손이 닿은 순간의 배치로 정한다(관성으로 지도가 흐르는 중에 눌러도 닿은 그 핀).
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'map_point.dart';
import 'pin_layer.dart';
import 'pin_placement.dart';

class PinHitLayer extends StatelessWidget {
  const PinHitLayer({
    super.key,
    required this.points,
    required this.controller,
    required this.state,
    this.extraHeld,
    this.onPinTap,
    this.onClusterTap,
  });

  final List<MapPoint> points;
  final MapController controller;

  /// 그림 층과 같은 상태(숨김·고름) — 배치가 같게
  final PinLayerState state;

  /// 비행 중이라 숨긴 핀(PinHolds)
  final ValueListenable<Set<int>>? extraHeld;

  /// 핀 누름(없으면 핀 자리도 지도 것)
  final void Function(int id)? onPinTap;

  /// 묶음 원 누름(그 묶음의 점들)
  final void Function(List<MapPoint> members)? onClusterTap;

  /// 이 자리(지도 상자 좌표)에서 누를 수 있는 것
  PinMark? markAt(Offset local, Size size) {
    MapCamera cam;
    try {
      cam = controller.camera;
    } catch (_) {
      return null;
    }
    final m = state.place(points, cam, size, extraHeld?.value ?? const {}).hitAt(local);
    return switch (m) {
      PlacedPin() when onPinTap != null => m,
      PinCluster() when onClusterTap != null => m,
      _ => null,
    };
  }

  void _tap(PinMark m) {
    switch (m) {
      case PlacedPin():
        onPinTap?.call(m.point.id);
      case PinCluster():
        onClusterTap?.call(m.members);
    }
  }

  @override
  Widget build(BuildContext context) => _HitArea(markAt: markAt, onTap: _tap);
}

class _HitArea extends LeafRenderObjectWidget {
  const _HitArea({required this.markAt, required this.onTap});
  final PinMark? Function(Offset local, Size size) markAt;
  final void Function(PinMark mark) onTap;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHitArea(markAt, onTap);

  @override
  void updateRenderObject(BuildContext context, _RenderHitArea r) {
    r
      ..markAt = markAt
      ..onTap = onTap;
  }
}

class _RenderHitArea extends RenderBox {
  _RenderHitArea(this.markAt, this.onTap) {
    _tap = TapGestureRecognizer(debugOwner: this)
      ..onTapUp = (_) {
        final m = _down;
        _down = null;
        if (m != null) onTap(m);
      }
      ..onTapCancel = () => _down = null;
  }

  PinMark? Function(Offset local, Size size) markAt;
  void Function(PinMark mark) onTap;
  late final TapGestureRecognizer _tap;

  /// 손이 닿은 순간 맞은 것
  PinMark? _down;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (size.contains(position) && markAt(position, size) != null) {
      result.add(BoxHitTestEntry(this, position));
    }
    // 판정을 여기서 멈추지 않는다: 아래 지도도 같은 포인터를 받는다(끌기·핀치·관성은 지도 것)
    return false;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (event is PointerDownEvent) {
      final m = markAt(event.localPosition, size);
      if (m == null) return;
      _down = m;
      _tap.addPointer(event);
    }
  }

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }
}
