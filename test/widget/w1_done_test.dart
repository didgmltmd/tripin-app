// W1 D1~D4 완료(명세 §7 D·§8.2 SM13·SM14): 문구·버튼(웹 §8.20), created 티켓 자리 = ticketRect, joined n(투표 안 한 곳),
// SM14 시간축(비행 티켓의 끝 사각 = 머리 티켓 사각, 200ms에 /done pop, 450ms에 release), 도장 햅틱(heavy + success),
// 연결 넘김(F4 도장을 다시 찍지 않음), 걷기(내 장소 보기·아래로 끌기·안드로이드 뒤로), 글자 배율 2.0·다크·움직임 줄이기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/done/done_scene.dart';
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/trip_new/draft.dart' show previewFoot;
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

const _trip = Trip(id: 1, title: '도쿄 먹방 3박 4일', city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal', lodging: '시부야 호텔');
const _ticketRect = Rect.fromLTWH(20, 220, 350, 222);

DoneState _created({String? added, bool? failed}) =>
    DoneState.created(tripId: 1, trip: _trip, addedName: added, addFailed: failed, ticketRect: _ticketRect);
const _joined = DoneState.joined(
  tripId: 1,
  trip: _trip,
  members: [
    Member(id: 1, nickname: '지우', role: 'owner'),
    Member(id: 2, nickname: '민준'),
  ],
);
const _linked = DoneState.linked(username: 'jiwoo.trip', moved: 2, saveIds: [1, 2]);
const _connected = DoneState.connected(username: 'jiwoo.trip');

Future<AppHarness> _show(WidgetTester tester, DoneState s, String base, {ThemeMode mode = ThemeMode.light}) async {
  final app = await pumpApp(tester, themeMode: mode);
  unawaited(showDone(app.rootContext, s, base: base));
  await tester.pump();
  return app;
}

/// 루트 Overlay 맨 위에 머리 티켓 자리(110)를 하나 등록한다(W3 머리 티켓 대신)
GlobalKey _registerAnchor(WidgetTester tester, AppHarness app, Rect r) {
  final key = GlobalKey();
  final entry = OverlayEntry(
    builder: (_) => Positioned.fromRect(
      rect: r,
      child: IgnorePointer(child: SizedBox(key: key)),
    ),
  );
  app.rootNav.overlay!.insert(entry);
  TicketAnchors.register(1, key);
  addTearDown(() {
    TicketAnchors.unregister(1, key);
    if (entry.mounted) entry.remove();
  });
  return key;
}

void main() {
  testWidgets('문구: 제목·보조·버튼(웹 그대로)', (tester) async {
    expect(doneSub(_created()), '친구를 초대해 장소에 투표하고 동선을 함께 짜요.');
    expect(doneSub(_created(added: '이치란 라멘 본점')), '이치란 라멘 본점을 담아 뒀어요. 친구를 초대해 같이 골라요.');
    expect(doneSub(_created(added: '가나다라마바사아자차카타파하가나다라마바사아')), '가나다라마바사아자차카타파하가나다라마바…를 담아 뒀어요. 친구를 초대해 같이 골라요.');
    expect(doneSub(_created(failed: true)), '여행은 만들었어요. 장소는 여행에서 다시 담아 주세요.');
    expect(doneSub(_joined, unvoted: -1), isNull);
    expect(doneSub(_joined, unvoted: null), '여행에서 같이 투표하고 준비물을 챙겨요');
    expect(doneSub(_joined, unvoted: 3), '아직 투표 안 한 곳이 3곳 있어요');
    expect(doneSub(_joined, unvoted: 0), '장소가 담기면 같이 투표해요');
    expect(doneSub(_linked), '릴스 2개를 내 장소로 옮겼어요');
    expect(doneSub(const DoneState.linked(moved: 0, saveIds: [])), '이제 릴스를 DM으로 보내면 바로 저장돼요');
    expect(doneSub(_connected), '이제 릴스를 DM으로 보내면 바로 저장돼요');
    expect(doneTitle(_created()), '여행을 만들었어요');
    expect(doneTitle(_joined), '여행에 참여했어요');
    expect(doneTitle(_connected), '@jiwoo.trip 계정을 연결했어요');
    expect(doneTitle(const DoneState.connected()), '인스타 계정을 연결했어요');
    expect(doneActions(_created()).primary, DoneAction.toTrip);
    expect(doneActions(_created()).secondary, DoneAction.invite);
    expect(doneActions(_joined, unvoted: 2).primary, DoneAction.vote);
    expect(doneActions(_joined, unvoted: 0).primary, DoneAction.toTrip);
    expect(doneActions(_joined, unvoted: null).primary, DoneAction.toTrip);
    expect(doneActions(_linked).primary, DoneAction.places);
    expect([for (final a in DoneAction.values) doneActionLabel(a)], ['여행 보러 가기', '친구 초대하기', '투표하러 가기', '내 장소 보기']);
    expect(previewFoot('relaxed', ' 시부야 호텔 '), '여유롭게 · 하루 3곳 · 시부야 호텔');
    expect(previewFoot(null, null), '적당히 · 하루 4곳');
  });

  testWidgets('created: 티켓을 ticketRect에 먼저 놓고 글자는 그 아래 24부터(첫 프레임부터 같은 자리)', (tester) async {
    await _show(tester, _created(), '/trips/1');
    final r0 = tester.getRect(find.byType(BoardingTicket));
    expect(r0, _ticketRect);
    await tester.pumpAndSettle();
    // 완료 밑에는 진짜 여행 상세(머리 티켓)가 덮인 채 기다린다(I 통합) → 완료 안의 티켓만 잰다
    expect(tester.getRect(find.descendant(of: find.byType(DoneScreen), matching: find.byType(BoardingTicket))), _ticketRect);
    expect(find.text('여행을 만들었어요'), findsOneWidget);
    expect(tester.getRect(find.text('여행을 만들었어요')).top, greaterThanOrEqualTo(_ticketRect.bottom + 24));
    expect(find.text('여행 보러 가기'), findsOneWidget);
    expect(find.text('친구 초대하기'), findsOneWidget);
    // 두 버튼 높이 같음(L)
    expect(
      tester.getSize(find.ancestor(of: find.text('친구 초대하기'), matching: find.byType(GestureDetector)).first).height,
      tester.getSize(find.ancestor(of: find.text('여행 보러 가기'), matching: find.byType(GestureDetector)).first).height,
    );
  });

  testWidgets('SM14 시간축: 비행 티켓 끝 사각 = 머리 티켓 사각 · 200ms에 /done pop · 450ms에 release', (tester) async {
    final app = await _show(tester, _created(), '/trips/1');
    await tester.pumpAndSettle();
    const anchor = Rect.fromLTWH(20, 160, 350, 110);
    _registerAnchor(tester, app, anchor);
    await tester.pump();
    await tester.tap(find.text('여행 보러 가기'));
    await tester.pump();
    await tester.pump(); // rectOf 한 프레임
    expect(TicketAnchors.held.value, contains(1));
    expect(FlightHost.current!.activeCount, 1);
    var t = 0;
    Rect? last;
    while (t < 460) {
      await tester.pump(const Duration(milliseconds: 10));
      t += 10;
      if (t >= 180 && t <= 190) expect(find.byType(DoneScreen), findsOneWidget); // 아직 pop 전
      final header = find.descendant(
        of: find.byType(FlightHost),
        matching: find.byWidgetPredicate((w) => w is BoardingTicket && w.variant == TicketVariant.header),
      );
      // 비행 티켓만(FittedBox 안) — 덮인 진짜 여행 상세의 머리 티켓은 빼고 잰다(I 통합)
      final fitted = find.ancestor(of: header, matching: find.byType(FittedBox));
      if (fitted.evaluate().isNotEmpty) last = tester.getRect(fitted.first);
    }
    expect(last, isNotNull);
    expect(last!.left, closeTo(anchor.left, 2));
    expect(last.top, closeTo(anchor.top, 2));
    expect(last.width, closeTo(anchor.width, 2));
    expect(last.height, closeTo(anchor.height, 2));
    await tester.pumpAndSettle();
    expect(TicketAnchors.held.value, isNot(contains(1)));
    expect(FlightHost.current!.activeCount, 0);
    expect(find.byType(DoneScreen), findsNothing);
    expect(app.location, '/trips/1');
    expect(find.byType(TripScreen), findsOneWidget);
  });

  testWidgets('SM14: 머리 자리를 못 재면 완료만 페이드(비행 없음)', (tester) async {
    // 없는 여행(999)이라 밑의 여행 상세에 머리 티켓이 없다(I 통합 — 진짜 여행 상세가 밑에서 자리를 등록하므로)
    final app = await _show(
      tester,
      const DoneState.created(tripId: 999, trip: Trip(id: 999, title: '없는 여행', city: '도쿄'), ticketRect: _ticketRect),
      '/trips/999',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('여행 보러 가기'));
    await tester.pump();
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    await settle(tester);
    expect(find.byType(DoneScreen), findsNothing);
    expect(app.location, '/trips/999');
  });

  testWidgets('움직임 줄이기 SM14: 비행 없이 완료만 걷힘(머리 자리가 있어도)', (tester) async {
    setReduceMotion(tester);
    final app = await _show(tester, _created(), '/trips/1');
    await tester.pumpAndSettle();
    _registerAnchor(tester, app, const Rect.fromLTWH(20, 160, 350, 110));
    await tester.pump();
    await tester.tap(find.text('여행 보러 가기'));
    await tester.pump();
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    expect(TicketAnchors.held.value, isNot(contains(1)));
    await tester.pumpAndSettle();
    expect(find.byType(DoneScreen), findsNothing);
    expect(app.location, '/trips/1');
  });

  testWidgets('joined: 인쇄 → 600ms 도장(heavy + 80ms success) · n = 투표 안 한 곳(고정 자료 1곳) → [투표하러 가기]', (tester) async {
    final rec = recordHaptics(tester);
    await _show(tester, _joined, '/trips/1');
    await tester.pump(const Duration(milliseconds: 500));
    expect(rec, isEmpty);
    await tester.pumpAndSettle();
    expect(rec, [Haptic.heavy, Haptic.success]);
    expect(find.text('여행에 참여했어요'), findsOneWidget);
    expect(findText('아직 투표 안 한 곳이 1곳 있어요'), findsOneWidget);
    expect(find.text('투표하러 가기'), findsOneWidget);
    await tester.tap(find.text('투표하러 가기'));
    await settle(tester);
    expect(find.byType(DoneScreen), findsNothing);
  });

  testWidgets('linked·connected: [내 장소 보기] → 완료만 걷힘(/places)', (tester) async {
    final app = await pumpApp(tester);
    for (final s in [_linked, _connected]) {
      unawaited(showDone(app.rootContext, s, base: '/places'));
      await tester.pumpAndSettle();
      expect(find.text(doneTitle(s)), findsOneWidget);
      expect(findText(doneSub(s)!), findsOneWidget);
      await tester.tap(find.text('내 장소 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(DoneScreen), findsNothing);
      expect(app.location, startsWith('/places'));
    }
  });

  testWidgets('connected 넘김: F4 도장 사각이 있으면 다시 찍지 않음(햅틱 0)', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    DoneHandoff.stampRect = const Rect.fromLTWH(147, 235, 96, 96);
    unawaited(showDone(app.rootContext, _connected, base: '/places'));
    await tester.pumpAndSettle();
    expect(rec, isEmpty);
    expect(tester.widget<PassportStamp>(find.byType(PassportStamp)).play, isFalse);
  });

  testWidgets('아래로 끌기·안드로이드 뒤로 = 완료만 걷기', (tester) async {
    final app = await _show(tester, _connected, '/places');
    await tester.pumpAndSettle();
    await tester.fling(find.byType(DoneScreen), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(DoneScreen), findsNothing);
    unawaited(showDone(app.rootContext, _linked, base: '/places'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DoneScreen), findsNothing);
    expect(RouteWatch.root.stack.length, 1);
  });

  testWidgets('created [친구 초대하기] → 완료 걷고 R5 시트', (tester) async {
    await _show(tester, _created(), '/trips/1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('친구 초대하기'));
    await tester.pumpAndSettle();
    expect(find.byType(DoneScreen), findsNothing);
    expect(RouteWatch.root.popups.length, 1);
  });

  testWidgets('글자 배율 2.0 · 다크: 네 종류 넘침 없음', (tester) async {
    setTextScale(tester, 2.0);
    final app = await pumpApp(tester, themeMode: kDark);
    for (final (s, base) in [(_created(added: '이치란 라멘 본점'), '/trips/1'), (_joined, '/trips/1'), (_linked, '/places'), (_connected, '/places')]) {
      unawaited(showDone(app.rootContext, s, base: base));
      await tester.pumpAndSettle();
      expectNoException(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('움직임 줄이기: 한 번 pump 뒤 끝 모습(남은 애니메이션 없음) · 도장 햅틱은 그대로', (tester) async {
    setReduceMotion(tester);
    final rec = recordHaptics(tester);
    await _show(tester, _linked, '/places');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text(doneTitle(_linked)), findsOneWidget);
    expect(rec, [Haptic.heavy, Haptic.success]); // 도장은 끝 모습이어도 결과 햅틱은 그대로(§8.4-5)
  });
}
