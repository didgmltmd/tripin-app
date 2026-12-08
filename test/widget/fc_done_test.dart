// /done 이음새(명세 §5.2·§7 D): 흐름 페이지(/join·/link·/connect) 위에서 showDone → go(base) → push('/done')가 한 번에 바뀌어
// 완료가 보이고(흐름 페이지와 함께 사라지지 않음), 완료를 걷으면 결과 화면이 그 자리에 있다. F1(이름 없는 루트 라우트)도 같은 길.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/join/join_screen.dart';
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/trip_new/open_new_trip.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';

const _trip = Trip(id: 1, title: '도쿄 먹방', city: 'tokyo');

void main() {
  final cases = <(String, String, DoneState, String, Type?)>[
    ('/join?t=TEST_INVITE', 'joined', const DoneState.joined(tripId: 1, trip: _trip, members: []), '/trips/1', TripScreen),
    ('/link?t=TEST_LINK', 'linked', const DoneState.linked(username: 'jiwoo.trip', moved: 2, saveIds: [1, 2]), '/places', null),
    ('/connect', 'connected', const DoneState.connected(username: 'jiwoo.trip'), '/places', null),
  ];
  for (final (flow, name, state, base, resultType) in cases) {
    testWidgets('$name: $flow 위에서 showDone → 완료가 보이고, 걷으면 $base', (tester) async {
      final app = await pumpApp(tester);
      await app.push(flow);
      final ctx = app.rootContext;
      unawaited(showDone(ctx, state, base: base));
      await tester.pump();
      // 첫 프레임부터 완료가 맨 위(가운데 누름이 완료에 닿음)
      expect(find.byType(DoneScreen), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text(doneTitle(state)), findsOneWidget);
      expect(find.byType(JoinScreen), findsNothing);
      expectHitsTarget(tester, const Offset(195, 300), find.byType(DoneScreen));
      // 루트 목록: 셸 + /done (흐름 페이지는 빠짐)
      expect(RouteWatch.root.stack.length, 2);
      expect(ChromeController.instance.hidden, 1);
      // 걷기
      await tester.binding.handlePopRoute(); // 완료만 걷기(뒤로) — 완료의 주 버튼은 맥락마다 다른 곳으로 감(W1)
      await tester.pumpAndSettle();
      expect(find.byType(DoneScreen), findsNothing);
      expect(app.location, base);
      if (resultType != null) expect(find.byType(resultType), findsOneWidget);
      expect(ChromeController.instance.hidden, 0);
    });
  }

  testWidgets('F1(이름 없는 루트 라우트)에서 showDone(created) → /done 첫 프레임 뒤 F1이 빠지고, 걷으면 여행 상세', (tester) async {
    final app = await pumpApp(tester);
    unawaited(openNewTrip(app.branchContext(0)));
    await tester.pumpAndSettle();
    expect(RouteWatch.root.stack.length, 2); // 셸 + F1
    final f1Ctx = tester.element(find.text('새 여행').first);
    unawaited(showDone(f1Ctx, const DoneState.created(tripId: 1, trip: _trip, ticketRect: Rect.fromLTWH(20, 220, 350, 222)), base: '/trips/1'));
    await tester.pumpAndSettle();
    expect(find.text('여행을 만들었어요'), findsOneWidget);
    expect(RouteWatch.root.stack.length, 2); // 셸 + /done (F1 빠짐)
    expect(find.text('새 여행'), findsNothing);
    await tester.binding.handlePopRoute(); // 완료만 걷기(뒤로) — 완료의 주 버튼은 맥락마다 다른 곳으로 감(W1)
    await tester.pumpAndSettle();
    expect(app.location, '/trips/1');
    expect(find.byType(TripScreen), findsOneWidget);
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('/done에 extra가 없으면 /places로(리디렉트 하나)', (tester) async {
    final app = await pumpApp(tester);
    await app.go('/done');
    expect(app.location, startsWith('/places'));
    expect(find.byType(DoneScreen), findsNothing);
  });

  testWidgets('완료 아래 결과 화면은 덮임(그리기·틱 끔) — 걷힐 때 풀림', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/join?t=TEST_INVITE');
    unawaited(showDone(app.rootContext, const DoneState.joined(tripId: 1, trip: _trip, members: []), base: '/trips/1'));
    await tester.pumpAndSettle();
    final trip = find.byType(TripScreen, skipOffstage: false);
    expect(trip, findsOneWidget);
    expect(isCovered(tester, trip), isTrue);
    await tester.binding.handlePopRoute(); // 완료만 걷기(뒤로) — 완료의 주 버튼은 맥락마다 다른 곳으로 감(W1)
    await tester.pumpAndSettle();
    expect(isCovered(tester, find.byType(TripScreen)), isFalse);
  });
}
