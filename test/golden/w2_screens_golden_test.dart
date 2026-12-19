// W2 화면 골든(명세 §10.7 — 390×844 · 기기 배율 3 · 라이트/다크): T1 목록·빈 상태·프레임 있음, T2 지도(상태 알약), V1 몰입 보기
// (포스터·프레임·상태 블록), V2 장소 면, M1 미리보기 메뉴, P5 여행 고르기, P6 장소 더하기, 그리고 서명 동작 시간축(0·200·400·800·1400ms):
// SM6 목록 → 지도, SM3 두 번 누름 → P5, SM2 [지도] → 지도 보기, SM1 카드 → 몰입 보기. 가짜 타일·가짜 사진으로 네트워크 없이.
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/places/howto_sheet.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/reel/session_image.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_reel_video.dart';
import '../support/golden.dart';
import '../support/samples.dart';

/// 가짜 타일·사진이 실제 비동기로 오게 기다린 뒤 그림을 맞춘다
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

List<Save> _saves(AppHarness app) => app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;

/// S1을 건너뛴 시험이라 세션(연결된 인스타·닉네임)을 직접 받는다
Future<AppHarness> _app(WidgetTester tester, {FakeApi? api, String location = '/places?view=list', ThemeMode mode = ThemeMode.light}) async {
  final app = await pumpApp(tester, api: api, location: location, themeMode: mode);
  await app.container.read(sessionProvider.notifier).refresh();
  await tester.pump();
  return app;
}

Map<String, Object?> _with(Map<String, Object?> j, Map<String, Object?> place, [Map<String, Object?> extra = const {}]) =>
    {...j, 'place': {...(j['place']! as Map).cast<String, Object?>(), ...place}, ...extra};

Future<void> _timeline(WidgetTester tester, String name, {List<int> ms = const [0, 200, 400, 800, 1400]}) async {
  // 실기기처럼 16ms씩 넘긴다(한 번에 건너뛰면 착지·떨어짐이 한 프레임에 몰림)
  var at = 0;
  for (final t in ms) {
    while (t - at > 16) {
      await tester.pump(const Duration(milliseconds: 16));
      at += 16;
    }
    await tester.pump(Duration(milliseconds: t - at));
    at = t;
    await shotGolden(tester, find.byType(MaterialApp).first, '${name}_t${t.toString().padLeft(4, '0')}');
  }
}

