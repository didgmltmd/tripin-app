// W4 쓰기 흐름을 격리 백엔드 사본(포트 3204, D:/orca/tripin-app-work/backend-3204)에서 끝까지(명세 §10.5·§10.6).
//   flutter test test/live/w4_live_test.dart --dart-define=TRIPIN_LIVE=1 --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3204
// 넘기며 투표(SM10) 되돌리기 = PUT null로 정확히 처음 상태 · 장소 탭 투표 바꾸기·취소 · R2 여러 곳 담기(담긴 수) · P4 빼기
// · T4c 준비물 추가 → 체크 → 담당(R7) → 이름(R9) → 담당 지우기 → 삭제(R8) · 일정 받기.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';

import 'live_harness.dart';

/// 격리 사본의 demo.json(사본 폴더는 이 작업 폴더 밖 — 원본 .dev에 쓰지 않으려고)
Map<String, Object?> _demo() {
  final port = Uri.parse(liveOrigin).port;
  for (final p in ['D:/orca/tripin-app-work/backend-$port/data/demo.json', '.dev/backend-$port/data/demo.json']) {
    final f = File(p);
    if (f.existsSync()) return (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();
  }
  return liveDemo();
}

void main() {
  HttpOverrides.global = null;

  if (!kLive) {
    test('W4 격리 백엔드 흐름(TRIPIN_LIVE 없음 — 건너뜀)', () {}, skip: '--dart-define=TRIPIN_LIVE=1로 돌린다');
    return;
  }

  late LiveClient demo;
  late int tripId;

  Future<TripDetail> detail(int id) => demo.cache.load<TripDetail>(ResKey.trip(id), force: true);

  setUpAll(() {
    guardLiveOrigin();
    final j = _demo();
    demo = LiveClient(sid: j['sid']! as String);
    tripId = (j['tripId'] as num?)?.toInt() ?? 1;
  });

  tearDownAll(() => demo.dispose());

  test('SM10 되돌리기: 투표 안 한 곳에 투표 → null이면 표·내 표가 정확히 처음 상태', () async {
    final d0 = await detail(tripId);
    final p0 = d0.places.firstWhere((p) => p.myVote == null);
    await demo.actions.castVote(tripId, p0.tripPlaceId, VoteValue.must);
    final d1 = await detail(tripId);
    final p1 = d1.places.firstWhere((p) => p.tripPlaceId == p0.tripPlaceId);
    expect(p1.myVote, VoteValue.must);
    expect(p1.votes.must, p0.votes.must + 1);
    await demo.actions.castVote(tripId, p0.tripPlaceId, null);
    final d2 = await detail(tripId);
    final p2 = d2.places.firstWhere((p) => p.tripPlaceId == p0.tripPlaceId);
    expect(p2.myVote, isNull);
    expect(p2.votes.toJson(), p0.votes.toJson());
  });

  test('장소 탭 투표: 바꾸기(좋아요 → 글쎄)·같은 칸 다시 = 취소', () async {
    final d0 = await detail(tripId);
    final p0 = d0.places.firstWhere((p) => p.myVote == null);
    await demo.actions.castVote(tripId, p0.tripPlaceId, VoteValue.like);
    await demo.actions.castVote(tripId, p0.tripPlaceId, VoteValue.dislike);
    var p = (await detail(tripId)).places.firstWhere((x) => x.tripPlaceId == p0.tripPlaceId);
    expect(p.myVote, VoteValue.dislike);
    expect(p.votes.like, p0.votes.like);
    expect(p.votes.dislike, p0.votes.dislike + 1);
    await demo.actions.castVote(tripId, p0.tripPlaceId, null);
    p = (await detail(tripId)).places.firstWhere((x) => x.tripPlaceId == p0.tripPlaceId);
    expect(p.myVote, isNull);
    expect(p.votes.toJson(), p0.votes.toJson());
  });

  test('R2 여러 곳 담기(담긴 수) → 저장 tripIds·여행 장소 수 · P4 빼기', () async {
    final saves = await demo.cache.load<List<Save>>(ResKey.saves, force: true);
    final places = [for (final s in saves) if (s.place.status != PlaceStatus.notPlace) s.id];
    expect(places.length, greaterThanOrEqualTo(2));
    final newTrip = await demo.actions.createTrip(const TripDraft(city: '도쿄', title: 'W4 시험 여행'));
    await demo.cache.load<TripDetail>(ResKey.trip(newTrip));
    final added = await demo.actions.addPlacesToTrip(newTrip, places.take(2).toList());
    expect(added, 2);
    final d = await detail(newTrip);
    expect(d.places.map((p) => p.save.id).toSet(), places.take(2).toSet());
    final s = demo.cache.peek<List<Save>>(ResKey.saves)!.firstWhere((x) => x.id == places.first);
    expect(s.tripIds, contains(newTrip));
    // 일정도 받아짐(장소 2곳 → 날 1개 이상)
    final plan = await demo.api.getPlan(newTrip);
    expect(plan.days, isNotEmpty);
    // P4 빼기
    await demo.actions.removeTripPlace(newTrip, d.places.first.tripPlaceId);
    final d2 = await detail(newTrip);
    expect(d2.places, hasLength(1));
  });

  test('T4c 준비물: 추가 → 체크 → 담당(R7) → 이름(R9) → 담당 지우기 → 삭제(R8)', () async {
    final d0 = await detail(tripId);
    final friend = d0.members.firstWhere((m) => m.id != demo.session.user?.id);
    final id = await demo.actions.addCheckItem(tripId, '  W4 우산  ', 'shared');
    var item = (await detail(tripId)).checklist.firstWhere((i) => i.id == id);
    expect(item.title, 'W4 우산');
    expect(item.done, isFalse);
    await demo.actions.toggleCheck(tripId, item);
    item = (await detail(tripId)).checklist.firstWhere((i) => i.id == id);
    expect(item.done, isTrue);
    expect(item.doneByName, isNotNull);
    await demo.actions.setAssignee(tripId, id, friend);
    item = (await detail(tripId)).checklist.firstWhere((i) => i.id == id);
    expect(item.assigneeId, friend.id);
    expect(item.assigneeName, friend.nickname);
    await demo.actions.renameCheck(tripId, id, 'W4 접는 우산');
    item = (await detail(tripId)).checklist.firstWhere((i) => i.id == id);
    expect(item.title, 'W4 접는 우산');
    await demo.actions.setAssignee(tripId, id, null);
    item = (await detail(tripId)).checklist.firstWhere((i) => i.id == id);
    expect(item.assigneeId, isNull);
    await demo.actions.deleteCheck(tripId, id);
    final d2 = await detail(tripId);
    expect(d2.checklist.any((i) => i.id == id), isFalse);
    expect(d2.checklist.length, d0.checklist.length);
  });

  test('내 준비물(personal) 추가·삭제', () async {
    final id = await demo.actions.addCheckItem(tripId, 'W4 여권 사본', 'personal');
    final item = (await detail(tripId)).checklist.firstWhere((i) => i.id == id);
    expect(item.scope, 'personal');
    await demo.actions.deleteCheck(tripId, id);
    expect((await detail(tripId)).checklist.any((i) => i.id == id), isFalse);
  });
}
