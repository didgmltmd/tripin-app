// R2 장소 담기 · R3 여행 지도(W4): 후보·순서·고르기·주 버튼 · 담기 성공 연출(1.2초 안)·실패 · 저장 0·모두 담김 · R3 제목·닫기·핀 → 카드 → 몰입 보기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/features/trip/tabs/places_parts.dart';
import 'package:tripin/features/trip/trip_map_screen.dart';
import 'package:tripin/features/trip/trip_sheets_w4.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/sheets/pill_sheet.dart';
import 'package:tripin/ui/widgets/rows.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/samples.dart' show fakeTile;
import '../support/w4_support.dart';

String _cta(WidgetTester tester) => tester.widget<PillCtaButton>(find.byType(PillCtaButton)).label;

void main() {
  w4NoTiles();

  testWidgets('R2: 알약 + → 제목·부제(웹 문구) · 후보 순서(여행 도시 → 모름 → 다른 도시 묶음) · 고르기 selection · 주 버튼 글자', (tester) async {
    final api = FakeApi.fromFixtures();
    w4AddCandidates(api);
    await openTripTab(tester, 'places', api: api);
    await tester.tap(find.bySemanticsLabel('장소 담기'));
    await settle(tester);
    expect(find.text(kPickTitle), findsOneWidget);
    expect(find.text('저장한 장소 10곳 중 5곳을 담을 수 있어요'), findsOneWidget);
    expect(_cta(tester), '담을 곳을 골라 주세요');
    expect(tester.widget<PillCtaButton>(find.byType(PillCtaButton)).onPressed, isNull);
    final labels = [
      for (final n in tester.widgetList<Semantics>(find.byWidgetPredicate((w) => w is Semantics && w.properties.checked != null && w.properties.label != null)))
        n.properties.label,
    ];
    expect(labels, ['블루보틀 기요스미', '이치란 라멘 시부야', '이름 모를 골목 카페', '구로몬 시장', '도톤보리 글리코']);
    expect(find.descendant(of: find.byType(CustomScrollView).last, matching: find.byType(SectionHeader)), findsOneWidget);
    expect(find.text('오사카'), findsOneWidget);
    final rec = recordHaptics(tester);
    await tester.tap(find.bySemanticsLabel('이치란 라멘 시부야'));
    await tester.pump();
    expect(_cta(tester), '1곳 담기');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.bySemanticsLabel('구로몬 시장'));
    await tester.pump();
    expect(_cta(tester), '2곳 담기');
    expect(rec, [Haptic.selection, Haptic.selection]);
    await settle(tester);
  });

  testWidgets('R2 담기 성공: POST → 카드가 주 버튼으로 빨려 듦 → 체크 → 시트 접힘 → 토스트 \'2곳을 담았어요\' + success (1.2초 안) → 장소 탭 끝에 새 행', (tester) async {
    final api = FakeApi.fromFixtures();
    w4AddCandidates(api);
    final app = await openTripTab(tester, 'places', api: api);
    await tester.tap(find.bySemanticsLabel('장소 담기'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('이치란 라멘 시부야'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.bySemanticsLabel('블루보틀 기요스미'));
    await tester.pump(const Duration(milliseconds: 350));
    final rec = recordHaptics(tester);
    await tester.tap(find.byType(PillCtaButton));
    var ms = 0;
    while (RouteWatch.root.popups.isNotEmpty && ms < 3000) {
      await tester.pump(const Duration(milliseconds: 16));
      ms += 16;
    }
    expect(ms, lessThanOrEqualTo(1200), reason: '담기 성공 연출 + 시트 접힘이 1.2초 안');
    final post = app.api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/places').toList();
    expect(post, hasLength(1));
    expect(post.first.body.toString(), allOf(contains('21'), contains('22')));
    await settle(tester, max: const Duration(milliseconds: 1200)); // 토스트(2.2초)가 남아 있을 때 본다 — 여행 상세 띠 루프가 settle을 3초 끝까지 돌림(I 통합)
    expect(find.text('2곳을 담았어요'), findsOneWidget);
    expect(rec, [Haptic.success]);
    expect(find.byType(TripPlaceRow), findsNWidgets(11));
  });

  testWidgets('R2 담기 실패: 기다림·얼림 풀고 고른 것 유지 + 토스트 + error, 시트 열린 채', (tester) async {
    final api = FakeApi.fromFixtures();
    w4AddCandidates(api);
    await openTripTab(tester, 'places', api: api);
    await tester.tap(find.bySemanticsLabel('장소 담기'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('이치란 라멘 시부야'));
    await tester.pump(const Duration(milliseconds: 400));
    api.failNext('POST', '/trips/1/places', status: 500);
    final rec = recordHaptics(tester);
    await tester.tap(find.byType(PillCtaButton));
    await settle(tester);
    expect(RouteWatch.root.popups, hasLength(1));
    expect(_cta(tester), '1곳 담기');
    expect(rec, [Haptic.error]);
  });

  testWidgets('R2 저장 0: 제목 \'아직 저장한 장소가 없어요\' + [릴스 보내는 법 보기] / 모두 담김: \'저장한 장소를 모두 담았어요\' + [닫기]', (tester) async {
    final api = FakeApi.fromFixtures();
    api.serverSaves.clear();
    final app = await openTripTab(tester, 'places', api: api);
    unawaited(showPickSaves(app.branchContext(1), 1));
    await settle(tester);
    expect(find.text(kPickTitleNone), findsOneWidget);
    expect(find.text('릴스를 보내면 여기서 골라 담을 수 있어요'), findsOneWidget);
    expect(_cta(tester), '릴스 보내는 법 보기');
    RouteWatch.root.removePopups();
    await settle(tester);
  });

  testWidgets('R2 모두 담김: [닫기]로 닫힘', (tester) async {
    final app = await openTripTab(tester, 'places');
    unawaited(showPickSaves(app.branchContext(1), 1));
    await settle(tester);
    expect(find.text(kPickTitleAll), findsOneWidget);
    expect(_cta(tester), '닫기');
    await tester.tap(find.byType(PillCtaButton));
    await settle(tester);
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('R3 전체 모드: 제목 \'{여행} 지도\' + 날짜 · 알약 숨김 · 바닥 [닫기] · 핀 → 카드 → 몰입 보기', (tester) async {
    // 핀을 누르려면 타일이 떠야 함(실패 상자가 지도를 덮음) — 가짜 타일을 해독
    PaperTileProvider.debugFetch = fakeTile;
    final app = await openTripTab(tester, 'places');
    await tester.tap(find.bySemanticsLabel('여행 지도 크게 보기'));
    await settle(tester);
    await w4Decode(tester);
    await settle(tester);
    expect(find.byType(TripMapScreen), findsOneWidget);
    expect(find.text('도쿄 먹방 3박 4일 지도'), findsOneWidget);
    expect(find.textContaining('1월 15일'), findsOneWidget);
    expect(ChromeController.instance.hidden, 1);
    final map = tester.widget<PaperMap>(find.byType(PaperMap).last);
    final tip = map.controller!.pinPoint(7);
    expect(tip, isNotNull);
    await tester.tapAt(tip! - const Offset(0, 24));
    await settle(tester);
    expect(find.descendant(of: find.byType(TripMapScreen), matching: find.text('아사쿠사 멘치')), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(TripMapScreen), matching: find.text('아사쿠사 멘치')));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('닫기'));
    await settle(tester);
    expect(find.byType(TripMapScreen), findsNothing);
    expect(app.location, '/trips/1?tab=places');
  });

  testWidgets('R3 그날 모드: 제목 \'1일차 동선\' + \'1월 15일 (금)\'', (tester) async {
    final app = await openTripTab(tester, 'plan');
    unawaited(openTripMap(app.branchContext(1), 1, dayIndex: 0));
    await settle(tester);
    expect(find.text('1일차 동선'), findsOneWidget);
    expect(find.text('1월 15일 (금)'), findsOneWidget);
  });

  testWidgets('R3 글자 배율 2.0·다크: 넘침 0', (tester) async {
    w4Access(tester, textScale: 2);
    final app = await openTripTab(tester, 'places', themeMode: ThemeMode.dark);
    unawaited(openTripMap(app.branchContext(1), 1));
    await settle(tester);
    expect(w4TakeAll(tester), isNull);
  });

  testWidgets('R2 글자 배율 2.0: 넘침 0', (tester) async {
    w4Access(tester, textScale: 2);
    final api = FakeApi.fromFixtures();
    w4AddCandidates(api);
    final app = await openTripTab(tester, 'places', api: api);
    unawaited(showPickSaves(app.branchContext(1), 1));
    await settle(tester);
    expect(w4TakeAll(tester), isNull);
  });
}
