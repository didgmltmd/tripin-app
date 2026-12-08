// F1 새 여행(명세 §7 F1 · §5.7 · SM13): 단계·검증·티켓 칸 채움·뒤로·닫기 확인·만들기(요청 몸통·담기)·SM13 시간축(도장 300ms
// heavy + 80ms success → 500ms 완료)·실패·오프라인·로그아웃·키보드(375×667, 300)·가장자리 vs 달력 넘김·높이 고정 110·움직임 줄이기·배율 2.0.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/auth/require_login.dart' show loginSheetOpen;
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/trip_new/issuing_ticket.dart';
import 'package:tripin/features/trip_new/new_trip_screen.dart';
import 'package:tripin/features/trip_new/open_new_trip.dart';
import 'package:tripin/features/trip_new/steps/date_step.dart';
import 'package:tripin/features/trips/trips_logic.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/widgets/buttons.dart';
import 'package:tripin/ui/widgets/field.dart';

import '../support/common_checks.dart';
import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

NewTripScreenState _state(WidgetTester tester) => tester.state<NewTripScreenState>(find.byType(NewTripScreen));

TButton _cta(WidgetTester tester) => tester.widget<TButton>(find.byWidgetPredicate((w) => w is TButton && (w.label == '다음' || w.label == '여행 만들기')));

Future<AppHarness> _openF1(WidgetTester tester, {FakeApi? api, int? addSaveId, VoidCallback? onCancelAtFirst, Size size = kPhone}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips', size: size);
  unawaited(openNewTrip(app.branchContext(1), addSaveId: addSaveId, onCancelAtFirst: onCancelAtFirst));
  await settle(tester);
  return app;
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('다음'));
  await settle(tester);
}

