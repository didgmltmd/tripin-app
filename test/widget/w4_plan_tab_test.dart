// T4b 일정 탭(W4): 배치·높이 고정 · SM12 시간축(경로 비율에 맞춰 번호 핀이 떨어짐) · 동선 따라 넘기기 열기 · 다시 계산(즉시·3초 디바운스)
// · 상태(불러오는 중·빈·오류) · 글자 2.0 · 다크·줄이기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/tabs/plan_parts.dart';
import 'package:tripin/features/trip/trip_contexts.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/fly_pin.dart' show PinHolds;
import 'package:tripin/ui/widgets/rows.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

int _planGets(AppHarness app) => app.api.calls.where((c) => c.method == 'GET' && c.path == '/trips/1/plan').length;

void main() {
  w4NoTiles();

  testWidgets('내용: 머리 줄 · 일차 칩 4 · 그날 지도 260 · 합계 · 정류장 · 지도 앱 버튼 · 준비 중 줄 없음(여행 중 모드는 실제 기능)', (tester) async {
    await openTripTab(tester, 'plan');
    expect(find.text('적당히 · 하루 4곳'), findsOneWidget);
    for (var i = 1; i <= 4; i++) {
      expect(find.text('$i일차'), findsOneWidget);
    }
    expect(find.text('1/15 (금)'), findsOneWidget);
    expect(tester.getSize(find.byType(PlanDayMap)).height, 260);
    expect(tester.getSize(find.byType(PlanHead)).height, 44);
    expect(tester.getSize(find.byType(DayChips)).height, 52);
    expect(find.text('이동 약 3km'), findsOneWidget);
    expect(find.text('규카츠 모토무라 시부야점'), findsOneWidget);
    expect(find.text('11:00 – 12:15'), findsOneWidget);
    expect(find.text('숙소에서 출발 · 걸어서 3분 · 0.2km', findRichText: true), findsOneWidget);
    expect(find.text('이 날 경로를 지도 앱에서 열기'), findsOneWidget);
    expect(find.byType(SoonRow), findsNothing);
    expect(find.bySemanticsLabel('길찾기'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SM12: 일차 칩 → selection 한 번 · 번호 핀이 경로 비율 순서로 떨어짐(700ms 안) · 머리·칩·지도 y 불변', (tester) async {
    await openTripTab(tester, 'plan');
    final rec = recordHaptics(tester);
    final headY = tester.getRect(find.byType(PlanHead)).top;
    final mapRect = tester.getRect(find.byType(PlanDayMap));
    await tester.tap(find.text('2일차'));
    await tester.pump();
    expect(rec, [Haptic.selection]);
    // 2일차 = 긴자 이토야(8) → 츠키지(9). 그리기 시작 전(첫 그림)부터 번호 핀은 숨김
    expect(PinHolds.instance.isHeld(8), isTrue);
    expect(PinHolds.instance.isHeld(9), isTrue);
    int? t8, t9;
    for (var ms = 0; ms <= 900; ms += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      if (t8 == null && !PinHolds.instance.isHeld(8)) t8 = ms;
      if (t9 == null && !PinHolds.instance.isHeld(9)) t9 = ms;
    }
    expect(t8, isNotNull);
    expect(t9, isNotNull);
    expect(t8! < t9!, isTrue, reason: '경로를 따라 1번 → 2번');
    expect(t8, greaterThan(200), reason: '숙소에서 1번까지가 경로의 대부분(6km / 6.8km)');
    expect(t9, lessThanOrEqualTo(740));
    await settle(tester);
    expect(tester.getRect(find.byType(PlanHead)).top, headY);
    expect(tester.getRect(find.byType(PlanDayMap)), mapRect);
    expect(find.text('긴자 이토야'), findsOneWidget);
    expect(find.text('이동 약 6.8km'), findsOneWidget);
    expect(rec, [Haptic.selection]);
  });

  testWidgets('SM12 움직임 줄이기: 핀을 숨기지 않고 끝 모습', (tester) async {
    w4Access(tester, reduceMotion: true);
    await openTripTab(tester, 'plan');
    await tester.tap(find.text('3일차'));
    await tester.pump();
    expect(PinHolds.instance.isHeld(4), isFalse);
    expect(PinHolds.instance.isHeld(5), isFalse);
    // 누름 반응·지도 맞춤이 끝나는 몇 프레임 뒤에는 움직임 없음(경로 그리기·핀 떨어짐·줄 올라옴이 없음)
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text('후운지'), findsOneWidget);
  });

  testWidgets('정류장 누름 → route 맥락 몰입 보기(그 정류장부터, 위 줄 \'1일차 · 2 / 3\')', (tester) async {
    await openTripTab(tester, 'plan');
    await w4Show(tester, find.text('후글렌 도쿄'));
    await tester.tap(find.text('후글렌 도쿄'));
    await settle(tester);
    final v = tester.widget<ViewerScreen>(find.byType(ViewerScreen));
    expect(v.ctx, isA<RouteViewerContext>());
    expect(v.initialIndex, 1);
    expect(find.text('1일차 · 2 / 3'), findsOneWidget);
    expect(find.descendant(of: find.byType(ViewerScreen), matching: find.bySemanticsLabel('대중교통 17분 · 1.4km')), findsOneWidget);
  });

  testWidgets('다시 계산: 투표 합계만 바뀜 → 3초 디바운스 동안 \'동선을 다시 짜는 중이에요\' + 흐름 줄 → 다시 받음', (tester) async {
    final app = await openTripTab(tester, 'plan');
    final places = (app.api.serverTrip(1)['places']! as List).cast<Map<String, Object?>>();
    places.firstWhere((p) => p['tripPlaceId'] == 7)['votes'] = {'like': 3, 'dislike': 0, 'must': 3};
    final before = _planGets(app);
    await tester.pump(const Duration(seconds: 5)); // 여행 폴링
    await tester.pump();
    await tester.pump();
    expect(find.text('동선을 다시 짜는 중이에요'), findsOneWidget);
    expect(find.byType(FlowBar), findsOneWidget);
    expect(_planGets(app), before);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(_planGets(app), before + 1);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('동선을 다시 짜는 중이에요'), findsNothing);
    expect(find.byType(FlowBar), findsNothing);
    // 머리 줄 높이 그대로
    expect(tester.getSize(find.byType(PlanHead)).height, 44);
  });

  testWidgets('다시 계산: 장소 서명이 바뀜(장소 빠짐) → 즉시 다시 받음', (tester) async {
    final app = await openTripTab(tester, 'plan');
    (app.api.serverTrip(1)['places']! as List).removeWhere((p) => (p as Map)['tripPlaceId'] == 6);
    final before = _planGets(app);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(_planGets(app), before + 1);
  });

  testWidgets('빈 상태: \'장소를 담으면 하루 동선을 짜 드려요\' + [장소 담기]', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['places']! as List).clear();
    await openTripTab(tester, 'plan', api: api);
    expect(find.text('장소를 담으면 하루 동선을 짜 드려요'), findsOneWidget);
    expect(find.text('장소 담기'), findsOneWidget);
  });

  testWidgets('오류: \'동선을 짜지 못했어요\' + [다시 시도] → 다시 받으면 내용', (tester) async {
    final api = FakeApi.fromFixtures();
    // GET은 서버 오류에 한 번 더 보내므로(ApiClient) 두 번 실패시킨다
    api.failNext('GET', '/trips/1/plan', status: 500);
    api.failNext('GET', '/trips/1/plan', status: 500);
    await openTripTab(tester, 'plan', api: api);
    expect(find.text('동선을 짜지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await settle(tester);
    expect(find.text('규카츠 모토무라 시부야점'), findsOneWidget);
  });

  testWidgets('처음 계산: 200ms 뒤 스켈레톤(지도 자리 RouteLoader \'동선을 짜고 있어요\')', (tester) async {
    final api = FakeApi.fromFixtures();
    final gate = Completer<void>();
    final app = await pumpApp(tester, api: api);
    api.gate = (m, p) => p == '/trips/1/plan' ? gate.future : Future.value();
    app.router.go('/trips/1?tab=plan');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(PlanSkeleton), findsOneWidget);
    expect(find.bySemanticsLabel('동선을 짜고 있어요'), findsOneWidget);
    gate.complete();
    await settle(tester);
    expect(find.byType(PlanSkeleton), findsNothing);
  });

  testWidgets('글자 배율 2.0: 넘침 0, 칩·머리는 아래로만 늘어남', (tester) async {
    w4Access(tester, textScale: 2);
    await openTripTab(tester, 'plan');
    expect(w4TakeAll(tester), isNull);
    expect(tester.getSize(find.byType(DayChips)).height, greaterThanOrEqualTo(52));
    expect(tester.getSize(find.byType(PlanHead)).height, greaterThanOrEqualTo(44));
  });

  testWidgets('다크 + 움직임 줄이기: 예외 0, 진행 중 애니메이션 0', (tester) async {
    w4Access(tester, reduceMotion: true);
    await openTripTab(tester, 'plan', themeMode: ThemeMode.dark);
    await tester.pump();
    expect(w4TakeAll(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
