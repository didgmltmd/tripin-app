// T4a 장소 탭(W4): 배치·높이 고정·투표·몰입 보기·미리보기 메뉴·여행에서 빼기·실시간·상태(불러오는 중·빈·오프라인)·글자 2.0·다크·줄이기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/tabs/places_parts.dart';
import 'package:tripin/features/trip/trip_contexts.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/map/pin_layer.dart';
import 'package:tripin/ui/sheets/pill_sheet.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

Finder _row(String title) => find.ancestor(of: find.text(title), matching: find.byType(TripPlaceRow));

void main() {
  w4NoTiles();

  testWidgets('내용: 지도 띠 88 · 정렬 줄 · 행 9개(161 고정, 투표 많은 순) · 문구', (tester) async {
    await openTripTab(tester, 'places');
    expect(find.text('투표 많은 순'), findsOneWidget);
    expect(find.bySemanticsLabel('여행 지도 크게 보기'), findsOneWidget);
    expect(tester.getSize(find.byType(TripMapStrip)).height, 88);
    final rows = find.byType(TripPlaceRow);
    expect(rows, findsNWidgets(9));
    for (var i = 0; i < 9; i++) {
      expect(tester.getSize(rows.at(i)).height, kTripPlaceRowH);
    }
    // 첫 행 = 점수 7(시부야 스카이·규카츠 중 최근에 담은 곳), 의견 갈림 배지
    final first = tester.widget<TripPlaceRow>(rows.first).place;
    expect(placeScore(first), 7);
    expect(find.text('의견 갈림'), findsWidgets);
    expect(find.text('쇼핑 · 긴자 · 서연님이 담음 · 銀座 伊東屋 本店'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('투표: PUT vote + 숫자 바뀜 + light, 행 높이·아래 행 y 불변 / 같은 칸 다시 = 취소(selection)', (tester) async {
    final app = await openTripTab(tester, 'places');
    final rec = recordHaptics(tester);
    final row = _row('아사쿠사 멘치');
    await w4Show(tester, row, alignment: 0.3);
    final below = find.byType(TripPlaceRow).at(tester.widgetList(find.byType(TripPlaceRow)).toList().indexWhere((w) => (w as TripPlaceRow).place.tripPlaceId == 7) + 1);
    final y0 = tester.getRect(below).top;
    final like = find.descendant(of: row, matching: find.bySemanticsLabel(RegExp('^좋아요')));
    await tester.tap(like);
    await settle(tester);
    expect(app.api.calls.where((c) => c.method == 'PUT' && c.path == '/trips/1/places/7/vote'), hasLength(1));
    expect(find.descendant(of: row, matching: find.bySemanticsLabel('좋아요 2표, 골랐음')), findsOneWidget);
    expect(rec, [Haptic.light]);
    expect(tester.getSize(row).height, kTripPlaceRowH);
    expect(tester.getRect(below).top, y0);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.descendant(of: row, matching: find.bySemanticsLabel(RegExp('^좋아요'))));
    await settle(tester);
    expect(find.descendant(of: row, matching: find.bySemanticsLabel('좋아요 1표')), findsOneWidget);
    expect(rec.last, Haptic.selection);
  });

  testWidgets('오프라인: 투표 실패 → 되돌림 + 토스트 + error', (tester) async {
    final app = await openTripTab(tester, 'places');
    final rec = recordHaptics(tester);
    app.api.latency = const Duration(milliseconds: 400); // 실패가 누름 햅틱 300ms 뒤에 오게(300ms 규칙)
    app.api.failNext('PUT', '/trips/1/places/7/vote', offline: true);
    final row = _row('아사쿠사 멘치');
    await w4Show(tester, row);
    await tester.tap(find.descendant(of: row, matching: find.bySemanticsLabel(RegExp('^꼭'))));
    await settle(tester);
    expect(find.descendant(of: row, matching: find.bySemanticsLabel('꼭 0표')), findsOneWidget);
    expect(rec, contains(Haptic.error));
    expect(find.textContaining('인터넷'), findsWidgets);
  });

  testWidgets('행 떼기 → trip 맥락 몰입 보기(지금 순서, 그 행부터)', (tester) async {
    await openTripTab(tester, 'places');
    final rows = tester.widgetList<TripPlaceRow>(find.byType(TripPlaceRow)).toList();
    await w4Show(tester, find.text(rows[2].place.save.title)); // 머리 티켓(W3) 아래로 내려간 행(I 통합)
    await tester.tap(find.text(rows[2].place.save.title));
    await settle(tester);
    final v = tester.widget<ViewerScreen>(find.byType(ViewerScreen));
    expect(v.ctx, isA<TripViewerContext>());
    expect(v.ctx.kind, ViewerKind.trip);
    expect(v.initialIndex, 2);
    expect(v.ctx.topLabel(2, 9), '여행 장소 · 3 / 9');
  });

  testWidgets('SM1: 몰입 보기에서 멈춘 장소의 행이 화면 밖이면 목록이 바로 그 행을 보이게 둠', (tester) async {
    await openTripTab(tester, 'places');
    final rows = tester.widgetList<TripPlaceRow>(find.byType(TripPlaceRow)).toList();
    await tester.tap(find.text(rows[0].place.save.title));
    await settle(tester);
    final ctl = tester.state(find.byType(ViewerScreen)) as ViewerControls;
    ctl.jumpTo(8);
    await tester.pump();
    await tester.pump();
    final last = find.byType(TripPlaceRow, skipOffstage: false).last;
    final r = tester.getRect(last);
    expect(r.bottom, lessThanOrEqualTo(844 - 122 + 16 + 1), reason: '마지막 행이 알약 위로 올라와 있어야 함');
    expect(r.top, greaterThan(0));
  });

  testWidgets('꾹 → 미리보기 메뉴(여행 맥락 줄) + medium / 여행에서 빼기 → 행 접힘 + 토스트 + light', (tester) async {
    final app = await openTripTab(tester, 'places');
    final rec = recordHaptics(tester);
    await w4Show(tester, find.text('아사쿠사 멘치'));
    await tester.longPress(find.text('아사쿠사 멘치'));
    await settle(tester);
    expect(rec, [Haptic.medium]);
    expect(find.text('여행에서 빼기'), findsOneWidget);
    expect(find.text('인스타에서 열기'), findsOneWidget);
    expect(find.text('이름 고치기'), findsNothing, reason: '민준의 저장(내 저장 아님)은 이름 고치기 없음');
    await tester.tap(find.text('여행에서 빼기'));
    await settle(tester);
    expect(find.text('여행에서 뺄까요?'), findsOneWidget);
    await tester.tap(find.text('빼기'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(app.api.calls.where((c) => c.method == 'DELETE' && c.path == '/trips/1/places/7'), hasLength(1));
    await settle(tester);
    expect(find.byType(TripPlaceRow), findsNWidgets(8));
    expect(find.text('여행에서 뺐어요'), findsOneWidget);
    expect(rec, contains(Haptic.light));
  });

  testWidgets('누른 채 100ms 머묾 = 지도 띠 그 핀 강조(떼면 풀림) · 50ms 안에 떼면 없음', (tester) async {
    await openTripTab(tester, 'places');
    PinLayerState pins() =>
        tester.widget<PinLayer>(find.descendant(of: find.byType(TripMapStrip, skipOffstage: false), matching: find.byType(PinLayer, skipOffstage: false))).state;
    await w4Show(tester, find.text('아사쿠사 멘치'), alignment: 0.3);
    final g = await tester.startGesture(tester.getCenter(find.text('아사쿠사 멘치')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(pins().highlighted, isNull);
    await tester.pump(const Duration(milliseconds: 80));
    expect(pins().highlighted, 7);
    await g.up();
    await settle(tester);
    expect(pins().highlighted, isNull);
    await tester.binding.handlePopRoute();
    await settle(tester);
  });

  testWidgets('실시간: 새 장소는 끝에 펼쳐지며(250ms) 들어오고, 빠진 장소는 150ms에 접힘 — 순서는 다시 섞지 않음', (tester) async {
    final app = await openTripTab(tester, 'places');
    final before = [for (final w in tester.widgetList<TripPlaceRow>(find.byType(TripPlaceRow))) w.place.tripPlaceId];
    final places = (app.api.serverTrip(1)['places']! as List).cast<Map<String, Object?>>();
    final copy = Map<String, Object?>.from(places.first)
      ..['tripPlaceId'] = 30
      ..['addedAt'] = 9999999999999
      ..['votes'] = {'like': 9, 'dislike': 0, 'must': 9};
    places.add(copy);
    places.removeWhere((p) => p['tripPlaceId'] == 8);
    // 폴링(5초)
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    final ids = [for (final w in tester.widgetList<TripPlaceRow>(find.byType(TripPlaceRow))) w.place.tripPlaceId];
    expect(ids.last, 30, reason: '점수가 높아도 끝에 붙음');
    expect(ids.contains(8), isTrue, reason: '빠진 장소는 접히는 동안 남음');
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(find.byType(TripPlaceRow).last).height, lessThan(kTripPlaceRowH));
    await settle(tester);
    final after = [for (final w in tester.widgetList<TripPlaceRow>(find.byType(TripPlaceRow))) w.place.tripPlaceId];
    expect(after, [for (final id in before) if (id != 8) id, 30]);
    expect(tester.getSize(find.byType(TripPlaceRow).last).height, kTripPlaceRowH);
  });

  testWidgets('빈 상태: 저장 5곳 → \'저장한 장소 5곳에서 골라 담아요\' + [장소 담기] → R2', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['places']! as List).clear();
    await openTripTab(tester, 'places', api: api);
    expect(find.text('저장한 장소 5곳에서 골라 담아요'), findsOneWidget);
    expect(find.text('DM으로 릴스를 보낼 때 이 여행을 고를 수도 있어요.'), findsOneWidget);
    expect(find.byType(TripMapStrip), findsNothing);
    await tester.tap(find.text('장소 담기').last);
    await settle(tester);
    expect(find.byType(PillCtaButton), findsOneWidget);
  });

  testWidgets('빈 상태: 저장 0 → \'아직 저장한 장소가 없어요\' + [릴스 보내는 법 보기]', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['places']! as List).clear();
    api.serverSaves.clear();
    await openTripTab(tester, 'places', api: api);
    expect(find.text('아직 저장한 장소가 없어요'), findsOneWidget);
    expect(find.text('릴스 보내는 법 보기'), findsOneWidget);
  });

  testWidgets('불러오는 중: 200ms 전엔 빈 자리, 뒤엔 스켈레톤(같은 칸)', (tester) async {
    final api = FakeApi.fromFixtures();
    final gate = Completer<void>();
    final app = await pumpApp(tester, api: api);
    api.gate = (m, p) => p == '/trips/1' ? gate.future : Future.value();
    app.router.go('/trips/1?tab=places');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(PlacesTabSkeleton), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(PlacesTabSkeleton), findsOneWidget);
    gate.complete();
    await settle(tester);
    expect(find.byType(PlacesTabSkeleton), findsNothing);
    expect(find.byType(TripPlaceRow), findsNWidgets(9));
  });

  testWidgets('글자 배율 2.0: 넘침 0, 행은 아래로만 늘어남', (tester) async {
    w4Access(tester, textScale: 2);
    await openTripTab(tester, 'places');
    expect(w4TakeAll(tester), isNull);
    for (final r in tester.widgetList(find.byType(TripPlaceRow))) {
      expect(tester.getSize(find.byWidget(r)).height, greaterThanOrEqualTo(kTripPlaceRowH));
    }
  });

  testWidgets('다크 + 움직임 줄이기: 예외 0, 멈춘 뒤 진행 중 애니메이션 0', (tester) async {
    w4Access(tester, reduceMotion: true);
    await openTripTab(tester, 'places', themeMode: ThemeMode.dark);
    await tester.pump();
    expect(w4TakeAll(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
