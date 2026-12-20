// 여행 중 모드('오늘' 카드) · 다시 만날 시각 기기 알림 · 여행 기록 영상 시트 · 공유 시트로 저장(/save) · 카카오톡으로 보내기.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/save_share/save_share_screen.dart';
import 'package:tripin/features/trip/more/kakao_row.dart';
import 'package:tripin/features/trip/more/recap_sheet.dart';
import 'package:tripin/features/trip/today/today_card.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/platform/kakao.dart';
import 'package:tripin/platform/meet_alarm.dart';
import 'package:tripin/platform/share.dart';
import 'package:tripin/ui/reel/reel_playback.dart';
import 'package:tripin/ui/reel/reel_video_store.dart';
import 'package:tripin/ui/widgets/buttons.dart';

import '../support/clock.dart';
import '../support/fake_reel_video.dart' show FakeReelPlayer;
import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, {FakeApi? api, String query = ''}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips');
  await app.go('/trips/1$query');
  await settle(tester);
  return app;
}

List<FakeCall> _writes(FakeApi api) => [for (final c in api.calls) if (c.method != 'GET') c];

Future<void> _wrote(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

String _stopName(FakeApi api, int day, int i) =>
    ((((api.serverPlan(1)['days']! as List)[day] as Map)['stops']! as List)[i] as Map)['name']! as String;

class _Alarms implements MeetAlarmPort {
  final scheduled = <MeetAlarm>[];
  final cancelled = <int>[];
  bool allow = true;

  @override
  Future<bool> schedule(MeetAlarm a) async {
    if (!allow) return false;
    scheduled.add(a);
    return true;
  }

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<void> cancelAll() async {}
}

void main() {
  final restoreFile = debugFileSharer;
  final restoreKakao = debugKakaoSharer;
  tearDown(() {
    debugFileSharer = restoreFile;
    debugKakaoSharer = restoreKakao;
    debugKakaoReady = null;
    debugMeetAlarms = null;
    ReelVideoStore.debugFetch = null;
    ReelPlayback.debugPlayer = null;
    debugResetTripMenu();
  });

  group('여행 중 모드', () {
    testWidgets('여행 날짜가 아니면 오늘 카드가 없다', (tester) async {
      await _trip(tester, query: '?tab=plan');
      expect(find.byType(TodayCard), findsNothing);
      expect(find.text('여행 중 모드'), findsNothing, reason: '준비 중 줄도 없어짐');
    });

    testWidgets('오늘이 1일차 11:30: 머무를 곳 · [다녀왔어요] → 방문 체크 POST → 다음 정류장', (tester) async {
      fixClock(() => DateTime(2027, 1, 15, 11, 30));
      final api = _api();
      await _trip(tester, api: api, query: '?tab=plan');
      expect(find.byType(TodayCard), findsOneWidget);
      expect(find.text('여행 중 · 1일차'), findsOneWidget);
      expect(find.text('3곳 중 0곳 다녀왔어요'), findsOneWidget);
      expect(find.text(_stopName(api, 0, 0)), findsWidgets);
      expect(find.text('지금 머무를 시간이에요 · 12:15까지'), findsOneWidget);

      await tester.tap(find.descendant(of: find.byType(TodayCard), matching: find.text(kTodayVisitedLabel)));
      await _wrote(tester);
      final w = _writes(api).single;
      expect((w.method, w.path), ('POST', '/trips/1/visits'));
      expect(w.body, {
        'items': [
          {'tripPlaceId': 1, 'status': 'visited'},
        ],
      });
      await settle(tester);
      expect(find.text('3곳 중 1곳 다녀왔어요'), findsOneWidget);
      expect(find.text('12:32 도착 · 12:15에 출발하면 돼요(45분 뒤) · 대중교통 17분'), findsOneWidget);
    });

    testWidgets('2일차면 일차 칩도 2일차로 열린다', (tester) async {
      fixClock(() => DateTime(2027, 1, 16, 9));
      await _trip(tester, query: '?tab=plan');
      expect(find.text('여행 중 · 2일차'), findsOneWidget);
      expect(find.textContaining('10:31 도착'), findsOneWidget);
    });

    testWidgets('따로 다니는 날: 다시 만날 시각 줄 · [알림 받기] → 15분 전 기기 알림 · 다시 누르면 끔 · 권한 거절이면 안내', (tester) async {
      fixClock(() => DateTime(2027, 1, 15, 11, 30));
      final alarms = _Alarms();
      debugMeetAlarms = alarms;
      final api = _api();
      final days = (api.serverPlan(1)['days']! as List).cast<Map<String, Object?>>();
      days[0]['segments'] = [
        {
          'kind': 'split',
          'splitId': 5,
          'start': '13:00',
          'end': '17:00',
          'meet': {'name': '츠타야', 'lat': 35.66, 'lng': 139.7},
          'groups': [
            {'no': 1, 'memberIds': [1], 'stops': <Object?>[], 'arriveMeet': '16:50', 'lateMin': 0, 'warnings': <Object?>[]},
          ],
        },
      ];
      await _trip(tester, api: api, query: '?tab=plan');
      expect(find.text('17:00에 다시 만나요'), findsOneWidget);
      expect(find.text('츠타야'), findsOneWidget);

      alarms.allow = false;
      await tester.tap(find.text(kMeetAlarmOff));
      await tester.pump();
      expect(find.text('알림을 켜지 못했어요. 설정에서 트리핀 알림을 켜 주세요'), findsOneWidget);
      expect(alarms.scheduled, isEmpty);

      alarms.allow = true;
      await tester.tap(find.text(kMeetAlarmOff));
      await tester.pump();
      final a = alarms.scheduled.single;
      expect((a.id, a.at, a.title, a.body), (700005, DateTime(2027, 1, 15, 16, 45), '15분 뒤 다시 만나요', '17:00 츠타야에서 만나요'));
      expect(find.text(kMeetAlarmOn), findsOneWidget);

      await tester.tap(find.text(kMeetAlarmOn));
      await tester.pump();
      expect(alarms.cancelled, [700005]);
      expect(find.text(kMeetAlarmOff), findsOneWidget);
      await settle(tester);
    });

    testWidgets('오늘 다 돌았고 마지막 날이면 [여행 기록 영상 만들기]', (tester) async {
      fixClock(() => DateTime(2027, 1, 18, 20));
      final api = _api();
      final trip = api.serverTrip(1);
      for (final p in (trip['places']! as List).cast<Map<String, Object?>>()) {
        p['myVisit'] = 'visited';
      }
      await _trip(tester, api: api, query: '?tab=plan');
      expect(find.text(kTodayDoneText), findsOneWidget);
      expect(find.descendant(of: find.byType(TodayCard), matching: find.text('여행 기록 영상 만들기')), findsOneWidget);
    });

    testWidgets('여행이 끝나면 일정 탭 아래에 [여행 기록 영상 만들기]', (tester) async {
      fixClock(() => DateTime(2027, 1, 20, 10));
      await _trip(tester, query: '?tab=plan');
      expect(find.byType(TodayCard), findsNothing);
      final btn = find.widgetWithText(TButton, '여행 기록 영상 만들기');
      expect(btn, findsOneWidget);
      // 바닥 탭 막대 아래에 깔릴 수 있어 누르는 대신 버튼 동작을 부른다
      tester.widget<TButton>(btn).onPressed!();
      await settle(tester);
      expect(find.text(kRecapIntro), findsOneWidget);
    });
  });

  group('여행 기록 영상', () {
    testWidgets('메뉴에 줄 · [영상 만들기] → POST → 만드는 중 → 3초 뒤 다 됨(재생) → [저장·공유하기]가 mp4를 공유 시트로', (tester) async {
      ReelVideoStore.debugFetch = (url) async => File('recap.mp4');
      ReelPlayback.debugPlayer = (file) => FakeReelPlayer(file);
      final files = <({String path, String mime})>[];
      debugFileSharer = ({required path, required mimeType, required subject, origin}) async {
        files.add((path: path, mime: mimeType));
        return ShareResultStatus.success;
      };
      final api = _api();
      final app = await _trip(tester, api: api);
      unawaited(showTripMenu(app.rootContext, 1));
      await settle(tester);
      await tester.tap(find.text(kRecapTitle));
      await settle(tester);
      expect(find.text(kRecapIntro), findsOneWidget);
      expect(find.text('릴스 영상 3개로 만들어요 · 약 9초'), findsOneWidget);

      await tester.tap(find.text(kRecapMakeLabel));
      await _wrote(tester);
      expect((_writes(api).single.method, _writes(api).single.path), ('POST', '/trips/1/recap'));
      await tester.pump();
      expect(find.text(kRecapMakingText), findsOneWidget);
      expect(find.text(kRecapMakingSub), findsOneWidget);

      await tester.pump(kRecapPoll);
      await settle(tester);
      expect(find.text('3곳 · 9초 · 소리 없음'), findsOneWidget);
      expect(find.text(kRecapShareLabel), findsOneWidget);

      await tester.tap(find.text(kRecapShareLabel));
      await settle(tester);
      expect(files.single, (path: 'recap.mp4', mime: 'video/mp4'));
    });

    testWidgets('영상이 모자라면 버튼이 잠기고 까닭 한 줄', (tester) async {
      final api = _api()..recap = {...FakeApi.fromFixtures().recap, 'clips': 1};
      final app = await _trip(tester, api: api);
      unawaited(showRecapSheet(app.rootContext, 1));
      await settle(tester);
      expect(find.text('릴스 영상이 2개 이상 담기면 만들 수 있어요(지금 1개)'), findsOneWidget);
      await tester.tap(find.text(kRecapMakeLabel));
      await _wrote(tester);
      expect(_writes(api), isEmpty);
    });
  });

  group('공유 시트로 저장', () {
    testWidgets('/save?url=글 → 바로 저장 → 여행 줄을 누르면 담고 그 여행으로', (tester) async {
      final api = _api();
      final app = await pumpW3App(tester, api: api, location: '/trips');
      await app.go(saveSharePath('이거 가자 https://www.instagram.com/reel/NEWREEL01/?igsh=abc'));
      await settle(tester);
      expect(api.sharedSaves.single, '이거 가자 https://www.instagram.com/reel/NEWREEL01/?igsh=abc');
      expect(find.text(kShareSavedTitle), findsOneWidget);
      expect(find.text(kSharePickTrip), findsOneWidget);
      final newId = (api.serverSaves.first['id']! as int);

      await tester.tap(find.byKey(const ValueKey('share-trip-1')));
      await _wrote(tester);
      final add = _writes(api).last;
      expect((add.method, add.path), ('POST', '/trips/1/places'));
      expect((add.body! as Map)['saveIds'], [newId]);
      await settle(tester);
      expect(app.location, '/trips/1');
    });

    testWidgets('같은 릴스를 또 보내면 "이미 저장한 릴스예요" · 인스타 주소가 아니면 상태 화면', (tester) async {
      final api = _api();
      final app = await pumpW3App(tester, api: api, location: '/trips');
      await app.go(saveSharePath('https://www.instagram.com/reel/AGAIN0001/'));
      await settle(tester);
      await app.go('/trips');
      await settle(tester);
      await app.go(saveSharePath('https://www.instagram.com/reel/AGAIN0001/?igsh=x'));
      await settle(tester);
      expect(find.text(kShareAgainTitle), findsOneWidget);

      await app.go(saveSharePath('https://youtube.com/shorts/xyz'));
      await settle(tester);
      expect(find.text('저장할 수 없는 주소예요'), findsOneWidget);
      expect(find.text('인스타그램 릴스나 게시물을 공유해 주세요.'), findsOneWidget);
    });
  });

  group('카카오톡으로 보내기', () {
    testWidgets('키가 든 빌드: 함께하는 사람 시트에 실제 줄 → 초대 링크 카드 · 못 보내면 토스트', (tester) async {
      debugKakaoReady = true;
      final cards = <KakaoCard>[];
      var ok = true;
      debugKakaoSharer = (card) async {
        cards.add(card);
        return ok;
      };
      final app = await _trip(tester);
      unawaited(showMembersSheet(app.rootContext, 1));
      await settle(tester);
      expect(find.text('준비 중'), findsNothing);
      await tester.tap(find.text(kKakaoShareLabel));
      await tester.pump();
      expect(cards.single.title, endsWith('같이 계획해요'));
      expect(cards.single.url, startsWith('http'));
      expect(cards.single.button, '여행에 참여하기');

      ok = false;
      await tester.tap(find.text(kKakaoShareLabel));
      await tester.pump();
      expect(find.text(kKakaoFailText), findsOneWidget);
      await settle(tester);
    });

    testWidgets('키가 없는 빌드: 예전처럼 준비 중 줄', (tester) async {
      debugKakaoReady = false;
      final app = await _trip(tester);
      unawaited(showMembersSheet(app.rootContext, 1));
      await settle(tester);
      expect(find.text('카카오톡으로 보내기'), findsOneWidget);
      expect(find.text('준비 중'), findsOneWidget);
    });
  });
}
