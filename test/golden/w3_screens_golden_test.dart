// W3 골든(명세 §10.7): T3 여행 목록 · T4 여행 상세 틀 · F1 새 여행 · R4·R5·R6 — 390×844 · 배율 3 · 라이트/다크,
// 서명 동작 시간축(SM17 티켓 Hero · T4 첫 진입 · SM13 만드는 중인 티켓 → 도장)은 0·200·400·800·1400ms 프레임.
// 오늘은 2026-12-08 12:00으로 고정(D-day가 날마다 바뀌지 않게 — tripClock).
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/trip_new/open_new_trip.dart';
import 'package:tripin/features/trips/trips_logic.dart';

import '../support/w3_harness.dart';

final _today = DateTime(2026, 12, 8, 12);

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

void main() {
  setUp(() => tripClock = () => _today);
  tearDown(() => tripClock = DateTime.now);

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    final mode = dark ? ThemeMode.dark : ThemeMode.light;

    testWidgets('T3 여행 목록(티켓 + 다음 여행 + 안 담은 장소) $tag', (tester) async {
      await pumpW3App(tester, api: _api(), location: '/trips', themeMode: mode);
      await settle(tester);
      await _shot(tester, 'w3_trips_$tag');
    });

    testWidgets('T4 여행 상세 맨 위(띠 + 머리 티켓 + 할 일 + 탭) $tag', (tester) async {
      final app = await pumpW3App(tester, api: _api(), location: '/trips', themeMode: mode);
      await app.go('/trips/1');
      await settle(tester);
      await _shot(tester, 'w3_trip_top_$tag');
    });

    testWidgets('F1 1단계(도쿄 고름) $tag', (tester) async {
      final app = await pumpW3App(tester, api: _api(), location: '/trips', themeMode: mode);
      unawaited(openNewTrip(app.branchContext(1)));
      await settle(tester);
      await tester.tap(find.text('도쿄'));
      await settle(tester);
      await _shot(tester, 'w3_new_step1_$tag');
    });

    testWidgets('R5 함께하는 사람 $tag', (tester) async {
      final app = await pumpW3App(tester, api: _api(), location: '/trips', themeMode: mode);
      await app.go('/trips/1');
      unawaited(showMembersSheet(app.rootContext, 1));
      await settle(tester);
      await _shot(tester, 'w3_sheet_members_$tag');
    });

    testWidgets('R4 여행 정보 $tag', (tester) async {
      final app = await pumpW3App(tester, api: _api(), location: '/trips', themeMode: mode);
      await app.go('/trips/1');
      unawaited(showTripInfo(app.rootContext, 1));
      await settle(tester);
      await _shot(tester, 'w3_sheet_info_$tag');
    });
  }

  testWidgets('T3 빈 상태(여행 0개 + 안 담은 장소)', (tester) async {
    await pumpW3App(
      tester,
      api: _api(),
      location: '/trips',
      fetch: (k) => k == ResKey.trips ? Future<Object?>.value(<Trip>[]) : null,
    );
    await settle(tester);
    await _shot(tester, 'w3_trips_empty_light');
  });

  testWidgets('T3 불러오는 중(200ms 뒤 스켈레톤)', (tester) async {
    final hold = Completer<Object?>();
    await pumpW3App(tester, api: _api(), location: '/trips', fetch: (k) => k == ResKey.trips ? hold.future : null, settleFirst: false);
    await tester.pump();
    await advance(tester, const Duration(milliseconds: 260));
    await _shot(tester, 'w3_trips_loading_light');
  });

  testWidgets('T3 첫 진입 시간축(티켓이 아래 56에서 60ms 간격 + D-day 넘김)', (tester) async {
    await pumpW3App(tester, api: _api(), location: '/trips', settleFirst: false);
    await tester.pump();
    var at = Duration.zero;
    for (final ms in [0, 200, 400, 800, 1400]) {
      await advance(tester, Duration(milliseconds: ms) - at);
      at = Duration(milliseconds: ms);
      await _shot(tester, 'w3_trips_enter_$ms');
    }
  });

  testWidgets('SM17 티켓 → 머리 시간축', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^도쿄 먹방 3박 4일')).first);
    await tester.pump();
    var at = Duration.zero;
    for (final ms in [0, 200, 400, 800, 1400]) {
      await advance(tester, Duration(milliseconds: ms) - at);
      at = Duration(milliseconds: ms);
      await _shot(tester, 'w3_sm17_$ms');
    }
    expect(app.location, '/trips/1');
  });

  testWidgets('T4 스크롤(바 불투명 + 가운데 제목 + 탭 줄 붙음)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.go('/trips/1');
    await settle(tester);
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -260));
    await settle(tester);
    await _shot(tester, 'w3_trip_scrolled_light');
  });

  testWidgets('T4 준비물 탭 + 오프라인 띠', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.go('/trips/1?tab=check');
    app.api.offline.set(true);
    await settle(tester);
    await _shot(tester, 'w3_trip_check_offline_light');
  });

  testWidgets('T4 불러오는 중(띠 자리 + 티켓 + 할 일 + 탭 + 탭 스켈레톤)', (tester) async {
    final hold = Completer<Object?>();
    final app = await pumpW3App(tester, api: _api(), location: '/trips', fetch: (k) => k == ResKey.trip(1) ? hold.future : null);
    app.router.go('/trips/1');
    await tester.pump();
    await advance(tester, const Duration(milliseconds: 600));
    await _shot(tester, 'w3_trip_loading_light');
  });

  testWidgets('T4 없는 여행(X tripNotFound, 위 바·알약 유지)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.go('/trips/99');
    await settle(tester);
    await _shot(tester, 'w3_trip_notfound_light');
  });

  testWidgets('T4 첫 진입 시간축(띠 시차 → 루트 → D-day → 아바타 → 할 일·탭 페이드)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    app.router.go('/trips/1');
    await tester.pump();
    var at = Duration.zero;
    for (final ms in [0, 200, 400, 800, 1400]) {
      await advance(tester, Duration(milliseconds: ms) - at);
      at = Duration(milliseconds: ms);
      await _shot(tester, 'w3_trip_enter_$ms');
    }
  });

  testWidgets('R6 여행 메뉴(⋯)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await app.go('/trips/1');
    await tester.tap(find.bySemanticsLabel('여행 메뉴').last);
    await settle(tester);
    await _shot(tester, 'w3_sheet_menu_light');
  });

  testWidgets('R6 티켓 꾹 → 미리보기 + 여행 메뉴(SM4)', (tester) async {
    await pumpW3App(tester, api: _api(), location: '/trips');
    await settle(tester);
    await tester.longPress(find.bySemanticsLabel(RegExp('^도쿄 먹방 3박 4일')).first);
    await settle(tester);
    await _shot(tester, 'w3_sheet_preview_light');
  });

  testWidgets('F1 2·3·4단계', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    unawaited(openNewTrip(app.branchContext(1)));
    await settle(tester);
    await tester.tap(find.text('도쿄'));
    await settle(tester);
    await tester.tap(find.text('다음'));
    await settle(tester);
    await tester.tap(find.text('15'));
    await settle(tester);
    await tester.tap(find.text('18'));
    await settle(tester);
    await _shot(tester, 'w3_new_step2_light');
    await tester.tap(find.text('다음'));
    await settle(tester);
    await tester.tap(find.text('여유롭게'));
    await settle(tester);
    await _shot(tester, 'w3_new_step3_light');
    await tester.tap(find.text('다음'));
    await settle(tester);
    await _shot(tester, 'w3_new_step4_light');
  });

  testWidgets('SM13 만들기 → 티켓이 가운데로 + 도장 → 완료 시간축', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    unawaited(openNewTrip(app.branchContext(1)));
    await settle(tester);
    await tester.tap(find.text('오사카'));
    await settle(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('다음'));
      await settle(tester);
    }
    await tester.tap(find.text('여행 만들기'));
    await tester.pump();
    await tester.pump();
    var at = Duration.zero;
    for (final ms in [0, 200, 400]) {
      await advance(tester, Duration(milliseconds: ms) - at);
      at = Duration(milliseconds: ms);
      await _shot(tester, 'w3_sm13_$ms');
    }
    await advance(tester, const Duration(milliseconds: 1000));
    await _shot(tester, 'w3_sm13_1400');
  });
}
