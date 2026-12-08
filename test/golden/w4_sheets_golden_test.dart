// W4 골든: 여행 시트(R2 장소 담기 · R3 여행 지도 · R7 담당자 · R8 항목 메뉴 · R9 이름 바꾸기) + V1 여행 맥락 슬롯(투표·동선).
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/trip_sheets_w4.dart';
import 'package:tripin/features/trip/trip_viewer.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

Future<void> _shot(WidgetTester tester, String name, {bool decode = true}) async {
  if (decode) await w4Decode(tester);
  await settle(tester);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

void main() {
  w4FakeTiles();

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final tag = mode == ThemeMode.light ? 'light' : 'dark';

    testWidgets('R2 장소 담기(고름) $tag', (tester) async {
      final api = FakeApi.fromFixtures();
      w4AddCandidates(api);
      final app = await openTripTab(tester, 'places', api: api, themeMode: mode);
      unawaited(showPickSaves(app.branchContext(1), 1));
      await w4Decode(tester);
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('이치란 라멘 시부야'));
      await tester.tap(find.bySemanticsLabel('블루보틀 기요스미'));
      await _shot(tester, 'w4_r2_pick_$tag');
    });

    testWidgets('R3 여행 지도 $tag', (tester) async {
      final app = await openTripTab(tester, 'places', themeMode: mode);
      unawaited(openTripMap(app.branchContext(1), 1));
      await _shot(tester, 'w4_r3_full_$tag');
    });

    testWidgets('R7 담당자 $tag', (tester) async {
      final app = await openTripTab(tester, 'check', themeMode: mode);
      final d = app.api.serverTrip(1);
      final item = (d['checklist']! as List).cast<Map<String, Object?>>().firstWhere((x) => x['id'] == 2);
      expect(item['title'], '돼지코 (110V 어댑터)');
      await tester.tap(find.bySemanticsLabel('담당: 나').first);
      await _shot(tester, 'w4_r7_$tag');
    });

    testWidgets('V1 투표 맥락 $tag', (tester) async {
      final app = await openTripTab(tester, 'places', themeMode: mode);
      unawaited(openVoteViewer(app.branchContext(1), 1, sourceRect: const Rect.fromLTWH(20, 272, 120, 36)));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^좋아요')).last);
      await tester.pump(const Duration(milliseconds: 200));
      await shotGolden(tester, find.byType(MaterialApp).first, 'w4_v1_vote_$tag');
      await settle(tester);
    });
  }

  testWidgets('R2 장소 담기 — 저장 0', (tester) async {
    final api = FakeApi.fromFixtures();
    api.serverSaves.clear();
    final app = await openTripTab(tester, 'places', api: api);
    unawaited(showPickSaves(app.branchContext(1), 1));
    await _shot(tester, 'w4_r2_none');
  });

  testWidgets('R2 장소 담기 — 모두 담김', (tester) async {
    final app = await openTripTab(tester, 'places');
    unawaited(showPickSaves(app.branchContext(1), 1));
    await _shot(tester, 'w4_r2_all');
  });

  testWidgets('R8 항목 메뉴', (tester) async {
    await openTripTab(tester, 'check');
    await tester.tap(find.bySemanticsLabel('항목 메뉴').first);
    await _shot(tester, 'w4_r8');
  });

  testWidgets('R9 이름 바꾸기', (tester) async {
    await openTripTab(tester, 'check');
    await tester.tap(find.bySemanticsLabel('항목 메뉴').first);
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('이름 바꾸기'));
    await _shot(tester, 'w4_r9');
  });

  testWidgets('V1 동선 맥락', (tester) async {
    final app = await openTripTab(tester, 'plan');
    unawaited(openRouteViewer(app.branchContext(1), 1, dayIndex: 0, stopIndex: 1));
    await _shot(tester, 'w4_v1_route');
  });

  testWidgets('R3 그날 동선', (tester) async {
    final app = await openTripTab(tester, 'plan');
    unawaited(openTripMap(app.branchContext(1), 1, dayIndex: 0));
    await _shot(tester, 'w4_r3_day');
  });
}
