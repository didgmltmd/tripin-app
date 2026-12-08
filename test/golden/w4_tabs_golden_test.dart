// W4 골든: 여행 상세 탭 3개(장소·일정·준비물) 라이트·다크 · 주요 상태. 390×844, 가짜 타일(해독은 runAsync).
// 여행 상세 틀(머리·탭 줄)은 W3 몫이라 지금 폴더의 틀(stub) 위에 그린다 — 탭 본문을 본다.
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  await w4Decode(tester);
  await settle(tester);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

/// 탭 본문이 위로 올라오게 스크롤(틀 stub 머리를 지나)
Future<void> _scrollBy(WidgetTester tester, double dy) async {
  final s = find.byType(Scrollable).first;
  final st = tester.state<ScrollableState>(s);
  st.position.jumpTo((st.position.pixels + dy).clamp(0, st.position.maxScrollExtent));
  await tester.pump();
}

void main() {
  w4FakeTiles();
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final tag = mode == ThemeMode.light ? 'light' : 'dark';

    testWidgets('장소 탭 $tag', (tester) async {
      await openTripTab(tester, 'places', themeMode: mode);
      await _shot(tester, 'w4_places_$tag');
      await _scrollBy(tester, 420);
      await _shot(tester, 'w4_places_rows_$tag');
    });

    testWidgets('일정 탭 $tag', (tester) async {
      await openTripTab(tester, 'plan', themeMode: mode);
      await _shot(tester, 'w4_plan_$tag');
      await _scrollBy(tester, 420);
      await _shot(tester, 'w4_plan_stops_$tag');
    });

    testWidgets('준비물 탭 $tag', (tester) async {
      await openTripTab(tester, 'check', themeMode: mode);
      await _shot(tester, 'w4_check_$tag');
      await _scrollBy(tester, 420);
      await _shot(tester, 'w4_check_more_$tag');
    });
  }

  testWidgets('장소 탭 빈 상태', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['places']! as List).clear();
    await openTripTab(tester, 'places', api: api);
    await _shot(tester, 'w4_places_empty');
  });

  testWidgets('일정 탭 빈 상태', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['places']! as List).clear();
    await openTripTab(tester, 'plan', api: api);
    await _shot(tester, 'w4_plan_empty');
  });

  testWidgets('준비물 탭 0개', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['checklist']! as List).clear();
    await openTripTab(tester, 'check', api: api);
    await _shot(tester, 'w4_check_empty');
  });
}