void main() {
  setUp(() {
    PaperTileProvider.debugFetch = fakeTile;
    SessionImage.debugFetch = (url) => fakePhoto(url);
  });
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    SessionImage.debugFetch = null;
  });

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    final mode = dark ? ThemeMode.dark : ThemeMode.light;

    testWidgets('T1 목록 $tag', (tester) async {
      await _app(tester, mode: mode);
      await settle(tester);
      await _load(tester);
      await _shot(tester, 'w2_t1_list_$tag');
    });

    testWidgets('T2 지도 $tag', (tester) async {
      final api = FakeApi.fromFixtures();
      // 찾는 중 1 · 위치 확인 필요 1 → 상태 알약 두 개
      api.serverSaves[1] = _with(api.serverSaves[1], {'status': 'analyzing', 'lat': null, 'lng': null});
      api.serverSaves[2] = _with(api.serverSaves[2], {'status': 'no_location', 'lat': null, 'lng': null});
      await _app(tester, api: api, location: '/places?view=map', mode: mode);
      await _load(tester, rounds: 6);
      await settle(tester);
      await _shot(tester, 'w2_t2_map_$tag');
    });

    testWidgets('V2 장소 면 $tag', (tester) async {
      final app = await _app(tester, mode: mode);
      final saves = _saves(app);
      final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]);
      unawaited(openPlaceFace(app.branchContext(0), ctx, ViewerItem(save: saves.first)));
      await settle(tester);
      await _load(tester);
      await _shot(tester, 'w2_v2_face_$tag');
    });

    testWidgets('P5 여행 고르기 $tag', (tester) async {
      final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
      final app = await _app(tester, api: api, mode: mode);
      final save = _saves(app).firstWhere((s) => s.id == 9);
      unawaited(showPickTrip(app.branchContext(0), save));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await settle(tester);
      await _shot(tester, 'w2_p5_pick_$tag');
    });
  }

  testWidgets('T1 빈 상태(미연결·저장 0)', (tester) async {
    final api = FakeApi.fromFixtures();
    api.serverSaves.clear();
    await pumpApp(tester, api: api, location: '/places?view=list');
    await settle(tester);
    await _shot(tester, 'w2_t1_empty');
  });

  testWidgets('T1 빈 상태(연결됨·저장 0)', (tester) async {
    final api = FakeApi.fromFixtures();
    api.serverSaves.clear();
    await _app(tester, api: api);
    await settle(tester);
    await _shot(tester, 'w2_t1_empty_linked');
  });

  testWidgets('T1 프레임 있는 카드', (tester) async {
    final api = FakeApi.fromFixtures();
    for (var i = 0; i < api.serverSaves.length; i++) {
      final id = api.serverSaves[i]['id'] as int;
      api.serverSaves[i] = {...api.serverSaves[i], 'frames': ['/api/saves/$id/frames/0', '/api/saves/$id/frames/1']};
    }
    await _app(tester, api: api);
    await _load(tester, rounds: 6);
    await settle(tester);
    await _shot(tester, 'w2_t1_frames');
  });

  testWidgets('V1 몰입 보기(포스터)', (tester) async {
    final app = await _app(tester);
    final saves = _saves(app);
    final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final s in saves.where((s) => s.place.status == PlaceStatus.found)) s.id]);
    unawaited(openViewer(app.branchContext(0), ctx, initialIndex: 0));
    await settle(tester);
    await _shot(tester, 'w2_v1_poster');
  });

  testWidgets('V1 몰입 보기(프레임)', (tester) async {
    final api = FakeApi.fromFixtures();
    final id = api.serverSaves.first['id'] as int;
    api.serverSaves[0] = {...api.serverSaves[0], 'frames': ['/api/saves/$id/frames/0', '/api/saves/$id/frames/1', '/api/saves/$id/frames/2']};
    final app = await _app(tester, api: api);
    final s = _saves(app).firstWhere((x) => x.id == id);
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), initialIndex: 0));
    await _load(tester, rounds: 8);
    await _shot(tester, 'w2_v1_frames');
  });

  testWidgets('V1 몰입 보기(영상): 재생 중(소리 끔) · 멈춤(소리 켬)', (tester) async {
    installFakeReelVideo();
    addTearDown(uninstallFakeReelVideo);
    final api = FakeApi.fromFixtures();
    final id = api.serverSaves.first['id'] as int;
    api.serverSaves[0] = {
      ...api.serverSaves[0],
      'frames': ['/api/saves/$id/frames/0', '/api/saves/$id/frames/1', '/api/saves/$id/frames/2'],
      'videoUrl': '/api/saves/$id/video',
    };
    final app = await _app(tester, api: api);
    final s = _saves(app).firstWhere((x) => x.id == id);
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), initialIndex: 0));
    await _load(tester, rounds: 8);
    fakeReelPlayers[id]!.at(const Duration(seconds: 7));
    await tester.pump();
    await _shot(tester, 'w2_v1_video');

    await tester.tap(find.bySemanticsLabel('소리 켜기'));
    await tester.tapAt(const Offset(120, 420));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    await _shot(tester, 'w2_v1_video_paused');
  });

  testWidgets('V1 상태 블록: 맞나요?(위치 없음 + 이름 추측)', (tester) async {
    final api = FakeApi.fromFixtures();
    api.serverSaves[0] = _with(api.serverSaves[0], {'status': 'no_location', 'lat': null, 'lng': null}, {'placeGuess': '규카츠 모토무라', 'placeConfirmed': null});
    final app = await _app(tester, api: api);
    final s = _saves(app).first;
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), initialIndex: 0));
    await settle(tester);
    await _shot(tester, 'w2_v1_ask');
  });

  testWidgets('V1 상태 블록: 찾는 중', (tester) async {
    final api = FakeApi.fromFixtures();
    api.serverSaves[0] = _with(api.serverSaves[0], {'status': 'analyzing', 'lat': null, 'lng': null});
    final app = await _app(tester, api: api);
    final s = _saves(app).first;
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), initialIndex: 0));
    await settle(tester);
    await _shot(tester, 'w2_v1_finding');
  });

  testWidgets('V1 장소 없는 릴스', (tester) async {
    final app = await _app(tester);
    final np = _saves(app).where((s) => s.place.status == PlaceStatus.notPlace).toList();
    unawaited(openViewer(app.branchContext(0), NotPlaceViewerContext(orderSaveIds: [for (final s in np) s.id]), initialIndex: 0));
    await settle(tester);
    await _shot(tester, 'w2_v1_notplace');
  });

  testWidgets('P6 장소 더하기(연결됨)', (tester) async {
    final app = await _app(tester);
    unawaited(showHowtoSheet(app.branchContext(0)));
    await settle(tester);
    await _shot(tester, 'w2_p6_howto');
  });

  testWidgets('P6 장소 더하기(미연결)', (tester) async {
    final app = await pumpApp(tester, location: '/places?view=list');
    unawaited(showHowtoSheet(app.branchContext(0)));
    await settle(tester);
    await _shot(tester, 'w2_p6_howto_unlinked');
  });

  testWidgets('M1 미리보기 메뉴', (tester) async {
    await _app(tester);
    final card = find.byKey(const ValueKey('card:1'));
    final g = await tester.startGesture(tester.getCenter(card));
    await tester.pump(const Duration(milliseconds: 400));
    await g.up();
    await settle(tester);
    await _shot(tester, 'w2_m1_preview');
  });

  // ---------- 서명 동작 시간축 ----------

  testWidgets('SM6 목록 → 지도 시간축', (tester) async {
    await _app(tester);
    await settle(tester);
    // 지도를 한 번 만들어 타일을 받아 둔다(두 번째 전환부터가 평소 모습)
    await tester.tap(find.text('지도'));
    await _load(tester, rounds: 5);
    await settle(tester);
    await tester.tap(find.text('목록'));
    await settle(tester);
    await tester.tap(find.text('지도'));
    await _timeline(tester, 'w2_sm6');
  });

  testWidgets('SM3 두 번 누름 → 핀 → P5 시간축', (tester) async {
    final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
    final app = await _app(tester, api: api);
    await app.container.read(cacheProvider).load<List<Trip>>(ResKey.trips);
    final s = _saves(app).firstWhere((x) => x.id == 9);
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), initialIndex: 0));
    await settle(tester);
    const p = Offset(160, 360);
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(p);
    await _timeline(tester, 'w2_sm3');
  });

  testWidgets('SM2 레일 [지도] → 지도 보기 시간축', (tester) async {
    final app = await _app(tester);
    await settle(tester);
    // 지도 타일을 한 번 받아 둠
    await tester.tap(find.text('지도'));
    await _load(tester, rounds: 5);
    await tester.tap(find.text('목록'));
    await settle(tester);
    final saves = _saves(app).where((s) => s.place.status == PlaceStatus.found).toList();
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]), initialIndex: 1));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('지도에서 보기'));
    await _timeline(tester, 'w2_sm2');
  });

  testWidgets('SM1 카드 → 몰입 보기 시간축', (tester) async {
    await _app(tester);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('card:2')));
    await _timeline(tester, 'w2_sm1', ms: const [0, 200, 400, 800]);
  });
}
