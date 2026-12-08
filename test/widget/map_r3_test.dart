// R3 여행 지도 손동작(로드맵 2026-12-08 부록 A ④, 1단계 지도):
// - 빈 지도를 누르면 고른 핀이 풀리고 미리보기 카드가 닫힘(MapOptions.onTap)
// - 왼쪽 가장자리(20) 뒤로 가기(CupertinoPageRoute)와 지도 끌기: 띠 밖 가로 끌기·띠 안 세로 끌기는 지도,
//   띠 안에서 시작한 오른쪽 끌기만 뒤로 가기(iOS 표준). 지도 끌기가 막히는 자리는 그 20pt 띠의 가로 끌기뿐.
// - [전체 보기]·저작권 표기는 바닥 [닫기] 알약 줄에 맞춰 놓이고 [닫기]와 겹치지 않음(틈 8) — 390×844·SE 375×667,
//   글자 1.0·1.15·1.3·굵은 글씨. 옆에 들어가지 않으면 글자만 줄이고(12pt까지) 그래도 안 되면 [닫기] 줄 위로, 카드는 그 위.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/copy.dart' show kMapFitAllLabel;
import 'package:tripin/features/trip/trip_map_screen.dart';
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/pin_hit_layer.dart';
import 'package:tripin/ui/widgets/pressable.dart';
import 'package:tripin/ui/widgets/skeleton.dart' show WaitDots;

import '../support/app_harness.dart';
import '../support/w4_support.dart';

Future<PaperMapController> _openR3(WidgetTester tester, {Size size = kPhoneSize, EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34)}) async {
  await openTripTab(tester, 'places', size: size, padding: padding);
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

  // 명세 §기기: 가장 작은 지원 기기 SE 2·3세대(375×667, 위 안전 영역 20, 아래 0). 글자 배율 1.15·1.3, 굵은 글씨(글자가 넓어짐).
  const devices = [
    ('390×844', kPhoneSize, EdgeInsets.only(top: 47, bottom: 34)),
    ('SE 375×667', Size(375, 667), EdgeInsets.only(top: 20)),
  ];
  for (final (name, size, pad) in devices) {
    for (final (scale, bold) in [(1.0, false), (1.15, false), (1.3, false), (1.0, true)]) {
      testWidgets('R3 $name · 글자 $scale${bold ? ' · 굵은 글씨' : ''}: [전체 보기]·저작권 표기가 [닫기]와 겹치지 않음(틈 8) · 글자 12pt 이상 · 카드가 가리지 않음',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        if (bold) {
          tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(boldText: true);
          addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        }
        final ctl = await _openR3(tester, size: size, padding: pad);
        final close = tester.getRect(find.bySemanticsLabel('닫기').last);
        // [전체 보기]는 보이지 않을 때도 자리는 그대로(누름 자리 44 = 보이는 알약 36 + 위아래 4)
        final hit = tester.getRect(find.byKey(kMapFitAllKey).last);
        final fitAll = Rect.fromLTRB(hit.left, hit.top + 4, hit.right, hit.bottom - 4);
        final osm = tester.getRect(find.byKey(kMapAttributionKey).last);
        expect(fitAll.center.dy, closeTo(close.center.dy, 1), reason: '[전체 보기] 가운데 = [닫기] 가운데');
        expect(fitAll.left, greaterThanOrEqualTo(close.right + 8 - 0.01), reason: '[전체 보기]는 [닫기] 오른쪽 8 밖');
        expect(fitAll.right, lessThanOrEqualTo(size.width - 16 + 0.01));
        final sameRow = osm.bottom > close.top && osm.top < close.bottom;
        if (sameRow) {
          expect(osm.right, lessThanOrEqualTo(close.left - 8 + 0.01), reason: '저작권 표기는 [닫기] 왼쪽 8 밖');
        } else {
          expect(osm.bottom, lessThanOrEqualTo(close.top - 8 + 0.01), reason: '옆에 들어가지 않으면 [닫기] 줄 위로');
        }
        expect(osm.left, 16, reason: '왼쪽 16(미리보기 카드 옆 여백과 같음)');
        expect(osm.bottom, lessThanOrEqualTo(size.height - pad.bottom), reason: '홈 표시줄 위');
        // 줄인 글자도 12pt 이상(§3.3): 그린 크기 ÷ 배치 크기 = 줄인 배율
        double shown(String s, double maxScale) {
          final f = find.text(s).last;
          return 13 * math.min(scale, maxScale) * tester.getRect(f).width / tester.getSize(f).width;
        }

        expect(shown('© OpenStreetMap', 1.15), greaterThanOrEqualTo(12 - 0.01));
        expect(shown(kMapFitAllLabel, 1.3), greaterThanOrEqualTo(12 - 0.01));
        expect(tester.takeException(), isNull, reason: '넘침 없음');
        // 핀을 누르면 뜨는 미리보기 카드는 조작 요소를 가리지 않는다(아래 끝 ≤ 조작 요소 위 − 8)
        await tester.tapAt(ctl.pinPoint(7)! - const Offset(0, 24));
        await settle(tester);
        final card = find.ancestor(of: find.descendant(of: find.byType(TripMapScreen), matching: find.text('아사쿠사 멘치')), matching: find.byType(Pressable)).first;
        expect(tester.getRect(card).bottom, lessThanOrEqualTo(math.min(osm.top, fitAll.top) - 8 + 0.01));
        expect(tester.getRect(card).bottom, lessThanOrEqualTo(size.height - pad.bottom - 80 + 0.01), reason: '카드 자리는 명세(아래 안전 영역 + 80)보다 낮아지지 않음');
      });
    }
  }
}
