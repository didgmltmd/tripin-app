// 여행을 더 채우는 시트(lib/features/trip/more): 여행 정보 시트의 줄 · 여행 정보 수정(방장) · 내 여행 취향 · 함께 가는 사람 조건 ·
// 경비 정산(지출 넣기 · 정산 · 지우기) · 묵을 동네 찾기 · 일정 탭의 공휴일·혼잡 줄.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/more/money_sheet.dart';
import 'package:tripin/features/trip/more/more_sheets.dart';
import 'package:tripin/features/trip/tabs/plan_parts.dart' show DayCalendarLine;
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/chips.dart';

import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, {FakeApi? api, String query = ''}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips');
  await app.go('/trips/1$query');
  return app;
}

List<FakeCall> _writes(FakeApi api) => [for (final c in api.calls) if (c.method != 'GET') c];

/// 쓰기 버튼을 누른 뒤: 응답을 받고 시트가 닫힐 만큼만(토스트 2.2초가 지나기 전)
Future<void> _wrote(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

TChip _chip(WidgetTester tester, String label) => tester.widget<TChip>(find.widgetWithText(TChip, label));

void main() {
  tearDown(debugResetTripMenu);

  testWidgets('여행 정보 시트: 방장이면 여행 정보 수정 + 항공편·숙소 · 취향 · 조건 · 묵을 동네 줄', (tester) async {
    final app = await _trip(tester);
    unawaited(showTripInfo(app.rootContext, 1));
    await settle(tester);
    for (final l in [kTripEditTitle, '항공편·숙소', kPrefsTitle, kConditionsTitle, kStayAreasTitle]) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
    expect(find.text('준비 중'), findsNothing);
  });

  testWidgets('여행 정보 시트: 방장이 아니면 여행 정보 수정이 없음', (tester) async {
    final api = _api();
    (api.serverTrip(1)['trip']! as Map)['isOwner'] = false;
    final app = await _trip(tester, api: api);
    unawaited(showTripInfo(app.rootContext, 1));
    await settle(tester);
    expect(find.text(kTripEditTitle), findsNothing);
    expect(find.text(kPrefsTitle), findsOneWidget);
  });

  testWidgets('여행 정보 수정: 바꾼 값만 PATCH · 날짜 미정이면 null · 바뀐 것이 없으면 저장 꺼짐', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showTripEdit(app.rootContext, 1));
    await settle(tester);
    expect(find.text('가는 날'), findsOneWidget);
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    expect(_writes(api), isEmpty, reason: '바뀐 것이 없으면 보내지 않는다');

    await tester.enterText(find.byType(EditableText), '도쿄 먹방 여행');
    await tester.pump();
    await tester.tap(find.text('알차게'));
    await tester.pump();
    await tester.tap(find.text('날짜 미정'));
    await settle(tester);
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    final patch = _writes(api).single;
    expect(patch.toString(), startsWith('PATCH /trips/1'));
    expect(patch.body, {'title': '도쿄 먹방 여행', 'startDate': null, 'endDate': null, 'pace': 'packed'});
    expect(find.text('여행 정보를 고쳤어요'), findsOneWidget);
    await settle(tester);
    final t = app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!.trip;
    expect(t.title, '도쿄 먹방 여행');
    expect(t.startDate, isNull);
  });

  testWidgets('내 여행 취향: 서버 문항·선택지 · 지금 답이 골라져 있음 · 바꾼 것만 PUT(내 취향에도)', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showPrefsSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('하루를 몇 시쯤 시작할까요?'), findsOneWidget);
    expect(_chip(tester, '보통 · 10:00부터').selected, isTrue);
    expect(_chip(tester, '먹으러 가는 여행').selected, isTrue);
    await tester.tap(find.text('일찍 · 8:30부터'));
    await tester.pump();
    await tester.tap(find.text('먹으러 가는 여행'));
    await tester.pump();
    expect(_chip(tester, '먹으러 가는 여행').selected, isFalse, reason: '고른 칩을 다시 누르면 비움');
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    final put = _writes(api).single;
    expect(put.path, '/trips/1/prefs/me');
    expect(put.body, {'answers': {'dayStart': 'early', 'food': null}, 'saveToProfile': true});
    expect(find.text('취향을 저장했어요'), findsOneWidget);
  });

  testWidgets('함께 가는 사람 조건: 요약 · 알레르기를 고르면 동의 줄 · 동의 전에는 저장 꺼짐 · PUT 본문', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showConditionsSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('3명 중 1명이 답했어요 · 하루 8km까지 · 알레르기 1명'), findsOneWidget);
    expect(find.text(kConditionsConsent), findsNothing);
    expect(find.text('지우기'), findsNothing, reason: '답이 없으면 지우기 없음');

    await tester.tap(find.text('새우'));
    await settle(tester);
    expect(find.text(kConditionsConsent), findsOneWidget);
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    expect(_writes(api), isEmpty, reason: '동의 전에는 보내지 않는다');

    await tester.ensureVisible(find.text('5km까지'));
    await settle(tester);
    await tester.tap(find.text('5km까지'));
    await tester.pump();
    await tester.tap(find.text(kConditionsConsent));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    final put = _writes(api).single;
    expect(put.path, '/trips/1/conditions/me');
    expect(put.body, {'diet': [], 'allergies': ['shrimp'], 'walkLimitKm': 5, 'esim': 'unknown', 'shareNames': false, 'consent': true});
    expect(find.text('조건을 저장했어요'), findsOneWidget);
  });

  testWidgets('함께 가는 사람 조건: 넣어 둔 답으로 시작 · 지우기 = DELETE', (tester) async {
    final api = _api()..myConditions = {'diet': ['no_pork'], 'allergies': <Object?>[], 'walkLimitKm': 12, 'esim': 'no', 'shareNames': true};
    final app = await _trip(tester, api: api);
    unawaited(showConditionsSheet(app.rootContext, 1));
    await settle(tester);
    expect(_chip(tester, '돼지고기 안 먹어요').selected, isTrue);
    expect(_chip(tester, '12km까지').selected, isTrue);
    expect(_chip(tester, '아직 없어요').selected, isTrue);
    await tester.tap(find.text('지우기'));
    await _wrote(tester);
    expect(_writes(api).single.toString(), startsWith('DELETE /trips/1/conditions/me'));
    expect(find.text('내 조건을 지웠어요'), findsOneWidget);
  });

  testWidgets('경비 정산: 여행 메뉴에서 열림 · 빈 상태 · 지출 넣기(엔) → 목록·합계·정산 줄 · 보냈어요 · 지우기', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    (api.serverTrip(1)['trip']! as Map)['currency'] = 'JPY';
    await app.container.read(tripProvider(1).notifier).refresh();
    unawaited(showTripMenu(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text(kMoneyTitle));
    await settle(tester);
    expect(find.text('지금까지 쓴 돈'), findsOneWidget);
    expect(find.text('0원'), findsOneWidget);
    expect(find.text('1인 예상 427,700원 · 4일'), findsOneWidget);
    expect(find.text('정산할 돈이 없어요'), findsOneWidget);

    await tester.tap(find.text('지출 넣기'));
    await settle(tester);
    expect(_chip(tester, 'JPY').selected, isTrue, reason: '여행지 통화가 먼저');
    await tester.enterText(find.byType(EditableText).first, '3,000');
    await tester.pump();
    expect(find.text('¥3,000'), findsOneWidget, reason: '도움 줄에 읽은 금액');
    await tester.tap(find.widgetWithText(TChip, '식비'));
    await tester.enterText(find.byType(EditableText).last, '이치란');
    await tester.pump();
    await tester.tap(find.text('넣기'));
    await _wrote(tester);
    final post = _writes(api).single;
    expect(post.path, '/trips/1/expenses');
    expect(post.body, {'amount': 3000, 'currency': 'JPY', 'payerId': 1, 'category': 'food', 'memo': '이치란'});
    await settle(tester);

    expect(find.text('이치란'), findsOneWidget);
    expect(find.text('¥3,000'), findsOneWidget);
    expect(find.text('27,300원'), findsWidgets);
    expect(find.text('민준 → 지우'), findsOneWidget);
    expect(find.text('서연 → 지우'), findsOneWidget);

    api.calls.clear();
    await tester.tap(find.text('보냈어요').first);
    await _wrote(tester);
    expect(_writes(api).single.body, {'fromUserId': 2, 'toUserId': 1, 'amount': 9100});
    await settle(tester);
    expect(find.text('민준 → 지우'), findsNothing);

    api.calls.clear();
    await tester.tap(find.text('이치란'));
    await settle(tester);
    expect(find.text('이 지출을 지울까요?'), findsOneWidget);
    await tester.tap(find.text('지우기'));
    await settle(tester);
    expect(_writes(api).single.toString(), startsWith('DELETE /trips/1/expenses/'));
  });

  testWidgets('지출 넣기: 금액이 틀리면 넣기 꺼짐 + 입력칸 안내 · 원 여행이면 통화 칩 없음', (tester) async {
    final app = await _trip(tester);
    unawaited(showAddExpense(app.rootContext, 1));
    await settle(tester);
    expect(find.widgetWithText(TChip, 'KRW'), findsNothing);
    expect(find.widgetWithText(TChip, '원'), findsNothing, reason: '통화가 하나면 고르지 않는다');
    await tester.enterText(find.byType(EditableText).first, '12.5');
    await tester.pump();
    expect(find.text('숫자만 넣어 주세요'), findsOneWidget);
    expect(find.text('함께 가는 3명이 똑같이 나눠요.'), findsOneWidget);
  });

  testWidgets('묵을 동네: 순서 · 이유 · 평균 분 · 링크 · 모자라면 안내', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showStayAreasSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('시부야'), findsOneWidget);
    expect(find.text('평균 18분 · 7/8곳이 30분 안'), findsOneWidget);
    expect(find.text('시부야 숙소 지도에서 보기'), findsOneWidget);
    expect(find.text('신주쿠'), findsOneWidget);
    Navigator.of(app.rootContext, rootNavigator: true).popUntil((r) => r is! PopupRoute);
    await settle(tester);

    api.stayAreas = {'status': 'not_enough', 'need': 3, 'areas': <Object?>[], 'cityLinks': <Object?>[], 'disclosure': null};
    app.container.invalidate(stayAreasProvider(1));
    unawaited(showStayAreasSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('위치를 아는 장소가 3곳 이상 담기면 동네를 골라 드려요'), findsOneWidget);
    expect(find.byType(AppSheetBody), findsOneWidget);
  });

  testWidgets('일정 탭: 공휴일·혼잡이 있으면 날마다 같은 높이의 줄 · 없는 날은 빈 줄', (tester) async {
    final api = _api()
      ..calendar = {
        'holidays': [
          {'date': '2027-01-15', 'country': 'JP', 'name': 'x', 'nameKo': '테스트 공휴일', 'kind': 'holiday'},
        ],
        'periods': <Object?>[],
      };
    await _trip(tester, api: api, query: '?tab=plan');
    await settle(tester);
    expect(find.descendant(of: find.byType(DayCalendarLine), matching: find.text('일본 공휴일 테스트 공휴일')), findsOneWidget);
    final h = tester.getSize(find.byType(DayCalendarLine)).height;
    await tester.tap(find.textContaining('2일차').first);
    await settle(tester);
    expect(find.byType(DayCalendarLine), findsOneWidget);
    expect(find.text('일본 공휴일 테스트 공휴일'), findsNothing);
    expect(tester.getSize(find.byType(DayCalendarLine)).height, h);
  });

  testWidgets('일정 탭: 공휴일·혼잡이 없으면 줄 없음', (tester) async {
    await _trip(tester, query: '?tab=plan');
    await settle(tester);
    expect(find.byType(DayCalendarLine), findsNothing);
  });
}
