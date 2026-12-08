// v1.1 공통 시험 도우미(명세 §10.4 ①~⑪). F가 틀을 주고 각 화면 작업자가 자기 화면 시험에 쓴다.
//
// ① 오프라인 hitTest      expectNotCoveredByBand(tester, button)            — 위 바 버튼 가운데가 그 버튼에 맞고 띠와 겹치지 않음
// ② 키보드               setKeyboard(tester, 300) · expectAboveKeyboard(tester, field)
// ③ 햅틱 예산             recordHaptics(tester)(golden.dart) · expectHaptics(rec, [...])
// ④ 뒤로 가기 띠           horizontalDragStartX(tester, finder, moved: …)      — 가로 끌기가 시작되는 가장 왼쪽 x(≥ kBackEdge여야)
// ⑤ 뒤로 가기 단조         recordRouteValues(route) · edgeDragRelease(tester, at: 0.6)
// ⑥ 덮임                  isCovered(tester, finder) · tickerOn(tester, finder)
// ⑦ 완료 이음새            (app_harness.dart의 pumpApp + showDone)
// ⑧ 바 비침               rectsOverlap(a, b) · scrollScan(tester, scrollable, to:, step:, check:)
// ⑨ 누름 대상              expectHitsTarget(tester, point, finder)
// ⑩ 지도 두 번 누름         doubleTapAt(tester, point)
// ⑪ 하나만                expectSingle(finder)
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/routes/covered_scope.dart';
import 'package:tripin/ui/widgets/offline_band.dart';

// ---------- ① 오프라인 hitTest ----------

/// 버튼 가운데를 누르면 그 버튼이 맞고(띠가 막지 않음), 버튼 사각과 보이는 오프라인 띠 사각이 겹치지 않는다.
void expectNotCoveredByBand(WidgetTester tester, Finder button) {
  final rect = tester.getRect(button);
  expectHitsTarget(tester, rect.center, button);
  for (final e in find.byType(OfflineBand).evaluate()) {
    if (CoveredScope.isCovered(e)) continue; // 덮인(그리지 않는) 아래 화면의 띠
    final box = e.renderObject as RenderBox?;
    if (box == null || !box.hasSize || box.size.height <= 0) continue;
    final band = box.localToGlobal(Offset.zero) & box.size;
    expect(rectsOverlap(rect, band), isFalse, reason: '버튼 $rect 와 오프라인 띠 $band 가 겹침');
  }
}

// ---------- ② 키보드 ----------

/// 키보드 높이(논리 px)를 흉내 낸다(addTearDown으로 되돌림). 0이면 내림.
void setKeyboard(WidgetTester tester, double bottom) {
  final dpr = tester.view.devicePixelRatio;
  tester.view.viewInsets = FakeViewPadding(bottom: bottom * dpr);
  addTearDown(tester.view.resetViewInsets);
}

/// 그 위젯 사각의 아래 끝이 키보드 위에 있다.
void expectAboveKeyboard(WidgetTester tester, Finder f) {
  final view = tester.view;
  final kb = view.viewInsets.bottom / view.devicePixelRatio;
  final h = view.physicalSize.height / view.devicePixelRatio;
  final r = tester.getRect(f);
  expect(r.bottom, lessThanOrEqualTo(h - kb + 0.5), reason: '$r 가 키보드(위 끝 ${h - kb})에 가림');
}

// ---------- ③ 햅틱 예산 ----------

void expectHaptics(List<Haptic> rec, List<Haptic> want) => expect(rec, want);

// ---------- ④ 뒤로 가기 띠 ----------

/// 화면 왼쪽부터 x를 늘려 가며 가로 끌기(왼쪽으로 60)를 해 보고 moved()가 참이 되는 가장 왼쪽 x(못 찾으면 null).
/// 매번 되돌리려면 reset을 준다. y는 finder 가운데.
Future<double?> horizontalDragStartX(
  WidgetTester tester,
  Finder target, {
  required bool Function() moved,
  Future<void> Function()? reset,
  double from = 0,
  double to = 60,
  double step = 2,
  double dx = -60,
}) async {
  final y = tester.getRect(target).center.dy;
  for (var x = from; x <= to; x += step) {
    final g = await tester.startGesture(Offset(x, y));
    await g.moveBy(Offset(dx / 3, 0));
    await g.moveBy(Offset(dx / 3, 0));
    await g.moveBy(Offset(dx / 3, 0));
    await g.up();
    await tester.pumpAndSettle();
    if (moved()) return x;
    await reset?.call();
  }
  return null;
}

