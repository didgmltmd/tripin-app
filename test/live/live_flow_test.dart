// 웹 기능 동등(명세 §1.3) 흐름을 격리 백엔드 사본에서 끝까지(명세 §10.6).
// 새 닉네임 가입 → 세션 → (시연 sid) 저장 목록 → 여행 만들기 → 장소 담기(여럿·하나) → 투표·바꾸기·취소 → 장소 빼기
// → 준비물 추가·체크·담당·이름·삭제 → 이름 확정·되돌리기 → 초대 정보·다른 사용자로 참여 → 연결 코드 발급·상태
// → 링크 정보(valid + saves) → 옮기기 성공 → 같은 토큰 다시 = used → 로그아웃(sid 지워짐).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';

import 'live_harness.dart';

void main() {
  HttpOverrides.global = null;

  if (!kLive) {
    test('격리 백엔드 통합 시험(TRIPIN_LIVE 없음 — 건너뜀)', () {}, skip: '--dart-define=TRIPIN_LIVE=1로 돌린다');
    return;
  }

  late LiveClient fresh; // 새로 가입한 사람
  late LiveClient demo; // 시연 계정(지우)
  late Map<String, Object?> demoJson;
  late int tripId;
  late TripDetail detail;
  late String inviteToken;
  final nickname = '앱시험${DateTime.now().millisecondsSinceEpoch % 100000}';

  setUpAll(() {
    guardLiveOrigin();
    demoJson = liveDemo();
    fresh = LiveClient();
    demo = LiveClient(sid: demoJson['sid']! as String);
  });

  tearDownAll(() {
    fresh.dispose();
    demo.dispose();
  });

  Future<TripDetail> serverTrip(LiveClient c, int id) => c.api.getTrip(id);

  test('1. 새 닉네임 가입 → set-cookie sid 저장 → 세션에 그 사람', () async {
    final u = await fresh.actions.signup(nickname);
    expect(u.nickname, nickname);
    expect(fresh.sids.value, isNotNull);
    expect(fresh.session.user?.id, u.id);
    expect((await fresh.api.getSession()).user?.nickname, nickname);
  });

  test('2. 시연 sid로 세션·저장 목록', () async {
    final s = await demo.api.getSession();
    expect(s.user?.nickname, '지우');
    await demo.container.read(sessionProvider.notifier).refresh();
    final saves = await demo.cache.load<List<Save>>(ResKey.saves);
    expect(saves.length, greaterThanOrEqualTo(6));
    expect(saves.where((x) => x.place.status == PlaceStatus.found).length, greaterThanOrEqualTo(5));
  });

  test('3. 여행 만들기 → 목록에 생김', () async {
    tripId = await demo.actions.createTrip(
      const TripDraft(city: '도쿄', title: '앱 통합 시험 여행', startDate: '2027-03-01', endDate: '2027-03-03', pace: 'normal', tastes: ['맛집']),
    );
    expect(tripId, greaterThan(0));
    final trips = await demo.cache.load<List<Trip>>(ResKey.trips, force: true);
    final t = trips.firstWhere((x) => x.id == tripId);
    expect(t.title, '앱 통합 시험 여행');
    expect(t.placeCount, 0);
  });

  test('4. 장소 담기: 여럿(addPlacesToTrip) + 하나(addToTrip)', () async {
    await demo.cache.load<TripDetail>(ResKey.trip(tripId));
    final found = demo.cache.peek<List<Save>>(ResKey.saves)!.where((s) => s.place.status == PlaceStatus.found).toList();
    final added = await demo.actions.addPlacesToTrip(tripId, [found[0].id, found[1].id, found[2].id]);
    expect(added, 3);
    expect(demo.cache.peek<TripDetail>(ResKey.trip(tripId))!.places.length, 3, reason: '캐시가 있어 다시 받음');
    await demo.actions.addToTrip(found[3].id, tripId);
    final saves = demo.cache.peek<List<Save>>(ResKey.saves)!;
    expect(saves.firstWhere((s) => s.id == found[3].id).tripIds, contains(tripId));
    expect(demo.cache.peek<List<Trip>>(ResKey.trips)!.firstWhere((t) => t.id == tripId).placeCount, 4);
    detail = await serverTrip(demo, tripId);
    expect(detail.places.length, 4);
  });

  test('5. 투표: 좋아요 → 꼭 → 취소(줄이 마지막 값으로 끝남)', () async {
    await demo.cache.load<TripDetail>(ResKey.trip(tripId), force: true);
    final tp = detail.places.first.tripPlaceId;
    await demo.actions.castVote(tripId, tp, VoteValue.like);
    expect((await serverTrip(demo, tripId)).places.firstWhere((p) => p.tripPlaceId == tp).myVote, VoteValue.like);
    final a = demo.actions.castVote(tripId, tp, VoteValue.must);
    final b = demo.actions.castVote(tripId, tp, null);
    expect(identical(a, b), isTrue);
    await b;
    final p = (await serverTrip(demo, tripId)).places.firstWhere((x) => x.tripPlaceId == tp);
    expect(p.myVote, isNull);
    expect(p.votes.toJson(), {'like': 0, 'dislike': 0, 'must': 0});
    await demo.actions.castVote(tripId, tp, VoteValue.must);
    expect((await serverTrip(demo, tripId)).places.firstWhere((x) => x.tripPlaceId == tp).votes.must, 1);
  });

  test('6. 장소 빼기', () async {
    final tp = detail.places.last.tripPlaceId;
    final saveId = detail.places.last.save.id;
    await demo.actions.removeTripPlace(tripId, tp);
    final now = await serverTrip(demo, tripId);
    expect(now.places.any((p) => p.tripPlaceId == tp), isFalse);
    expect(demo.cache.peek<TripDetail>(ResKey.trip(tripId))!.places.any((p) => p.tripPlaceId == tp), isFalse);
    final saves = await demo.api.getSaves();
    expect(saves.firstWhere((s) => s.id == saveId).tripIds, isNot(contains(tripId)));
  });

  test('7. 준비물: 추가 → 체크 → 담당 → 이름 → 담당 지우기 → 삭제', () async {
    final id = await demo.actions.addCheckItem(tripId, '  보조배터리  ', 'shared');
    ChecklistItem item(TripDetail d) => d.checklist.firstWhere((i) => i.id == id);
    var d = await serverTrip(demo, tripId);
    expect(item(d).title, '보조배터리');
    await demo.actions.toggleCheck(tripId, item(demo.cache.peek<TripDetail>(ResKey.trip(tripId))!));
    d = await serverTrip(demo, tripId);
    expect(item(d).done, isTrue);
    expect(item(d).doneByName, '지우');
    final me = d.members.firstWhere((m) => m.nickname == '지우');
    await demo.actions.setAssignee(tripId, id, me);
    d = await serverTrip(demo, tripId);
    expect(item(d).assigneeId, me.id);
    await demo.actions.renameCheck(tripId, id, '보조배터리 2개');
    d = await serverTrip(demo, tripId);
    expect(item(d).title, '보조배터리 2개');
    await demo.actions.setAssignee(tripId, id, null);
    d = await serverTrip(demo, tripId);
    expect(item(d).assigneeId, isNull);
    await demo.actions.deleteCheck(tripId, id);
    d = await serverTrip(demo, tripId);
    expect(d.checklist.any((i) => i.id == id), isFalse);
  });

  test('8. 이름 확정 → 되돌리기(외부 위치 찾기 1회)', () async {
    final first = demo.cache.peek<List<Save>>(ResKey.saves)!.firstWhere((s) => s.place.status == PlaceStatus.found);
    final named = await demo.actions.confirmPlace(first.id, '규카츠 모토무라 시부야점');
    expect(named.placeConfirmed, '규카츠 모토무라 시부야점');
    expect(named.tripIds, isNotNull, reason: 'saves 쪽 tripIds 보존');
    expect(demo.container.read(relocatingProvider).isRelocating(first.id), isTrue);
    final back = await demo.actions.confirmPlace(first.id, null);
    expect(back.placeConfirmed, isNull);
    expect(demo.container.read(relocatingProvider).isRelocating(first.id), isFalse);
  });

  test('9. 초대 정보 GET → 다른 사용자로 참여', () async {
    inviteToken = Uri.parse(detail.inviteUrl).queryParameters['t']!;
    final mine = await demo.api.getJoin(inviteToken);
    expect(mine, isA<JoinInfo>().having((j) => j.alreadyMember, 'alreadyMember', isTrue));
    final info = await fresh.api.getJoin(inviteToken);
    expect(info, isA<JoinInfo>().having((j) => j.alreadyMember, 'alreadyMember', isFalse));
    expect((info as JoinInfo).owner, '지우');
    final joined = await fresh.actions.joinTrip(inviteToken);
    expect(joined, tripId);
    final trips = await fresh.api.getTrips();
    expect(trips.any((t) => t.id == tripId), isTrue);
    expect((await fresh.api.getJoin('nope')), isA<JoinInvalid>());
  });

  test('10. 연결 코드 발급 → 상태 pending', () async {
    final code = await fresh.api.issueConnectCode();
    expect(code.code, isNotEmpty);
    expect(code.expiresAt, greaterThan(DateTime.now().millisecondsSinceEpoch));
    final st = await fresh.api.connectStatus(code.code, auth: ApiAuth.none);
    expect(st.status, 'pending');
  });

  test('11. 링크 정보 valid + saves → 옮기기 성공 → 다시 옮기기 = used', () async {
    final token = demoJson['linkToken']! as String;
    final info = await fresh.api.getLink(token);
    expect(info, isA<LinkValid>(), reason: '사본에서 만료를 미뤘으므로 expired는 통과가 아님');
    final valid = info as LinkValid;
    expect(valid.saves, isNotEmpty);
    final before = (await fresh.api.getSaves()).length;
    final r = await fresh.actions.claimLink(token);
    expect(r, isA<ClaimOk>());
    expect((r as ClaimOk).moved, greaterThanOrEqualTo(1));
    final after = await fresh.api.getSaves();
    expect(after.length, before + r.moved);
    expect(after.map((s) => s.id), containsAll(valid.saves.map((s) => s.id)));
    final again = await fresh.actions.claimLink(token);
    expect(again, isA<ClaimFail>().having((x) => x.status, 'status', 'used'));
    expect(await fresh.api.getLink('nope'), isA<LinkInvalid>());
  });

  test('12. 로그아웃 → sid 지워짐 · 세션 비움 · 서버도 로그아웃', () async {
    await fresh.actions.signOut();
    expect(fresh.sids.value, isNull);
    expect(fresh.session.user, isNull);
    expect((await fresh.api.getSession()).user, isNull);
    await expectLater(fresh.api.getSaves(auth: ApiAuth.none), throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.unauthorized)));
  });
}
