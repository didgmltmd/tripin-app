// 항공편·숙소 골든(390×844 · 배율 3): 모아 보기(라이트·다크) · 가는 편 넣기 · 숙소 추가(날짜 정하기) ·
// 예약 확인 글(붙여 넣은 뒤 · 읽는 중 · 찾은 줄) · 일정 탭의 하루 창 한 줄.
// 오늘은 시험 시계(2026-12-08 12:00)로 고정.
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/trip/facts/booking_sheet.dart';
import 'package:tripin/features/trip/facts/facts_sheets.dart';
import 'package:tripin/platform/share.dart';

import '../support/w3_harness.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

const _mail = '[아시아나항공] 예약이 확정되었습니다.\n예약번호 ABC123\n가는 편 OZ102 1월 15일(금) 서울/인천 09:00 → 도쿄/나리타 11:20\n'
    '오는 편 OZ101 1월 18일(월) 도쿄/나리타 13:20 → 서울/인천 16:00\n\n[호텔 그레이서리 신주쿠] 체크인 1월 15일 · 체크아웃 1월 18일 · 3박';

void main() {
  tearDown(() => debugPasteText = null);

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('항공편·숙소 모아 보기 $tag', (tester) async {
      final app = await pumpW3App(tester, api: _api(), location: '/trips', themeMode: dark ? ThemeMode.dark : ThemeMode.light);
      await app.go('/trips/1');
      unawaited(showTripFacts(app.rootContext, 1));
      await settle(tester);
      await _shot(tester, 'facts_hub_$tag');
    });
  }

  testWidgets('가는 편 넣기(넣어 둔 편 고치기)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.go('/trips/1');
    unawaited(showFlightSheet(app.rootContext, 1, FlightDir.arrive));
    await settle(tester);
    await _shot(tester, 'facts_flight_light');
  });

  testWidgets('숙소 추가(날짜 정하기)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.go('/trips/1');
    unawaited(showStaySheet(app.rootContext, 1));
    await settle(tester);
    await tester.enterText(find.byType(EditableText).first, '호텔 그레이서리 신주쿠');
    await tester.pump();
    await tester.tap(find.text('날짜 정하기'));
    await settle(tester);
    await _shot(tester, 'facts_stay_light');
  });

  testWidgets('예약 확인 글: 붙여 넣은 뒤 · 읽는 중 · 찾은 줄', (tester) async {
    final api = _api();
    api.serverTrip(1)['flights'] = <Object?>[];
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go('/trips/1');
    debugPasteText = () async => _mail;
    unawaited(showBookingSheet(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text('붙여넣기'));
    await settle(tester);
    await _shot(tester, 'facts_booking_paste_light');

    await tester.tap(find.text('읽기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(kBookingPoll);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(kBookingPoll);
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 'facts_booking_reading_light');

    await tester.pump(kBookingPoll);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(kBookingPoll);
    await settle(tester);
    await _shot(tester, 'facts_booking_result_light');
  });

  testWidgets('장소 탭: 내 저장에서 골랐어요 줄(아직 아무것도 안 담은 여행)', (tester) async {
    final api = _api()..suggestOn = true;
    api.serverTrip(1)['places'] = <Object?>[];
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go('/trips/1');
    await settle(tester);
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -420));
    await settle(tester);
    await _shot(tester, 'facts_suggest_light');
  });

  testWidgets('일정 탭: 도착일의 하루 창 한 줄', (tester) async {
    final api = _api();
    final days = (api.serverPlan(1)['days']! as List).cast<Map<String, Object?>>();
    days[0]['window'] = {'start': '14:20', 'end': '22:00', 'tags': ['arrive'], 'reason': '12:30 나리타 도착 뒤 14:20부터'};
    for (var i = 1; i < days.length; i++) {
      days[i]['window'] = {'start': '10:00', 'end': '22:00', 'tags': <Object?>[], 'reason': null};
    }
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go('/trips/1?tab=plan');
    await settle(tester);
    await _shot(tester, 'facts_plan_window_light');
  });
}