/// Scrollable(가로)의 위치가 바뀌었는지 보는 도우미
bool Function() scrollMoved(WidgetTester tester, Finder scrollable) {
  final pos = tester.state<ScrollableState>(scrollable).position;
  final start = pos.pixels;
  return () => (pos.pixels - start).abs() > 0.5;
}

// ---------- ⑤ 뒤로 가기 단조 ----------

/// 라우트 animation 값을 바뀔 때마다 적는다(끝나면 remove 호출).
class RouteValueRecorder {
  RouteValueRecorder(this.route) {
    route.animation!.addListener(_on);
  }
  final ModalRoute<Object?> route;
  final List<double> values = [];
  void _on() => values.add(route.animation!.value);
  void stop() => route.animation!.removeListener(_on);

  /// 기록 중 앞 값보다 커진 프레임 수(닫기 쪽이면 0이어야)
  int get increases {
    var n = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[i - 1] + 1e-9) n++;
    }
    return n;
  }

  /// 앞 값보다 작아진 프레임 수(되돌리기 쪽이면 0이어야)
  int get decreases {
    var n = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] < values[i - 1] - 1e-9) n++;
    }
    return n;
  }
}

/// 왼쪽 가장자리(x 4)에서 오른쪽으로 화면 폭 × (1 − at)만큼 끈 뒤(값이 at 근처) 기록을 시작하고 놓는다.
/// 돌려주는 기록기는 '놓은 뒤' 값만 가진다. 놓는 속도는 0에 가깝게(천천히 끝냄).
Future<({RouteValueRecorder rec, double atRelease})> edgeDragRelease(WidgetTester tester, ModalRoute<Object?> route, {required double at}) async {
  final w = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final y = tester.view.physicalSize.height / tester.view.devicePixelRatio / 2;
  final g = await tester.startGesture(Offset(4, y));
  final total = w * (1 - at);
  const steps = 20;
  for (var i = 0; i < steps; i++) {
    await g.moveBy(Offset(total / steps + (i == 0 ? kTouchSlop : 0), 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  // 멈춘 채 잠시(속도 0)
  await tester.pump(const Duration(milliseconds: 300));
  final v = route.animation!.value;
  final rec = RouteValueRecorder(route);
  await g.up();
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpAndSettle();
  rec.stop();
  return (rec: rec, atRelease: v);
}

// ---------- ⑥ 덮임 ----------

bool isCovered(WidgetTester tester, Finder f) => CoveredScope.isCovered(tester.element(f));

bool tickerOn(WidgetTester tester, Finder f) => TickerMode.valuesOf(tester.element(f)).enabled;

// ---------- ⑧ 바 비침 ----------

bool rectsOverlap(Rect a, Rect b) => a.overlaps(b) && a.intersect(b).width > 0.5 && a.intersect(b).height > 0.5;

/// 스크롤을 from → to까지 step 간격으로 옮기며 매번 check(offset)
Future<void> scrollScan(
  WidgetTester tester,
  ScrollController controller, {
  double from = 0,
  required double to,
  double step = 5,
  required void Function(double offset) check,
}) async {
  for (var o = from; o <= to; o += step) {
    controller.jumpTo(o.clamp(controller.position.minScrollExtent, controller.position.maxScrollExtent));
    await tester.pump();
    check(o);
  }
}

// ---------- ⑨ 누름 대상 ----------

/// point를 누르면 finder의 렌더 객체가 맞는다(위에 다른 층이 막지 않음).
void expectHitsTarget(WidgetTester tester, Offset point, Finder target) {
  final view = tester.view;
  final result = HitTestResult();
  tester.binding.hitTestInView(result, point, view.viewId);
  final targets = {for (final e in target.evaluate()) e.renderObject};
  final hit = result.path.any((entry) => targets.contains(entry.target));
  expect(hit, isTrue, reason: '$point 가 $target 에 닿지 않음(위에 다른 층)');
}

// ---------- ⑩ 지도 두 번 누름 ----------

Future<void> doubleTapAt(WidgetTester tester, Offset p) async {
  await tester.tapAt(p);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(p);
  await tester.pump(const Duration(milliseconds: 400));
}

// ---------- ⑪ 하나만 ----------

void expectSingle(Finder f) => expect(f, findsOneWidget);

/// 화면 크기(논리 px)
ui.Size logicalScreen(WidgetTester tester) => tester.view.physicalSize / tester.view.devicePixelRatio;
