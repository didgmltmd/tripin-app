// W1 쓰기 흐름 통합 시험(명세 §10.6 — 격리 백엔드 사본에서만): F2 초대 참여 · F3 릴스 옮기기 · F4 연결 코드.
//   flutter test test/live/w1_flows_live_test.dart --dart-define=TRIPIN_LIVE=1 --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3201
//     --dart-define=TRIPIN_DEMO_JSON=D:/orca/tripin-app-work/backend-3201/data/demo.json
// - TRIPIN_LIVE가 없으면 모두 건너뜀. 3100(공용 시연)·로컬 밖이면 시작 전에 실패(guardLiveOrigin).
// - 화면이 부르는 것과 같은 길(TripinActions·endpoints)로 부른다: joinTrip · getJoin · claimLink · getLink · issueConnectCode · connectStatus.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/models/models.dart';

import 'live_harness.dart';

const _demoPath = String.fromEnvironment('TRIPIN_DEMO_JSON');

Map<String, Object?> _demo() {
  if (_demoPath.isNotEmpty) {
    return (jsonDecode(File(_demoPath).readAsStringSync()) as Map).cast<String, Object?>();
  }
  return liveDemo();
}

void main() {
  HttpOverrides.global = null;
  final skip = kLive ? null : 'TRIPIN_LIVE=1일 때만(격리 백엔드 사본 필요)';
  late Map<String, Object?> demoJson;
  final clients = <LiveClient>[];

  Future<LiveClient> newUser(String nickname) async {
    final c = LiveClient();
    clients.add(c);
    await c.actions.signup(nickname);
    expect(c.session.user?.nickname, nickname);
    return c;
  }

  setUpAll(() {
    if (!kLive) return;
    guardLiveOrigin();
    demoJson = _demo();
  });

  tearDownAll(() {
    for (final c in clients) {
      c.dispose();
    }
  });

  test('F2 초대: 새 사용자가 getJoin(멤버 아님) → joinTrip → 여행 id · 다시 getJoin은 이미 멤버 · 여행 목록에 생김', () async {
    final demo = LiveClient(sid: demoJson['sid']! as String);
    clients.add(demo);
    final tripId = demoJson['tripId']! as int;
    final detail = await demo.api.getTrip(tripId);
    final token = Uri.parse(detail.inviteUrl).queryParameters['t']!;
    final me = await newUser('W1초대손님');
    final info = await me.api.getJoin(token);
    expect(info, isA<JoinInfo>());
    info as JoinInfo;
    expect(info.alreadyMember, isFalse);
    expect(info.members, isNot(contains('W1초대손님')));
    final joined = await me.actions.joinTrip(token);
    expect(joined, tripId);
    final again = await me.api.getJoin(token) as JoinInfo;
    expect(again.alreadyMember, isTrue);
    expect(again.members, contains('W1초대손님'));
    final trips = await me.api.getTrips();
    expect(trips.map((t) => t.id), contains(tripId));
    // 이미 멤버가 다시 참여해도 같은 id([여행 보기] 길)
    expect(await me.actions.joinTrip(token), tripId);
    // 없는 토큰은 invalid(X inviteInvalid)
    expect(await me.api.getJoin('W1-NOPE'), isA<JoinInvalid>());
  }, skip: skip);

  test('F3 옮기기: getLink(valid, saves) → claimLink 성공(moved ≥ 1) → 세션에 연결 · 저장에 생김 → 다시 옮기기 = used', () async {
    final token = demoJson['linkToken']! as String;
    final me = await newUser('W1옮기기');
    final info = await me.api.getLink(token);
    expect(info, isA<LinkValid>(), reason: '사본 토큰이 살아 있어야 함(§10.5 셋째 줄)');
    final valid = info as LinkValid;
    expect(valid.saves, isNotEmpty);
    final r = await me.actions.claimLink(token);
    expect(r, isA<ClaimOk>());
    final ok = r as ClaimOk;
    expect(ok.moved, greaterThanOrEqualTo(1));
    expect(me.session.links, isNotEmpty); // claim 뒤 세션 다시 확인(완료 linked 제목의 @아이디)
    final saves = await me.api.getSaves();
    for (final s in valid.saves) {
      expect(saves.map((x) => x.id), contains(s.id));
    }
    final again = await me.actions.claimLink(token);
    expect(again, isA<ClaimFail>());
    expect((again as ClaimFail).status, 'used'); // → X linkUsed
    final closed = await me.api.getLink(token);
    expect(closed, isA<LinkClosed>());
    expect(closed.status, 'used');
    expect(await me.api.getLink('W1-NOPE'), isA<LinkInvalid>());
  }, skip: skip);

  test('F4 연결 코드: 발급(TRIP-XXXX, 10분) → pending → 새로 발급하면 앞 코드는 invalid(다른 곳에서 새 코드)', () async {
    final me = await newUser('W1연결');
    final first = await me.api.issueConnectCode();
    expect(first.code, matches(RegExp(r'^TRIP-[A-Z0-9]{4}$')));
    final left = first.expiresAt - DateTime.now().millisecondsSinceEpoch;
    expect(left, inInclusiveRange(9 * 60 * 1000, 10 * 60 * 1000 + 5000));
    final st = await me.api.connectStatus(first.code, auth: ApiAuth.none);
    expect(st.status, 'pending');
    final second = await me.api.issueConnectCode();
    expect(second.code, isNot(first.code));
    expect((await me.api.connectStatus(second.code, auth: ApiAuth.none)).status, 'pending');
    expect((await me.api.connectStatus(first.code, auth: ApiAuth.none)).status, anyOf('invalid', 'expired'));
  }, skip: skip);
}
