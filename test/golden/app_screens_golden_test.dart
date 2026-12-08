// 앱 전체 골든(I 통합, 명세 §10.7 — 390×844 · 기기 배율 3): 네 작업자의 진짜 화면을 이어 붙인 앱에서 주요 화면을 한 장씩.
// 라이트 전부 + 다크 몇 장. 가짜 타일·사진으로 네트워크 없이. 이름 = app_<화면>_<light|dark>.
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/auth/account_sheet.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/trip_new/open_new_trip.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/reel/session_image.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import '../support/samples.dart';

Future<void> _load(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

/// load: 가짜 사진·타일을 진짜 비동기로 기다림(runAsync — 루프 장면의 위상이 실행마다 달라져 사진 없는 화면은 끈다)
Future<AppHarness> _app(WidgetTester tester, String location, ThemeMode mode, {bool loggedIn = true, bool load = true}) async {
  final app = await pumpApp(tester, location: location, themeMode: mode, loggedIn: loggedIn);
  if (loggedIn) await app.container.read(sessionProvider.notifier).refresh();
  await settle(tester);
  if (load) {
    await _load(tester);
    await settle(tester);
  }
  return app;
}

List<Save> _saves(AppHarness app) => app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;

void main() {
  setUp(() {
    PaperTileProvider.debugFetch = fakeTile;
    SessionImage.debugFetch = (url) => fakePhoto(url);
  });
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    SessionImage.debugFetch = null;
  });

  // 라이트 전부, 다크는 주인공 화면(장소 목록·몰입 보기·여행 상세)만
  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    final mode = dark ? ThemeMode.dark : ThemeMode.light;

    testWidgets('장소 목록 $tag', (tester) async {
      await _app(tester, '/places?view=list', mode);
      await _shot(tester, 'app_places_list_$tag');
    });

    testWidgets('몰입 보기 $tag', (tester) async {
      final app = await _app(tester, '/places?view=list', mode);
      final saves = _saves(app);
      unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]), initialIndex: 0));
      await settle(tester);
      await _load(tester);
      await _shot(tester, 'app_viewer_$tag');
    });

    testWidgets('여행 상세 장소 탭 $tag', (tester) async {
      await _app(tester, '/trips/1?tab=places', mode);
      await _load(tester, rounds: 6);
      await _shot(tester, 'app_trip_places_$tag');
    });

    if (dark) continue;

    testWidgets('온보딩(로그아웃) $tag', (tester) async {
      await _app(tester, '/onboarding', mode, loggedIn: false);
      await tester.pump(const Duration(milliseconds: 1400));
      await _shot(tester, 'app_onboarding_$tag');
    });

    testWidgets('장소 지도 $tag', (tester) async {
      await _app(tester, '/places?view=map', mode);
      await _load(tester, rounds: 6);
      await settle(tester);
      await _shot(tester, 'app_places_map_$tag');
    });

    testWidgets('장소 면 $tag', (tester) async {
      final app = await _app(tester, '/places?view=list', mode);
      final saves = _saves(app);
      final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]);
      unawaited(openPlaceFace(app.branchContext(0), ctx, ViewerItem(save: saves.first)));
      await settle(tester);
      await _load(tester);
      await _shot(tester, 'app_place_face_$tag');
    });

    testWidgets('여행 목록 $tag', (tester) async {
      await _app(tester, '/trips', mode);
      await _shot(tester, 'app_trips_$tag');
    });

    testWidgets('여행 상세 일정 탭 $tag', (tester) async {
      await _app(tester, '/trips/1?tab=plan', mode);
      await _load(tester, rounds: 6);
      await _shot(tester, 'app_trip_plan_$tag');
    });

    testWidgets('여행 상세 준비물 탭 $tag', (tester) async {
      await _app(tester, '/trips/1?tab=check', mode);
      await _shot(tester, 'app_trip_check_$tag');
    });

    testWidgets('새 여행 1단계 $tag', (tester) async {
      final app = await _app(tester, '/trips', mode);
      unawaited(openNewTrip(app.branchContext(1)));
      await settle(tester);
      await _shot(tester, 'app_new_trip_$tag');
    });

    testWidgets('완료(만들기) $tag', (tester) async {
      final app = await _app(tester, '/trips', mode);
      unawaited(showDone(
        app.rootContext,
        const DoneState.created(
          tripId: 1,
          trip: Trip(id: 1, title: '도쿄 먹방 3박 4일', city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal'),
          ticketRect: Rect.fromLTWH(20, 220, 350, 222),
        ),
        base: '/trips/1',
      ));
      await settle(tester);
      await _shot(tester, 'app_done_created_$tag');
    });

    testWidgets('초대장 $tag', (tester) async {
      final app = await _app(tester, '/places?view=list', mode, load: false);
      await app.push('/join?t=TEST_INVITE');
      await settle(tester);
      await _shot(tester, 'app_join_$tag');
    });

    // F4 인스타 연결은 w1_f4_connect_* 골든이 맡는다(앱 묶음 안에서는 앞 시험이 남긴 정적 상태에 따라 말풍선 위치가 달라져 뺌)

    testWidgets('계정 시트 $tag', (tester) async {
      final app = await _app(tester, '/places?view=list', mode, load: false);
      unawaited(showAccountSheet(app.branchContext(0)));
      await settle(tester);
      await _shot(tester, 'app_account_$tag');
    });
  }
}
