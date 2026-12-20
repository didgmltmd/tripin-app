// 따로 다니는 시간 · 동선 공유 · 공유 동선 화면 · 일정 탭의 따로 다니는 구간 줄과 다른 여행자 동선.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/route/route_screen.dart';
import 'package:tripin/features/trip/more/more_logic.dart';
import 'package:tripin/features/trip/more/share_sheet.dart';
import 'package:tripin/features/trip/more/split_sheets.dart';
import 'package:tripin/features/trip/tabs/plan_parts.dart' show DaySplitLine;
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/platform/share.dart';
import 'package:tripin/ui/widgets/segmented.dart';

import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, {FakeApi? api, String query = ''}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips');
  await app.go('/trips/1$query');
  return app;
}

List<FakeCall> _writes(FakeApi api) => [for (final c in api.calls) if (c.method != 'GET') c];

Future<void> _wrote(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  final restore = debugTextSharer;
  tearDown(() {
    debugTextSharer = restore;
    debugResetTripMenu();
  });

  test('딥링크 tripin://r/<slug> → /routes/<slug> · 잘못된 꼴은 모르는 주소', () {
    expect(deepLinkLocation(Uri.parse('tripin://r/abcd1234')), '/routes/abcd1234');
    expect(deepLinkLocation(Uri.parse('tripin://r/a b')), kUnknownRoutePath);
    expect(deepLinkLocation(Uri.parse('tripin://r')), kUnknownRoutePath);
    expect(deepLinkNeedsLogin('/routes/abcd1234'), isFalse, reason: '미리 보기는 로그인 없이');
  });

  test('글자: 구간 제목 · 묶음 · 날짜 목록 · 일정 줄 · 공유 상태', () {
    expect(splitTitle('2027-01-15', '13:00', '17:00'), '1월 15일 (금) 13:00–17:00');
    const groups = [
      SplitGroup(no: 1, members: [(id: 1, nickname: '지우'), (id: 2, nickname: '민준')]),
      SplitGroup(no: 2, members: [(id: 3, nickname: '서연')]),
    ];
    expect(splitGroupsText(groups), 'A 지우·민준 / B 서연');
    expect(tripDays('2027-01-30', '2027-02-02'), ['2027-01-30', '2027-01-31', '2027-02-01', '2027-02-02']);
    expect(tripDays(null, null), isEmpty);
    expect(tripDays('2027-01-01', null), ['2027-01-01']);
    const sp = PlanSplit(splitId: 1, start: '13:00', end: '17:00', meetName: '츠타야', groups: [
      (no: 1, memberIds: [1, 2], arriveMeet: '16:50', lateMin: 0, stopCount: 2),
      (no: 2, memberIds: [3], arriveMeet: '17:05', lateMin: 5, stopCount: 1),
    ]);
    expect(daySplitText(sp, me: 1, names: {1: '지우', 2: '민준', 3: '서연'}), '13:00–17:00 따로 다녀요 · 나는 A(지우·민준) · 17:00 츠타야에서 만나요');
    expect(shareStatusText(const RouteShare(slug: 's')), '링크를 받은 사람만 봐요');
    expect(shareStatusText(const RouteShare(slug: 's', wantsPublic: true, pending: 1, agreed: 1)), '공개를 기다리는 중 · 멤버 동의 1/2');
    expect(shareStatusText(const RouteShare(slug: 's', visibility: 'public')), '공개 · 다른 여행자도 찾아보고 가져갈 수 있어요');
  });

  testWidgets('여행 메뉴: 따로 다니는 시간·동선 공유가 실제 줄 · 준비 중은 여행 삭제만', (tester) async {
    final app = await _trip(tester);
    unawaited(showTripMenu(app.rootContext, 1));
    await settle(tester);
    expect(find.text(kSplitsTitle), findsOneWidget);
    expect(find.text(kShareTitle), findsOneWidget);
    expect(find.text('준비 중'), findsOneWidget);
  });

  testWidgets('따로 다니는 시간: 제안 [만들기] → POST(source suggested) · 만든 줄 · 누르면 지우기', (tester) async {
    final api = _api()
      ..splitSuggestions = [
        {
          'kind': 'early_arrival',
          'date': '2027-01-15',
          'start': '12:30',
          'end': '16:00',
          'groups': [[1], [2, 3]],
          'meet': {'name': '시부야역', 'lat': 35.658, 'lng': 139.7016, 'tripPlaceId': null},
          'reasonText': '지우님이 먼저 도착해요',
        },
      ];
    final app = await _trip(tester, api: api);
    unawaited(showSplitsSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('지우님이 먼저 도착해요'), findsOneWidget);
    expect(find.text('아직 없어요. 아래 버튼으로 만들어 보세요.'), findsOneWidget);
    await tester.tap(find.text('만들기'));
    await _wrote(tester);
    final post = _writes(api).single;
    expect(post.path, '/trips/1/splits');
    expect(post.body, {
      'date': '2027-01-15',
      'start': '12:30',
      'end': '16:00',
      'meet': {'name': '시부야역', 'lat': 35.658, 'lng': 139.7016},
      'groups': [[1], [2, 3]],
      'source': 'suggested',
    });
    await settle(tester);
    expect(find.text('1월 15일 (금) 12:30–16:00'), findsWidgets);
    expect(find.textContaining('A 지우 / B 민준·서연'), findsOneWidget);

    api.calls.clear();
    await tester.tap(find.textContaining('A 지우 / B 민준·서연'));
    await settle(tester);
    await tester.tap(find.text('지우기'));
    await settle(tester);
    expect(_writes(api).single.toString(), startsWith('DELETE /trips/1/splits/'));
  });

  testWidgets('따로 다니는 시간 만들기: 날짜 칩 · 기본 나는 A 나머지는 B · 만날 곳 · POST 본문', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showAddSplit(app.rootContext, 1));
    await settle(tester);
    expect(find.text('1/15 (금)'), findsOneWidget);
    expect(find.text('13:00'), findsOneWidget);
    expect(find.text('17:00'), findsOneWidget);
    final segs = tester.widgetList<Segmented>(find.byType(Segmented)).toList();
    expect([for (final s in segs) s.index], [0, 1, 1]);
    await tester.tap(find.text('1/16 (토)'));
    await tester.pump();
    await tester.tap(find.text('만들기'));
    await _wrote(tester);
    final post = _writes(api).single;
    final body = post.body! as Map;
    expect(body['date'], '2027-01-16');
    expect(body['start'], '13:00');
    expect(body['end'], '17:00');
    expect(body['groups'], [[1], [2, 3]]);
    expect((body['meet'] as Map).keys, ['tripPlaceId']);
    expect(find.text('따로 다니는 시간을 만들었어요'), findsOneWidget);
  });

  testWidgets('따로 다니는 시간 만들기: 모두 한 묶음이면 만들기 꺼짐 + 안내', (tester) async {
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showAddSplit(app.rootContext, 1));
    await settle(tester);
    for (final m in ['민준', '서연']) {
      await tester.tap(find.descendant(of: find.byKey(ValueKey('split-member-${m == '민준' ? 2 : 3}')), matching: find.text('A')));
      await tester.pump();
    }
    await tester.ensureVisible(find.text('A와 B에 한 명 이상씩 넣어 주세요.'));
    expect(find.text('A와 B에 한 명 이상씩 넣어 주세요.'), findsOneWidget);
    await tester.tap(find.text('만들기'));
    await _wrote(tester);
    expect(_writes(api), isEmpty);
  });

  testWidgets('일정 탭: 그날 따로 다니는 구간 줄(나의 묶음 · 만날 곳 · 늦는 묶음) · 누르면 시트', (tester) async {
    final api = _api();
    final days = (api.serverPlan(1)['days']! as List).cast<Map<String, Object?>>();
    days[0]['segments'] = [
      {'kind': 'together', 'start': '10:00', 'end': '13:00', 'stopIds': <Object?>[]},
      {
        'kind': 'split',
        'splitId': 5,
        'start': '13:00',
        'end': '17:00',
        'meet': {'name': '츠타야', 'lat': 35.66, 'lng': 139.7},
        'groups': [
          {'no': 1, 'memberIds': [1, 2], 'stops': <Object?>[], 'arriveMeet': '16:50', 'lateMin': 0, 'warnings': <Object?>[]},
          {'no': 2, 'memberIds': [3], 'stops': <Object?>[], 'arriveMeet': '17:10', 'lateMin': 10, 'warnings': ['cannot_meet']},
        ],
      },
    ];
    await _trip(tester, api: api, query: '?tab=plan');
    await settle(tester);
    expect(find.text('13:00–17:00 따로 다녀요 · 나는 A(지우·민준) · 17:00 츠타야에서 만나요 · 늦는 묶음이 있어요'), findsOneWidget);
    await tester.tap(find.byType(DaySplitLine));
    await settle(tester);
    expect(find.text('몇 시간 나눠 다니고 정한 곳에서 다시 만나요. 일정이 묶음마다 따로 짜여요.'), findsOneWidget);
  });

  testWidgets('동선 공유(방장): 없으면 [링크 만들기] → POST link · 공유 상태 · 링크 보내기 · 공개로 바꾸기 · 끊기', (tester) async {
    final shared = <String>[];
    debugTextSharer = ({required text, required subject, origin}) async {
      shared.add(text);
      return ShareResultStatus.success;
    };
    final api = _api();
    final app = await _trip(tester, api: api);
    unawaited(showShareSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text(kShareIntro), findsOneWidget);
    await tester.tap(find.text('링크 만들기'));
    await _wrote(tester);
    expect(_writes(api).single.body, {'visibility': 'link'});
    await settle(tester);
    expect(find.text('링크를 받은 사람만 봐요'), findsOneWidget);
    await tester.tap(find.text('링크 보내기'));
    await settle(tester);
    expect(shared.single, '도쿄 먹방 3박 4일 동선이에요\nhttps://tripin.example/r/trip1slug');

    api.calls.clear();
    await tester.tap(find.text('공개로 바꾸기'));
    await _wrote(tester);
    expect(_writes(api).single.body, {'visibility': 'public'});
    await settle(tester);
    expect(find.text('공개를 기다리는 중 · 멤버 동의 0/2'), findsOneWidget);

    api.calls.clear();
    await tester.tap(find.text('공유 끊기'));
    await settle(tester);
    await tester.tap(find.text('끊기'));
    await settle(tester);
    expect(_writes(api).single.toString(), startsWith('DELETE /routes/trip1slug'));
    expect(find.text('링크 만들기'), findsOneWidget);
  });

  testWidgets('동선 공유(멤버): 공개 동의를 기다리면 동의 버튼 · PUT consent', (tester) async {
    final api = _api()
      ..share = {
        'slug': 'trip1slug',
        'url': 'https://tripin.example/r/trip1slug',
        'visibility': 'link',
        'wantsPublic': true,
        'consents': {'pending': 2, 'agreed': 0, 'declined': 0},
        'myConsent': 'pending',
        'cloneCount': null,
      };
    (api.serverTrip(1)['trip']! as Map)['isOwner'] = false;
    final app = await _trip(tester, api: api);
    unawaited(showShareSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('공유 끊기'), findsNothing);
    await tester.tap(find.text('동의해요'));
    await _wrote(tester);
    expect(_writes(api).single.body, {'agree': true});
  });

  testWidgets('공유 동선 화면: 제목·보조·날마다 정류장 · 가져오기 → 여행 고르기 → clone → 그 여행으로', (tester) async {
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.push(sharedRoutePath('abcd1234', recId: 31));
    await settle(tester);
    expect(find.text('도쿄 2일 동선 · 4곳'), findsOneWidget);
    expect(find.text('도쿄 · 2일 · 4곳 · 다녀온 동선 · 12명이 가져갔어요'), findsOneWidget);
    expect(find.text('1일차 · 시부야 · 2.4km'), findsOneWidget);
    expect(find.text('식당 · 75분 머묾 · 걸어서 8분'), findsOneWidget);
    await tester.tap(find.text('내 여행에 가져오기'));
    await settle(tester);
    expect(find.text('어느 여행에 담을까요?'), findsOneWidget);
    await tester.tap(find.text('도쿄 먹방 3박 4일'));
    await _wrote(tester);
    final post = _writes(api).single;
    expect(post.path, '/routes/abcd1234/clone');
    expect(post.body, {'tripId': 1, 'recId': 31});
    expect(find.text('4곳을 담았어요'), findsOneWidget);
    await settle(tester);
    expect(app.location, '/trips/1');
  });

  testWidgets('공유 동선 화면: ⋯ 신고하기(이유) · 끊긴 링크는 안내', (tester) async {
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.push(sharedRoutePath('abcd1234'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('동선 메뉴'));
    await settle(tester);
    await tester.tap(find.text('신고하기'));
    await settle(tester);
    await tester.tap(find.text('광고·스팸이에요'));
    await _wrote(tester);
    expect(_writes(api).single.body, {'reason': 'spam'});

    api.sharedRoutes['gone1234'] = {'status': 'revoked'};
    await app.push(sharedRoutePath('gone1234'));
    await settle(tester);
    expect(find.text('공유가 끊긴 동선이에요'), findsOneWidget);
    expect(find.text('내 여행에 가져오기'), findsNothing);
  });

  testWidgets('일정 탭: 다른 여행자 동선 줄 · 누르면 공유 동선 화면(rec)', (tester) async {
    final api = _api()
      ..routeSuggestions = [
        {'slug': 'abcd1234', 'routeId': 7, 'title': '도쿄 2일 동선 · 4곳', 'dayCount': 2, 'stopCount': 4, 'visited': true, 'score': 0.8, 'reason': '취향이 비슷해요', 'overlapCount': 2},
      ];
    final app = await _trip(tester, api: api, query: '?tab=plan');
    await settle(tester);
    await tester.scrollUntilVisible(find.text('다른 여행자의 도쿄 동선'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('취향이 비슷해요 · 겹치는 곳 2곳 · 다녀온 동선'), findsOneWidget);
    await Scrollable.ensureVisible(tester.element(find.text('도쿄 2일 동선 · 4곳')), alignment: 0.4);
    await settle(tester);
    await tester.tap(find.text('도쿄 2일 동선 · 4곳'));
    await settle(tester);
    final screen = tester.widget<RouteScreen>(find.byType(RouteScreen));
    expect(screen.slug, 'abcd1234');
    expect(screen.recId, 31);
    expect(app, isNotNull);
  });
}
