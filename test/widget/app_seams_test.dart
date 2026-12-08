// I 통합 이음새(명세 §11.4): 작업자 넷의 진짜 화면을 이어 붙였을 때만 보이는 길.
// - SM14: 가짜 자리 없이, 완료 밑에 덮여 기다리는 진짜 여행 상세 머리 티켓으로 난다.
// - P5 → F1 → 완료 → 걷기: 남은 시트·흐름 화면 0, 결과 = 만든 여행 상세.
// - 장소 면 → 여행 상세(알약 다시 보임) → 뒤로 = 장소 면(알약 숨김), 여행 상세 탭 숫자(이름·숫자 따로).
// (딥링크 4갈래·401·오프라인 띠·키보드와 알약은 fc_deeplink·fc_auth·fc_offline·fc_shell이 진짜 화면 위에서 그대로 통과한다.)
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/widgets/segmented.dart';

import '../support/app_harness.dart';

const _trip = Trip(id: 1, title: '도쿄 먹방 3박 4일', city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal');

void main() {
  testWidgets('SM14: 완료 밑의 진짜 여행 상세 머리 티켓 자리로 날아가 놓이고, 걷히면 그 자리에 머리 티켓', (tester) async {
    final app = await pumpApp(tester);
    unawaited(showDone(app.rootContext, const DoneState.created(tripId: 1, trip: _trip, ticketRect: Rect.fromLTWH(20, 220, 350, 222)), base: '/trips/1'));
    await settle(tester);
    expect(find.byType(TripScreen, skipOffstage: false), findsOneWidget);
    await tester.tap(find.text('여행 보러 가기'));
    await tester.pump();
    await tester.pump();
    expect(FlightHost.current!.activeCount, 1, reason: '덮인 여행 상세의 머리 자리를 잼');
    expect(TicketAnchors.held.value, contains(1));
    await settle(tester);
    expect(find.byType(DoneScreen), findsNothing);
    expect(app.location, '/trips/1');
    expect(TicketAnchors.held.value, isNot(contains(1)));
    expect(FlightHost.current!.activeCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('P5(여행 고르기) → 새 여행 만들기(F1) → 완료 → 걷기: 남은 시트·흐름 0, 만든 여행 상세', (tester) async {
    final app = await pumpApp(tester);
    final save = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.first;
    unawaited(showPickTrip(app.branchContext(0), save));
    await settle(tester);
    expect(find.text('어느 여행에 담을까요?'), findsOneWidget);
    await tester.tap(find.text('새 여행 만들기').first);
    await settle(tester);
    expect(find.text('새 여행'), findsWidgets);
    await tester.tap(find.text('교토'));
    await settle(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('다음'));
      await settle(tester);
    }
    await tester.tap(find.text('여행 만들기'));
    await settle(tester);
    expect(find.text('여행을 만들었어요'), findsOneWidget);
    expect(RouteWatch.root.popups, isEmpty, reason: 'P5 시트·F1은 완료 첫 프레임 뒤 빠짐');
    expect(RouteWatch.root.stack.length, 2, reason: '셸 + /done');
    await tester.binding.handlePopRoute(); // 완료만 걷기
    await settle(tester);
    expect(find.byType(DoneScreen), findsNothing);
    expect(app.location, startsWith('/trips/'));
    expect(find.byType(TripScreen), findsOneWidget);
    expect(find.text('교토 여행'), findsWidgets);
    expect(RouteWatch.root.popups, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('장소 면 → 여행 상세(알약 보임·탭 이름과 숫자 따로) → 뒤로 = 장소 면(알약 숨김)', (tester) async {
    final app = await pumpApp(tester);
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    final c0 = app.branchContext(0);
    final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]);
    unawaited(openViewer(c0, ctx, initialIndex: 0));
    await settle(tester);
    expect(ChromeController.instance.hidden, 1);
    unawaited(openPlaceFace(tester.element(find.byType(ViewerScreen)), ctx, ViewerItem(save: saves.first)));
    await settle(tester);
    unawaited(openTripScreen(tester.element(find.byType(ViewerScreen)), 1));
    await settle(tester);
    expect(find.byType(TripScreen), findsOneWidget);
    expect(ChromeController.instance.hidden, 0);
    // 탭 줄: 이름은 이름대로 찾히고 숫자는 따로('장소' + '9', '준비물' + '5/11' 꼴)
    final strip = find.byType(TabStrip);
    expect(find.descendant(of: strip, matching: find.text('장소')), findsOneWidget);
    expect(find.descendant(of: strip, matching: find.text('준비물')), findsOneWidget);
    expect(find.descendant(of: strip, matching: find.textContaining('/')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TripScreen), findsNothing);
    expect(ChromeController.instance.hidden, 1, reason: '뒤로 = 장소 면(알약 숨김 화면)');
    expect(tester.takeException(), isNull);
  });
}
