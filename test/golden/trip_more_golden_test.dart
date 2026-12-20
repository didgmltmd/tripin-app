// 여행을 더 채우는 시트 골든(390×844 · 배율 3): 여행 정보(새 줄) · 여행 정보 수정 · 내 여행 취향 · 함께 가는 사람 조건 ·
// 경비 정산(지출 두 건 · 정산 줄) · 지출 넣기 · 묵을 동네 찾기 · 일정 탭 공휴일 줄.
// 오늘은 시험 시계(2026-12-08 12:00)로 고정.
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/more/money_sheet.dart';
import 'package:tripin/features/route/route_screen.dart';
import 'package:tripin/features/trip/more/more_sheets.dart';
import 'package:tripin/features/trip/more/share_sheet.dart';
import 'package:tripin/features/trip/more/split_sheets.dart';

import '../support/w3_harness.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, FakeApi api, {String query = '', ThemeMode mode = ThemeMode.light}) async {
  final app = await pumpW3App(tester, api: api, location: '/trips', themeMode: mode);
  await app.go('/trips/1$query');
  return app;
}

void main() {
  testWidgets('여행 정보 수정', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showTripEdit(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'more_trip_edit_light');
  });

  testWidgets('내 여행 취향', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showPrefsSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'more_prefs_light');
  });

  testWidgets('함께 가는 사람 조건(알레르기 고름 → 동의 줄)', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showConditionsSheet(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text('새우'));
    await settle(tester);
    await _shot(tester, 'more_conditions_light');
  });

  for (final dark in [false, true]) {
    testWidgets('경비 정산 ${dark ? 'dark' : 'light'}', (tester) async {
      final api = _api()
        ..expenses.addAll([
          {'id': 501, 'payerId': 1, 'payerName': '지우', 'amount': 3000, 'currency': 'JPY', 'amountKrw': 27300, 'category': 'food', 'memo': '이치란 라멘', 'spentOn': '2027-01-15', 'canEdit': true},
          {'id': 502, 'payerId': 2, 'payerName': '민준', 'amount': 12000, 'currency': 'KRW', 'amountKrw': 12000, 'category': 'transport', 'memo': null, 'spentOn': '2027-01-16', 'canEdit': false},
        ]);
      final app = await _trip(tester, api, mode: dark ? ThemeMode.dark : ThemeMode.light);
      unawaited(showMoneySheet(app.rootContext, 1));
      await settle(tester);
      await _shot(tester, 'more_money_${dark ? 'dark' : 'light'}');
    });
  }

  testWidgets('지출 넣기', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showAddExpense(app.rootContext, 1));
    await settle(tester);
    await tester.enterText(find.byType(EditableText).first, '12000');
    await tester.pump();
    await _shot(tester, 'more_add_expense_light');
  });

  testWidgets('묵을 동네 찾기', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showStayAreasSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'more_stay_areas_light');
  });

  testWidgets('일정 탭: 공휴일·혼잡 줄', (tester) async {
    final api = _api()
      ..calendar = {
        'holidays': [
          {'date': '2027-01-15', 'country': 'JP', 'name': 'x', 'nameKo': '성인의 날', 'kind': 'holiday'},
        ],
        'periods': <Object?>[],
      };
    await _trip(tester, api, query: '?tab=plan');
    await settle(tester);
    await _shot(tester, 'more_plan_calendar_light');
  });

  testWidgets('따로 다니는 시간(제안 + 만든 시간)', (tester) async {
    final api = _api()
      ..splitSuggestions = [
        {'kind': 'early_arrival', 'date': '2027-01-15', 'start': '12:30', 'end': '16:00', 'groups': [[1], [2, 3]], 'meet': {'name': '시부야역', 'lat': 35.658, 'lng': 139.7016, 'tripPlaceId': null}, 'reasonText': '지우님이 먼저 도착해요'},
      ]
      ..splits.add({
        'id': 801, 'date': '2027-01-16', 'start': '13:00', 'end': '17:00',
        'meet': {'name': '츠타야 시부야', 'lat': 35.66, 'lng': 139.7, 'tripPlaceId': 7},
        'groups': [
          {'no': 1, 'members': [{'id': 1, 'nickname': '지우'}, {'id': 3, 'nickname': '서연'}], 'pins': <Object?>[]},
          {'no': 2, 'members': [{'id': 2, 'nickname': '민준'}], 'pins': <Object?>[]},
        ],
        'source': 'user', 'createdBy': '지우', 'stale': false, 'staleReason': null,
      });
    final app = await _trip(tester, api);
    unawaited(showSplitsSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'more_splits_light');
  });

  testWidgets('따로 다니는 시간 만들기', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showAddSplit(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'more_add_split_light');
  });

  testWidgets('동선 공유(공유한 뒤 · 방장)', (tester) async {
    final api = _api()
      ..share = {
        'slug': 'trip1slug', 'url': 'https://tripin.example/r/trip1slug', 'visibility': 'link', 'wantsPublic': true,
        'consents': {'pending': 1, 'agreed': 1, 'declined': 0}, 'myConsent': null, 'cloneCount': null,
      };
    final app = await _trip(tester, api);
    unawaited(showShareSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'more_share_light');
  });

  testWidgets('공유 동선 화면', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.push(sharedRoutePath('abcd1234'));
    await settle(tester);
    await _shot(tester, 'more_route_light');
  });
}
