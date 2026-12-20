// 여행 중·여행 뒤 골든(390×844 · 배율 3): 일정 탭 '오늘' 카드(따로 다니는 날 · 알림 줄) · 여행 기록 영상(만들기 전·다 됨) ·
// 공유 시트로 저장 화면 · 카카오톡으로 보내기 줄(키가 든 빌드).
@Tags(['golden'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/save_share/save_share_screen.dart';
import 'package:tripin/features/trip/more/recap_sheet.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/platform/kakao.dart';
import 'package:tripin/ui/reel/reel_playback.dart';
import 'package:tripin/ui/reel/reel_video_store.dart';

import '../support/clock.dart';
import '../support/fake_reel_video.dart' show FakeReelPlayer;
import '../support/w3_harness.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, FakeApi api, {String query = '', ThemeMode mode = ThemeMode.light}) async {
  final app = await pumpW3App(tester, api: api, location: '/trips', themeMode: mode);
  await app.go('/trips/1$query');
  return app;
}

void main() {
  tearDown(() {
    debugKakaoReady = null;
    ReelVideoStore.debugFetch = null;
    ReelPlayback.debugPlayer = null;
  });

  for (final dark in [false, true]) {
    testWidgets('일정 탭 오늘 카드 ${dark ? 'dark' : 'light'}', (tester) async {
      fixClock(() => DateTime(2027, 1, 15, 11, 30));
      final api = _api();
      final days = (api.serverPlan(1)['days']! as List).cast<Map<String, Object?>>();
      days[0]['segments'] = [
        {
          'kind': 'split',
          'splitId': 5,
          'start': '13:00',
          'end': '17:00',
          'meet': {'name': '츠타야 시부야', 'lat': 35.66, 'lng': 139.7},
          'groups': [
            {'no': 1, 'memberIds': [1, 2], 'stops': <Object?>[], 'arriveMeet': '16:50', 'lateMin': 0, 'warnings': <Object?>[]},
            {'no': 2, 'memberIds': [3], 'stops': <Object?>[], 'arriveMeet': '16:55', 'lateMin': 0, 'warnings': <Object?>[]},
          ],
        },
      ];
      await _trip(tester, api, query: '?tab=plan', mode: dark ? ThemeMode.dark : ThemeMode.light);
      await settle(tester);
      await _shot(tester, 'today_card_${dark ? 'dark' : 'light'}');
    });
  }

  testWidgets('여행 기록 영상: 만들기 전', (tester) async {
    final app = await _trip(tester, _api());
    unawaited(showRecapSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'recap_none_light');
  });

  testWidgets('여행 기록 영상: 다 됨(재생 중)', (tester) async {
    ReelVideoStore.debugFetch = (url) async => File('recap.mp4');
    ReelPlayback.debugPlayer = (file) => FakeReelPlayer(file);
    final api = _api()
      ..recap = {'status': 'ready', 'clips': 5, 'minClips': 2, 'usedClips': 5, 'seconds': 15.0, 'videoUrl': '/api/trips/1/recap/video?v=abc', 'stale': true, 'updatedAt': 1};
    final app = await _trip(tester, api);
    unawaited(showRecapSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'recap_ready_light');
  });

  testWidgets('공유 시트로 저장: 저장됨 + 여행 고르기', (tester) async {
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go(saveSharePath('https://www.instagram.com/reel/GOLDEN001/'));
    await settle(tester);
    await _shot(tester, 'save_share_light');
  });

  testWidgets('함께하는 사람: 카카오톡으로 보내기 줄(키가 든 빌드)', (tester) async {
    debugKakaoReady = true;
    final app = await _trip(tester, _api());
    unawaited(showMembersSheet(app.rootContext, 1));
    await settle(tester);
    await _shot(tester, 'members_kakao_light');
  });
}
