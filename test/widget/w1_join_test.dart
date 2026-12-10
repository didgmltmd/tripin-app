// W1 F2 초대장(명세 §7 F2·§8.2 SM15): 불러오는 중(200ms 규칙, 같은 자리 SkTicket) · 내용(문구) · 이미 멤버 · 잘못된 링크 · 오프라인 ·
// 참여(SM15 시간축: 이빨 → 매달림 → 떨어짐 heavy → 아바타 비행 → 완료) · 실패(다시 붙음 + 토스트 + error) · 로그아웃 참여 · 닫기 ·
// 글자 배율 2.0 · 다크 · 움직임 줄이기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/status_copy.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/join/join_screen.dart';
import 'package:tripin/features/join/ticket_tear.dart';
import 'package:tripin/features/status/status_screen.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/skeleton.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

TearPhase _phase(WidgetTester tester) => tester.state<TearTicketState>(find.byType(TearTicket)).phase;

void main() {
  testWidgets('새 사용자: 문구(웹 그대로) · 방장 줄 · 초대 티켓 · [참여하기]', (tester) async {
    final app = await pumpApp(tester, api: await newUserApi());
    await app.push('/join?t=TEST_INVITE');
    expect(find.text('지우님의 여행이에요'), findsOneWidget);
    expect(find.text('여행에 함께할까요?'), findsOneWidget);
    expect(findText('참여하면 장소에 투표하고 준비물을 나눠 챙길 수 있어요.'), findsOneWidget);
    expect(find.text('참여하기'), findsOneWidget);
    final ticket = tester.widget<BoardingTicket>(find.byType(BoardingTicket).first);
    expect(ticket.variant, TicketVariant.invite);
    expect(ticket.people, ['지우', '민준', '서연']);
    // 배치: 티켓 위 = 머리말 아래 14, 높이 274
    final owner = rectOfText(tester, '지우님의 여행이에요');
    final r = tester.getRect(find.byType(TearTicket));
    expect(owner.top, closeTo(47 + 56, 0.5));
    expect(r.top, closeTo(owner.bottom + 14, 0.5));
    expect(r.height, closeTo(274, 0.5));
  });

  testWidgets('불러오는 중: 200ms 전 빈 화면 → 뒤 SkTicket(invite)(티켓과 같은 자리) → 내용은 연출 없이', (tester) async {
    final api = await newUserApi();
    final gate = Completer<void>();
    api.gate = (m, p) => p.startsWith('/join') && m == 'GET' ? gate.future : Future.value();
    final app = await pumpApp(tester, api: api);
    unawaited(app.router.push('/join?t=TEST_INVITE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(SkTicket), findsNothing);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(SkTicket), findsOneWidget);
    final sk = tester.getRect(find.byType(SkTicket));
    gate.complete();
    await settle(tester);
    expect(find.byType(SkTicket), findsNothing);
    expect(tester.getRect(find.byType(TearTicket)).top, closeTo(sk.top, 1));
    expect(tester.widget<TearTicket>(find.byType(TearTicket)).play, isFalse);
  });

  testWidgets('이미 멤버: 제목·보조 바뀜 + 탑승 도장 + [여행 보기] → /trips/1(완료 없이)', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/join?t=TEST_INVITE');
    expect(find.text('이미 참여 중인 여행이에요'), findsOneWidget);
    expect(findText('여행에서 이어서 투표하고 준비물을 챙길 수 있어요.'), findsOneWidget);
    expect(find.text('여행에 함께할까요?'), findsNothing);
    expect(tester.widget<PassportStamp>(find.byType(PassportStamp)).text, '탑승');
    await tester.tap(find.text('여행 보기'));
    await settle(tester);
    expect(app.location, '/trips/1');
    expect(find.byType(DoneScreen), findsNothing);
  });

  testWidgets('SM15 시간축: 이빨이 떨어지며 기욺 → 매달림 → 떨어짐(heavy) → 아바타 비행 → 완료 joined', (tester) async {
    final rec = recordHaptics(tester);
    final api = await newUserApi(nickname: '새 친구');
    final app = await pumpApp(tester, api: api);
    await app.push('/join?t=TEST_INVITE');
    await tester.tap(find.text('참여하기'));
    await tester.pump();
    expect(_phase(tester), TearPhase.tearing);
    await pumpFor(tester, const Duration(milliseconds: 200));
    expect(find.byType(DoneScreen), findsNothing);
    await pumpFor(tester, const Duration(milliseconds: 300)); // 500ms — 매달려 떠는 중
    expect(_phase(tester), TearPhase.tearing);
    await pumpFor(tester, const Duration(milliseconds: 200)); // 약 700ms — 떨어짐 시작(이빨 330 + 매달림 300)
    expect(_phase(tester), TearPhase.fallen);
    expect(rec.where((h) => h == Haptic.selection).length, inInclusiveRange(1, 3));
    expect(rec, contains(Haptic.heavy));
    await tester.pump(const Duration(milliseconds: 100));
    expect(FlightHost.current!.activeCount, greaterThanOrEqualTo(1)); // 아바타 비행
    await settle(tester);
    expect(find.byType(DoneScreen), findsOneWidget);
    expect(find.text('여행에 참여했어요'), findsOneWidget);
    final done = tester.widget<DoneScreen>(find.byType(DoneScreen)).state as DoneJoined;
    expect([for (final m in done.members) m.nickname], ['지우', '민준', '서연', '새 친구']);
    expect(app.location, '/done');
    expect(api.calls.where((c) => c.method == 'POST' && c.path == '/join/TEST_INVITE').length, 1);
  });

  testWidgets('실패: 그루터기가 다시 붙고 토스트 + error, 버튼 기다림 풀림', (tester) async {
    final rec = recordHaptics(tester);
    final api = await newUserApi();
    api.failNext('POST', '/join/TEST_INVITE', status: 500);
    final app = await pumpApp(tester, api: api);
    await app.push('/join?t=TEST_INVITE');
    await tester.tap(find.text('참여하기'));
    await settle(tester);
    expect(_phase(tester), TearPhase.whole);
    expect(ToastController.instance.currentText, isNotNull);
    expect(rec, contains(Haptic.error));
    expect(find.byType(DoneScreen), findsNothing);
    expect(find.text('참여하기'), findsOneWidget);
  });

  testWidgets('로그아웃: [참여하기] → A2(join) → 가입 → 참여 → 완료', (tester) async {
    final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
    await app.push('/join?t=TEST_INVITE');
    await tester.tap(find.text('참여하기'));
    await settle(tester);
    expect(find.byType(AppSheetBody), findsOneWidget);
    await chooseNickname(tester);
    await tester.enterText(find.byType(EditableText), '처음 온 사람');
    await tester.pump();
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await settle(tester);
    await settle(tester);
    expect(find.text('여행에 참여했어요'), findsOneWidget);
  });

  testWidgets('잘못된 링크 → X inviteInvalid · 오프라인 → X offline(다시 시도)', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/join?t=NOPE');
    expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.inviteInvalid);
    await tester.binding.handlePopRoute();
    await settle(tester);
    app.api.offlineMode = true;
    await app.push('/join?t=TEST_INVITE');
    expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.offline);
    app.api.offlineMode = false;
    await tester.tap(find.text('다시 시도'));
    await settle(tester);
    expect(find.text('이미 참여 중인 여행이에요'), findsOneWidget);
  });

  testWidgets('닫기(×): 탭 위에 덮였으면 pop → /places', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/join?t=TEST_INVITE');
    await tester.tap(find.bySemanticsLabel('닫기'));
    await settle(tester);
    expect(find.byType(JoinScreen), findsNothing);
    expect(app.location, startsWith('/places'));
  });

  testWidgets('글자 배율 2.0 · 다크: 넘침 없음', (tester) async {
    setTextScale(tester, 2.0);
    final app = await pumpApp(tester, api: await newUserApi(), themeMode: kDark);
    await app.push('/join?t=TEST_INVITE');
    expectNoException(tester);
  });

  testWidgets('움직임 줄이기: 그루터기 즉시 사라짐 + heavy 한 번 → 완료', (tester) async {
    setReduceMotion(tester);
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester, api: await newUserApi());
    await app.push('/join?t=TEST_INVITE');
    await tester.tap(find.text('참여하기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(rec.first, Haptic.heavy);
    expect(rec.where((h) => h == Haptic.selection), isEmpty);
    await settle(tester);
    expect(find.text('여행에 참여했어요'), findsOneWidget);
  });
}
