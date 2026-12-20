// 항공편·숙소 시트(lib/features/trip/facts): 모아 보기 · 편 넣기·지우기 · 숙소 넣기·고치기·지우기 · 예약 확인 글 읽기 · 일정 탭 연결.
// - 모아 보기: 붙여넣기 카드 → 내 항공편 두 줄(넣어 둔 값 한 줄) → 함께 가는 사람 → 숙소 줄 + [숙소 추가] → 안내
// - 편 넣기: 공항 칩(이 도시 공항이 앞, 한국 공항 없음) + 시각 바퀴 + 편명. 편명 꼴이 틀리면 저장하지 않고 입력칸 오류
// - 예약 글: 붙여넣기 → 단계 네 줄 → 찾은 줄 고르기 → 'n개 넣기' → 항공편 PUT·숙소 POST → 토스트
// - 일정 탭: 항공편이 하나도 없으면 머리 줄이 권유 문구(누르면 이 시트), 하루 창이 있으면 날마다 한 줄
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/facts/booking_sheet.dart';
import 'package:tripin/features/trip/facts/facts_logic.dart';
import 'package:tripin/features/trip/facts/facts_sheets.dart';
import 'package:tripin/features/trip/tabs/plan_parts.dart' show DayWindowLine, PlanHead;
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/platform/share.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/chips.dart';
import 'package:tripin/ui/widgets/date_wheel.dart';

import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, {FakeApi? api, String query = ''}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips');
  await app.go('/trips/1$query');
  return app;
}

TripDetail _detail(AppHarness app) => app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!;

List<FakeCall> _writes(FakeApi api) => [for (final c in api.calls) if (c.method != 'GET') c];

