// R3 여행 지도 손동작(로드맵 2026-12-08 부록 A ④, 1단계 지도):
// - 빈 지도를 누르면 고른 핀이 풀리고 미리보기 카드가 닫힘(MapOptions.onTap)
// - 왼쪽 가장자리(20) 뒤로 가기(CupertinoPageRoute)와 지도 끌기: 띠 밖 가로 끌기·띠 안 세로 끌기는 지도,
//   띠 안에서 시작한 오른쪽 끌기만 뒤로 가기(iOS 표준). 지도 끌기가 막히는 자리는 그 20pt 띠의 가로 끌기뿐.
// - [전체 보기]·저작권 표기는 바닥 [닫기] 알약 줄에 맞춰 놓이고 [닫기]와 겹치지 않음
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/trip_map_screen.dart';
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/pin_hit_layer.dart';
import 'package:tripin/ui/widgets/skeleton.dart' show WaitDots;

import '../support/app_harness.dart';
import '../support/w4_support.dart';

Future<PaperMapController> _openR3(WidgetTester tester) async {
  await openTripTab(tester, 'places');
  await tester.tap(find.bySemanticsLabel('여행 지도 크게 보기'));
  await settle(tester);
  // 지도의 '불러오는 중' 상자가 걷힐 때까지(덮여 있으면 손동작이 지도에 닿지 않음 — 바쁜 PC에서도 약 10초까지)
  final waiting = find.descendant(of: find.byType(TripMapScreen), matching: find.byType(WaitDots));
  for (var i = 0; i < 10; i++) {
    await w4Decode(tester);
    if (waiting.evaluate().isEmpty) break;
  }
  await settle(tester);
  expect(find.byType(TripMapScreen), findsOneWidget);
  expect(waiting, findsNothing);
  return tester.widget<PaperMap>(find.byType(PaperMap).last).controller!;
}

/// R3 지도에서 핀과 넉넉히 떨어진 빈 자리(전역 좌표)
Offset _blank(WidgetTester tester) {
  final f = find.byType(PinHitLayer).last;
  final layer = tester.widget<PinHitLayer>(f);
  final box = tester.getRect(f);
  for (var y = box.top + 60; y < box.bottom - 220; y += 23) {
    for (var x = 60.0; x < 330; x += 31) {
      final local = Offset(x, y) - box.topLeft;
      final clear = [for (var dy = -40.0; dy <= 40; dy += 20) for (var dx = -40.0; dx <= 40; dx += 20) local + Offset(dx, dy)]
          .every((q) => layer.markAt(q, box.size) == null);
      if (clear) return Offset(x, y);
    }
  }
  fail('빈 지도 자리를 못 찾음');
}

void main() {
  w4FakeTiles();

  testWidgets('R3: 빈 지도를 누르면 미리보기 카드가 닫힘', (tester) async {
    final ctl = await _openR3(tester);
    await tester.tapAt(ctl.pinPoint(7)! - const Offset(0, 24));
    await settle(tester);
    final card = find.descendant(of: find.byType(TripMapScreen), matching: find.text('아사쿠사 멘치'));
    expect(card, findsOneWidget);
    await tester.tapAt(_blank(tester));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(card, findsNothing);
    expect(find.byType(TripMapScreen), findsOneWidget, reason: '빈 곳 누름은 화면을 닫지 않음');
  });

  testWidgets('R3 가장자리: 띠 밖 가로 끌기·띠 안 세로 끌기는 지도, 띠(20) 안에서 시작한 오른쪽 끌기만 뒤로 가기', (tester) async {
    final ctl = await _openR3(tester);
    final c0 = ctl.center!;
    await tester.dragFrom(const Offset(100, 420), const Offset(160, 0));
    await settle(tester);
    expect(find.byType(TripMapScreen), findsOneWidget);
    expect(ctl.center!.longitude, lessThan(c0.longitude - 1e-4), reason: '띠 밖 가로 끌기는 지도(오른쪽으로 끌면 서쪽이 보임)');
    final c1 = ctl.center!;
    await tester.dragFrom(const Offset(8, 420), const Offset(0, -160));
    await settle(tester);
    expect(find.byType(TripMapScreen), findsOneWidget);
    expect(ctl.center!.latitude, lessThan(c1.latitude - 1e-4), reason: '띠 안이라도 세로 끌기는 지도');
    await tester.flingFrom(const Offset(6, 420), const Offset(300, 0), 1500);
    await settle(tester);
    expect(find.byType(TripMapScreen), findsNothing, reason: '띠 안에서 시작한 오른쪽 끌기는 뒤로 가기(iOS 표준)');
  });

  testWidgets('R3: [전체 보기]·저작권 표기는 [닫기] 줄에 맞춰 놓이고 겹치지 않음', (tester) async {
    await _openR3(tester);
    final close = tester.getRect(find.bySemanticsLabel('닫기').last);
    final fitAll = tester.getRect(find.byKey(kMapFitAllKey));
    final osm = tester.getRect(find.text('© OpenStreetMap').last);
    expect(fitAll.center.dy, closeTo(close.center.dy, 1), reason: '[전체 보기] 가운데 = [닫기] 가운데');
    expect(fitAll.left, greaterThan(close.right));
    expect(osm.right, lessThan(close.left));
    expect(osm.bottom, lessThanOrEqualTo(844 - 34), reason: '홈 표시줄 위');
  });
}