void main() {
  setUp(() => tripClock = () => DateTime(2026, 12, 8, 12));
  tearDown(() => tripClock = DateTime.now);

  testWidgets('1단계: 도시가 있어야 [다음] · 타일 고름 = 코드 칸·티켓 제목 · 다른 도시 입력은 타일 선택을 풂 · selection', (tester) async {
    final rec = recordHaptics(tester);
    await _openF1(tester);
    expect(find.text('어디로 떠나세요?'), findsOneWidget);
    expect(find.text('1/4'), findsOneWidget);
    expect(find.text('새 여행'), findsOneWidget);
    expect(_cta(tester).onPressed, isNull);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    expect(_state(tester).draft.city, '도쿄');
    expect(find.text('도쿄 여행'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('TYO')), findsWidgets);
    expect(_cta(tester).onPressed, isNotNull);
    expect(rec, [Haptic.selection]);
    await tester.enterText(find.descendant(of: find.byType(TField), matching: find.byType(EditableText)).first, '나가사키');
    await settle(tester);
    expect(_state(tester).draft.cityTile, isNull);
    expect(_state(tester).draft.city, '나가사키');
    expect(find.text('나가사키 여행'), findsOneWidget);
  });

  testWidgets('2단계 달력: 가는 날·오는 날 → 요약 3박 4일 · 티켓 날짜·D-day · 가는 날만이면 [다음] 꺼짐 · [아직 몰라요]면 날짜 없이 3단계', (tester) async {
    final rec = recordHaptics(tester);
    await _openF1(tester);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    await _next(tester);
    expect(find.text('언제 가세요?'), findsOneWidget);
    expect(find.text('가는 날을 골라 주세요'), findsOneWidget);
    expect(_cta(tester).onPressed, isNotNull, reason: '날짜 없이도 됨');
    await tester.tap(find.text('15'));
    await settle(tester);
    expect(find.text('오는 날을 골라 주세요'), findsOneWidget);
    expect(_cta(tester).onPressed, isNull, reason: '가는 날만 있으면 오는 날을 고르게');
    await tester.tap(find.text('18'));
    await settle(tester);
    expect(find.text('3박 4일'), findsOneWidget);
    expect(_state(tester).draft.startDate, '2026-12-15');
    expect(_state(tester).draft.endDate, '2026-12-18');
    expect(find.text('12월 15일 (화) – 12월 18일 (금) · 3박 4일'), findsOneWidget);
    expect(find.text('도쿄 12월 여행'), findsOneWidget);
    // 가는 날보다 앞 → 새 가는 날
    await tester.tap(find.text('10'));
    await settle(tester);
    expect(_state(tester).draft.startDate, '2026-12-10');
    expect(_state(tester).draft.endDate, isNull);
    expect(rec, [Haptic.selection, Haptic.selection, Haptic.selection, Haptic.selection]);
    await tester.tap(find.text('아직 몰라요'));
    await settle(tester);
    expect(_state(tester).step, 2);
    expect(_state(tester).draft.startDate, isNull);
  });

  testWidgets('3·4단계: 속도 카드 → 티켓 발 줄 · 4단계 이름 미리 채움(비우면 [여행 만들기] 꺼짐) · 취향 칩', (tester) async {
    await _openF1(tester);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    await _next(tester);
    await _next(tester);
    expect(find.text('어떻게 다닐까요?'), findsOneWidget);
    expect(find.text('적당히 · 하루 4곳'), findsOneWidget);
    await tester.tap(find.text('알차게'));
    await settle(tester);
    expect(find.text('알차게 · 하루 6곳'), findsOneWidget);
    await _next(tester);
    expect(find.text('여행 이름을 정해 주세요'), findsOneWidget);
    final name = find.descendant(of: find.byType(TField), matching: find.byType(EditableText)).first;
    expect(tester.widget<EditableText>(name).controller.text, '도쿄 여행');
    await tester.enterText(name, '');
    await settle(tester);
    expect(_cta(tester).onPressed, isNull);
    await tester.enterText(name, '먹방 원정대');
    await settle(tester);
    expect(find.text('먹방 원정대'), findsWidgets);
    await tester.tap(find.text('취향 남기기(선택)'));
    await settle(tester);
    await tester.tap(find.text('맛집'));
    await tester.tap(find.text('1일 1만엔'));
    await settle(tester);
    expect(_state(tester).draft.tastes, ['맛집']);
    expect(_state(tester).draft.budget, '1일 1만엔');
  });

  testWidgets('뒤로: ← · 안드로이드 뒤로 · 가장자리 밀기(단계 > 0) = 이전 단계 · 햅틱 0', (tester) async {
    final rec = recordHaptics(tester);
    await _openF1(tester);
    await tester.tap(find.text('오사카'));
    await settle(tester);
    rec.clear();
    await _next(tester);
    await _next(tester);
    expect(_state(tester).step, 2);
    await tester.tap(find.bySemanticsLabel('뒤로'));
    await settle(tester);
    expect(_state(tester).step, 1);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(_state(tester).step, 0);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(NewTripScreen), findsOneWidget, reason: '도시를 골랐으니 닫지 않고 확인');
    expect(find.text(kQuitTitle), findsOneWidget);
    await tester.tap(find.text('계속 만들기'));
    await settle(tester);
    expect(find.byType(NewTripScreen), findsOneWidget);
    await _next(tester);
    // 가장자리(x 4)에서 오른쪽으로 끌었다 놓음 → 이전 단계(가드 — 라우트는 그대로)
    final g = await tester.startGesture(const Offset(4, 500));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await settle(tester);
    expect(_state(tester).step, 0);
    expect(rec, isEmpty);
  });

  testWidgets('닫기(단계 0): 입력 없으면 바로 닫힘 · 있으면 [그만두기]로 닫힘 · onCancelAtFirst(P5 다시 열기)', (tester) async {
    var cancels = 0;
    await _openF1(tester, onCancelAtFirst: () => cancels++);
    await tester.tap(find.bySemanticsLabel('닫기'));
    await settle(tester);
    expect(find.byType(NewTripScreen), findsNothing);
    expect(cancels, 1);
  });

  testWidgets('닫기 확인: [그만두기] → 연 사각으로 접히며 닫힘 + onCancelAtFirst', (tester) async {
    var cancels = 0;
    await _openF1(tester, onCancelAtFirst: () => cancels++);
    await tester.tap(find.text('교토'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('닫기'));
    await settle(tester);
    expect(find.text(kQuitSub), findsOneWidget);
    await tester.tap(find.text('그만두기'));
    await settle(tester);
    expect(find.byType(NewTripScreen), findsNothing);
    expect(cancels, 1);
  });

  testWidgets('만들기: 요청 몸통 · 담기 · SM13 시간축(300ms 도장 heavy → 80ms success → 500ms 완료) · F1 빠지고 /trips/<id>', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _openF1(tester, addSaveId: 2);
    await tester.tap(find.text('후쿠오카'));
    await settle(tester);
    await _next(tester);
    await tester.tap(find.text('20'));
    await settle(tester);
    await tester.tap(find.text('22'));
    await settle(tester);
    expect(find.text('2박 3일'), findsOneWidget);
    await _next(tester);
    await tester.enterText(find.descendant(of: find.byType(TField), matching: find.byType(EditableText)).first, '하카타 호텔');
    await settle(tester);
    await _next(tester);
    expect(find.textContaining('바로 담아요'), findsOneWidget);
    rec.clear();
    await tester.tap(find.text('여행 만들기'));
    await tester.pump();
    await tester.pump();
    final post = app.api.calls.firstWhere((c) => c.method == 'POST' && c.path == '/trips');
    final body = post.body! as Map;
    expect(body['city'], '후쿠오카');
    expect(body['title'], '후쿠오카 12월 여행');
    expect(body['startDate'], '2026-12-20');
    expect(body['endDate'], '2026-12-22');
    expect(body['pace'], 'normal');
    expect(body['lodging'], '하카타 호텔');
    expect(app.api.calls.where((c) => c.method == 'POST' && c.path.endsWith('/places')), hasLength(1));
    // SM13: 도장이 닿기 전에는 햅틱 없음, 닿으면 heavy → 80ms 뒤 success
    await advance(tester, const Duration(milliseconds: 150));
    expect(rec, isEmpty);
    await advance(tester, const Duration(milliseconds: 250));
    expect(rec, [Haptic.heavy, Haptic.success]);
    expect(find.byType(NewTripScreen), findsOneWidget, reason: '500ms 전에는 아직 F1');
    await advance(tester, const Duration(milliseconds: 200));
    await settle(tester);
    expect(find.text('여행을 만들었어요'), findsOneWidget);
    expect(find.byType(NewTripScreen), findsNothing);
    expect(app.location, '/done');
  });

  testWidgets('만들기 실패: 입력 그대로 + 토스트 + error · 오프라인이면 요청 없이 바로 안내', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _openF1(tester);
    await tester.tap(find.text('삿포로'));
    await settle(tester);
    await _next(tester);
    await _next(tester);
    await _next(tester);
    app.api.failNext('POST', '/trips', status: 500);
    rec.clear();
    await tester.tap(find.text('여행 만들기'));
    await settle(tester);
    expect(find.byType(NewTripScreen), findsOneWidget);
    expect(_state(tester).step, 3);
    expect(rec, [Haptic.error]);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    app.api.offline.set(true);
    app.api.calls.clear();
    rec.clear();
    await tester.pump();
    await tester.tap(find.text('여행 만들기'));
    await tester.pump();
    expect(find.text('인터넷 연결을 확인해 주세요'), findsOneWidget);
    expect(app.api.calls.where((c) => c.method == 'POST'), isEmpty);
    expect(rec, [Haptic.error]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('로그아웃이면 로그인 시트(create)부터 — 닫으면 F1을 열지 않음', (tester) async {
    final app = await pumpW3App(tester, api: FakeApi.fromFixtures(loggedIn: false), location: '/trips', signedIn: false);
    unawaited(openNewTrip(app.rootContext));
    await settle(tester);
    expect(loginSheetOpen, isTrue);
    expect(find.byType(NewTripScreen), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(NewTripScreen), findsNothing);
  });

  testWidgets('높이 고정: 만드는 중인 티켓은 단계마다 110 · 단계 제목 y 그대로', (tester) async {
    await _openF1(tester);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    final r0 = tester.getRect(find.byType(IssuingTicket));
    final t0 = tester.getRect(find.text('어디로 떠나세요?')).top;
    expect(r0.height, 110);
    expect(r0.top, 47 + 116);
    for (var i = 0; i < 3; i++) {
      await _next(tester);
      expect(tester.getRect(find.byType(IssuingTicket)), r0);
    }
    expect(tester.getRect(find.text('여행 이름을 정해 주세요')).top, t0);
  });

  testWidgets('키보드(375×667, 300): 1·3·4단계 넘침 0 · 포커스된 칸이 키보드 위 · 머리도 함께 스크롤', (tester) async {
    await _openF1(tester, size: const Size(375, 667));
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    Future<void> check() async {
      final field = find.descendant(of: find.byType(TField), matching: find.byType(EditableText)).first;
      await tester.showKeyboard(field);
      setKeyboard(tester, 300);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expectAboveKeyboard(tester, field);
      expectAboveKeyboard(tester, find.text(_state(tester).step == 3 ? '여행 만들기' : '다음'));
      setKeyboard(tester, 0);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
    }

    await check();
    await _next(tester);
    await _next(tester);
    await check();
    await _next(tester);
    await check();
  });

  testWidgets('달력 넘김 vs 가장자리: x < 20은 뒤로(이전 단계), x ≥ 20은 달 넘김', (tester) async {
    await _openF1(tester);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    await _next(tester);
    final grid = find.byType(MonthGrid).first;
    final y = tester.getRect(grid).center.dy;
    await tester.fling(grid, const Offset(-200, 0), 1200);
    await settle(tester);
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(_state(tester).step, 1);
    final g2 = await tester.startGesture(Offset(4, y));
    for (var i = 0; i < 6; i++) {
      await g2.moveBy(const Offset(25, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g2.up();
    await settle(tester);
    expect(_state(tester).step, 0, reason: '가장자리는 뒤로 가기(이전 단계)');
  });

  testWidgets('움직임 줄이기: 단계 바꿈 뒤 진행 중 애니메이션 0 · 만들기는 도장 끝 모습으로 바로 완료', (tester) async {
    setReduceMotion(tester);
    final rec = recordHaptics(tester);
    final app = await _openF1(tester);
    await tester.tap(find.text('오키나와'));
    await tester.pump();
    await tester.tap(find.text('다음'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
    await _next(tester);
    await _next(tester);
    rec.clear();
    await tester.tap(find.text('여행 만들기'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester);
    expect(find.text('여행을 만들었어요'), findsOneWidget);
    expect(rec.first, Haptic.heavy, reason: '움직임 줄이기에서도 결과 햅틱은 그대로');
    expect(app.location, '/done');
  });

  testWidgets('글자 배율 2.0: 네 단계 모두 넘침 없음', (tester) async {
    setTextScale(tester, 2.0);
    await _openF1(tester);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    for (var i = 0; i < 3; i++) {
      expect(tester.takeException(), isNull);
      await _next(tester);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('완료를 걷으면 여행 상세(만든 여행) — 결과 화면은 완료 밑에서 기다림', (tester) async {
    final app = await _openF1(tester);
    await tester.tap(find.text('교토'));
    await settle(tester);
    for (var i = 0; i < 3; i++) {
      await _next(tester);
    }
    await tester.tap(find.text('여행 만들기'));
    await settle(tester);
    expect(isCovered(tester, find.byType(TripScreen, skipOffstage: false)), isTrue);
    await tester.binding.handlePopRoute(); // 완료만 걷기(뒤로) — 완료의 주 버튼은 맥락마다 다른 곳으로 감(W1)
    await settle(tester);
    expect(find.byType(TripScreen), findsOneWidget);
    expect(find.text('교토 여행'), findsWidgets);
    expect(app.location, startsWith('/trips/'));
  });
}