/// 쓰기 버튼을 누른 뒤: 응답을 받고 시트가 닫힐 만큼만 넘긴다(토스트 2.2초가 지나기 전 — 여행 화면의 배경 루프 때문에 settle은 3초를 다 쓴다).
Future<void> _wrote(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  tearDown(() {
    debugPasteText = null;
    debugResetTripMenu();
  });

  testWidgets('모아 보기: 붙여넣기 카드 · 내 항공편 두 줄 · 함께 가는 사람 · 숙소 · 안내', (tester) async {
    final app = await _trip(tester);
    unawaited(showTripFacts(app.rootContext, 1));
    await settle(tester);
    final sheet = find.byType(AppSheetBody);
    Finder inSheet(String text) => find.descendant(of: sheet, matching: find.text(text));

    expect(inSheet('항공편·숙소'), findsOneWidget);
    expect(inSheet('예약 확인 글 붙여넣기'), findsOneWidget);
    expect(inSheet('내 항공편'), findsOneWidget);
    expect(inSheet('가는 편'), findsOneWidget);
    expect(inSheet('1월 15일 (금) 12:30 나리타 도착 · KE703'), findsOneWidget);
    expect(inSheet('1월 18일 (월) 17:10 나리타 출발 · KE704'), findsOneWidget);
    expect(inSheet('함께 가는 사람'), findsOneWidget);
    expect(inSheet('민준 · 가는 편'), findsOneWidget);
    expect(inSheet('1월 15일 (금) 16:05 하네다 도착'), findsOneWidget);
    expect(inSheet('시부야 스트림 엑셀 호텔 도큐'), findsOneWidget);
    expect(inSheet('여행 내내'), findsOneWidget);
    expect(inSheet('숙소 추가'), findsOneWidget);
    expect(inSheet(kFactsFootnote), findsOneWidget);
  });

  testWidgets('항공편이 없는 여행: 두 줄 모두 넣지 않았어요 · 함께 가는 사람 묶음 없음', (tester) async {
    final api = _api();
    api.serverTrip(1)['flights'] = <Object?>[];
    final app = await _trip(tester, api: api);
    unawaited(showTripFacts(app.rootContext, 1));
    await settle(tester);
    expect(find.text(kFlightNone), findsNWidgets(2));
    expect(find.text('함께 가는 사람'), findsNothing);
  });

  testWidgets('가는 편 넣기: 공항 칩(도쿄 공항이 앞, 한국 공항 없음) · 처음 시각 = 가는 날 정오 · 저장하면 PUT + 캐시 반영 + 토스트', (tester) async {
    final api = _api();
    api.serverTrip(1)['flights'] = <Object?>[];
    final app = await _trip(tester, api: api);
    unawaited(showFlightSheet(app.rootContext, 1, FlightDir.arrive));
    await settle(tester);

    expect(find.text('여행지 공항에 도착하는 시각을 알려 주세요.'), findsOneWidget);
    final chips = [for (final c in tester.widgetList<TChip>(find.byType(TChip))) c.label];
    expect(chips.take(2), ['나리타', '하네다']);
    expect(chips, isNot(contains('인천')));
    expect(tester.widget<DateWheel>(find.byType(DateWheel)).initial, DateTime(2027, 1, 15, 12));
    expect(find.text('지우기'), findsNothing, reason: '넣어 둔 편이 없으면 지우기 없음');

    await tester.tap(find.text('하네다'));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'ke 703');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await _wrote(tester);

    final put = _writes(api).single;
    expect(put.method, 'PUT');
    expect(put.path, '/trips/1/flights/me/arrive');
    expect(put.body, {'flightNo': 'KE703', 'depAirport': null, 'depLocal': null, 'arrAirport': 'HND', 'arrLocal': '2027-01-15T12:00'});
    expect(find.text('가는 편을 넣었어요'), findsOneWidget);
    expect(find.byType(DateWheel), findsNothing, reason: '저장하면 시트가 닫힌다');
    final mine = _detail(app).flights.single;
    expect(mine.arrAirport, 'HND');
    expect(mine.arrLocal, '2027-01-15T12:00');
  });

  testWidgets('편명 꼴이 틀리면 저장하지 않고 입력칸 오류 · 고치면 오류가 사라짐', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showFlightSheet(app.rootContext, 1, FlightDir.depart));
    await settle(tester);
    expect(tester.widget<DateWheel>(find.byType(DateWheel)).initial, DateTime(2027, 1, 18, 17, 10), reason: '넣어 둔 시각에서 시작');
    await tester.enterText(find.byType(EditableText), '대한항공');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(find.text('편명을 확인해 주세요(예: KE703)'), findsOneWidget);
    expect(_writes(api), isEmpty);
    await tester.enterText(find.byType(EditableText), 'KE704');
    await tester.pump();
    expect(find.text('편명을 확인해 주세요(예: KE703)'), findsNothing);
  });

  testWidgets('넣어 둔 편 지우기: DELETE + 캐시에서 내 편만 빠짐', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showFlightSheet(app.rootContext, 1, FlightDir.depart));
    await settle(tester);
    await tester.tap(find.text('지우기'));
    await _wrote(tester);
    expect(_writes(api).single.toString(), startsWith('DELETE /trips/1/flights/me/depart'));
    expect(find.text('오는 편을 지웠어요'), findsOneWidget);
    expect([for (final f in _detail(app).flights) '${f.userId}:${f.direction}'], ['1:arrive', '2:arrive']);
  });

  testWidgets('저장이 실패하면 시트는 열린 채 오류 토스트', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    api.failNext('PUT', '/trips/1/flights/me/arrive', status: 400, error: '시각을 확인해 주세요');
    unawaited(showFlightSheet(app.rootContext, 1, FlightDir.arrive));
    await settle(tester);
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(find.text('시각을 확인해 주세요'), findsOneWidget);
    expect(find.byType(DateWheel), findsOneWidget);
  });

  testWidgets('숙소 추가: 이름이 비면 저장 꺼짐 · 날짜 정하기를 고르면 체크인·체크아웃(여행 날짜) · POST 본문', (tester) async {
    final api = _api();
    api.serverTrip(1)['stays'] = <Object?>[];
    final app = await _trip(tester, api: api);
    unawaited(showStaySheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('숙소 추가'), findsOneWidget);
    expect(find.byType(DateWheel), findsNothing, reason: '숙소가 없으면 처음은 여행 내내');

    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(_writes(api), isEmpty, reason: '이름이 없으면 저장하지 않는다');

    await tester.enterText(find.byType(EditableText).first, '호텔 그레이서리 신주쿠');
    await tester.pump();
    await tester.tap(find.text('날짜 정하기'));
    await settle(tester);
    expect(find.text('1월 15일 (금)'), findsOneWidget);
    expect(find.text('1월 18일 (월)'), findsOneWidget);
    expect(find.byType(DateWheel), findsOneWidget);

    await tester.tap(find.text('저장'));
    await _wrote(tester);
    final post = _writes(api).single;
    expect(post.path, '/trips/1/stays');
    expect(post.body, {'name': '호텔 그레이서리 신주쿠', 'address': null, 'checkInDate': '2027-01-15', 'checkOutDate': '2027-01-18'});
    expect(find.text('숙소를 넣었어요'), findsOneWidget);
    expect([for (final s in _detail(app).stays) s.name], contains('호텔 그레이서리 신주쿠'));
  });

  testWidgets('숙소 추가: 여행 내내 숙소가 이미 있으면 날짜 정하기에서 시작 · 여행 내내로 바꾸면 날짜 없이 보냄', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showStaySheet(app.rootContext, 1));
    await settle(tester);
    expect(find.byType(DateWheel), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, '둘째 숙소');
    await tester.pump();
    await tester.tap(find.text('여행 내내'));
    await settle(tester);
    expect(find.byType(DateWheel), findsNothing);
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    expect(_writes(api).single.body, {'name': '둘째 숙소', 'address': null, 'checkInDate': null, 'checkOutDate': null});
  });

  testWidgets('숙소 고치기·지우기: 넣어 둔 값으로 시작 · PATCH · DELETE', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    final stay = _detail(app).stays.single;
    unawaited(showStaySheet(app.rootContext, 1, stay: stay));
    await settle(tester);
    expect(find.text('숙소 고치기'), findsOneWidget);
    expect(find.text('시부야 스트림 엑셀 호텔 도큐'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, '시부야 호텔');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    expect(_writes(api).single.toString(), startsWith('PATCH /trips/1/stays/1'));
    expect(find.text('숙소를 고쳤어요'), findsOneWidget);

    api.calls.clear();
    unawaited(showStaySheet(app.rootContext, 1, stay: _detail(app).stays.single));
    await settle(tester);
    await tester.tap(find.text('지우기'));
    await settle(tester);
    expect(_writes(api).single.toString(), startsWith('DELETE /trips/1/stays/1'));
    expect(_detail(app).stays, isEmpty);
  });

  testWidgets('예약 글: 붙여넣기 → 단계 네 줄 → 찾은 줄 → 고른 것만 넣기(항공편 PUT + 숙소 POST) → 토스트', (tester) async {
    final api = _api();
    api.serverTrip(1)['flights'] = <Object?>[];
    final app = await _trip(tester, api: api);
    debugPasteText = () async => '예약이 확정되었습니다. OZ102 인천 09:00 → 나리타 11:20, 호텔 그레이서리 신주쿠 1/15~1/18';
    unawaited(showBookingSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text(kBookingPrivacy), findsOneWidget);

    await tester.tap(find.text('붙여넣기'));
    await settle(tester);
    expect(find.textContaining('예약이 확정되었습니다'), findsOneWidget);
    expect(find.text('다시 붙여넣기'), findsOneWidget);

    await tester.tap(find.text('읽기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    for (final s in kBookingSteps) {
      expect(find.textContaining(s), findsOneWidget, reason: s);
    }
    // 1초마다 한 단계: rules → ai(1/3) → checking → done
    await tester.pump(kBookingPoll);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(kBookingPoll);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('한 번 더 확인하기 (1/3)'), findsOneWidget);
    await tester.pump(kBookingPoll);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(kBookingPoll);
    await settle(tester);

    expect(find.text('1월 15일 (금) 11:20 나리타 도착 · OZ102'), findsOneWidget);
    expect(find.text('1월 18일 (월) 13:20 나리타 출발 · OZ101'), findsOneWidget);
    expect(find.text('연도는 추측했어요'), findsOneWidget);
    expect(find.text('호텔 그레이서리 신주쿠'), findsOneWidget);
    expect(find.text('1월 15일 (금) – 1월 18일 (월) · 3박'), findsOneWidget);
    expect(find.text('3개 넣기'), findsOneWidget);

    // 오는 편을 끄면 2개
    await tester.tap(find.text('오는 편'));
    await tester.pump();
    expect(find.text('2개 넣기'), findsOneWidget);
    api.calls.clear();
    await tester.tap(find.text('2개 넣기'));
    await _wrote(tester);

    expect([for (final c in _writes(api)) '${c.method} ${c.path}'], ['PUT /trips/1/flights/me/arrive', 'POST /trips/1/stays']);
    expect(find.text('항공편 1개와 숙소 1곳을 넣었어요'), findsOneWidget);
    expect(find.text(kBookingTitle), findsNothing, reason: '넣으면 시트가 닫힌다');
    expect(_detail(app).flights.single.flightNo, 'OZ102');
  });

  testWidgets('예약 글: 빈 클립보드·너무 짧은 글은 안내만 · 읽기 실패는 붙여넣기 화면으로 · 못 찾으면 다시 붙여넣기', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    debugPasteText = () async => null;
    unawaited(showBookingSheet(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text('붙여넣기'));
    await settle(tester);
    expect(find.text(kBookingEmptyClipboard), findsOneWidget);

    debugPasteText = () async => '짧은 글';
    await tester.tap(find.text('붙여넣기'));
    await settle(tester);
    expect(find.text('글이 너무 짧아요. 예약 확인 글 전체를 복사해 주세요.'), findsOneWidget);
    await tester.tap(find.text('읽기'));
    await settle(tester);
    expect(_writes(api), isEmpty, reason: '짧으면 보내지 않는다');

    // 읽기 실패
    debugPasteText = () async => '예약이 확정되었습니다. 항공편과 숙소 내용이 길게 이어지는 글입니다.';
    api.bookingFails = true;
    await tester.tap(find.text('다시 붙여넣기'));
    await settle(tester);
    await tester.tap(find.text('읽기'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(kBookingPoll);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await settle(tester);
    expect(find.text('읽지 못했어요. 다시 해 주세요.'), findsOneWidget);
    expect(find.text('읽기'), findsOneWidget);

    // 아무것도 못 찾음
    api.bookingFails = false;
    api.bookingResult = {'flights': <Object?>[], 'stays': <Object?>[], 'missing': <Object?>[]};
    await tester.tap(find.text('읽기'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(kBookingPoll);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await settle(tester);
    expect(find.text('항공편이나 숙소를 찾지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 붙여넣기'));
    await settle(tester);
    expect(find.text('읽기'), findsOneWidget);
  });

  testWidgets('여행 메뉴와 여행 정보에서 항공편·숙소 시트가 열린다', (tester) async {
    final app = await _trip(tester);
    unawaited(showTripMenu(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text(kFactsMenuLabel));
    await settle(tester);
    expect(find.text('내 항공편'), findsOneWidget);
    Navigator.of(app.rootContext, rootNavigator: true).popUntil((r) => r is! PopupRoute);
    await settle(tester);

    unawaited(showTripInfo(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text(kFactsMenuLabel));
    await settle(tester);
    expect(find.text('내 항공편'), findsOneWidget);
  });

  testWidgets('일정 탭: 항공편이 하나도 없으면 머리 줄이 권유 문구 · 누르면 항공편·숙소 시트', (tester) async {
    final api = _api();
    api.serverTrip(1)['flights'] = <Object?>[];
    await _trip(tester, api: api, query: '?tab=plan');
    await settle(tester);
    expect(find.descendant(of: find.byType(PlanHead), matching: find.text(kPlanFactsNudge)), findsOneWidget);
    expect(find.byType(DayWindowLine), findsNothing, reason: '하루 창이 없는 일정에는 줄이 없다');
    await tester.tap(find.byType(PlanHead));
    await settle(tester);
    expect(find.text('내 항공편'), findsOneWidget);
  });

  testWidgets('일정 탭: 항공편이 있으면 권유 없음 · 하루 창이 있으면 날마다 같은 높이의 한 줄', (tester) async {
    final api = _api();
    final days = (api.serverPlan(1)['days']! as List).cast<Map<String, Object?>>();
    days[0]['window'] = {'start': '14:20', 'end': '22:00', 'tags': ['arrive'], 'reason': '12:30 나리타 도착 뒤 14:20부터'};
    for (var i = 1; i < days.length; i++) {
      days[i]['window'] = {'start': '10:00', 'end': '22:00', 'tags': <Object?>[], 'reason': null};
    }
    await _trip(tester, api: api, query: '?tab=plan');
    await settle(tester);
    expect(find.text(kPlanFactsNudge), findsNothing);
    expect(find.descendant(of: find.byType(DayWindowLine), matching: find.text('12:30 나리타 도착 뒤 14:20부터')), findsOneWidget);
    final h0 = tester.getSize(find.byType(DayWindowLine)).height;

    await tester.tap(find.textContaining('2일차').first);
    await settle(tester);
    expect(find.descendant(of: find.byType(DayWindowLine), matching: find.text('10:00부터 22:00까지')), findsOneWidget);
    expect(tester.getSize(find.byType(DayWindowLine)).height, h0);
  });
}
