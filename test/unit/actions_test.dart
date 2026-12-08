// 쓰기 동작 전부(명세 §1.3·§4.8)를 FakeApi로: 낙관적 갱신 · 실패 되돌림 · 투표 줄 순서 · 다시 받기.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/sid_store.dart';
import 'package:tripin/data/cache/resource_cache.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/util/prefs.dart';

import '../support/fake_api.dart';

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeApi api;
  late ProviderContainer c;
  late ResourceCache cache;
  late TripinActions actions;
  late Prefs prefs;
  var signedOutUi = 0;

  TripDetail trip() => cache.peek<TripDetail>(ResKey.trip(1))!;
  TripPlace tp(int id) => trip().places.firstWhere((p) => p.tripPlaceId == id);
  ChecklistItem item(int id) => trip().checklist.firstWhere((i) => i.id == id);
  Save save(int id) => cache.peek<List<Save>>(ResKey.saves)!.firstWhere((s) => s.id == id);
  Trip tripRow(int id) => cache.peek<List<Trip>>(ResKey.trips)!.firstWhere((t) => t.id == id);

  setUp(() async {
    api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
    prefs = Prefs.memory({Prefs.kLastUserId: '1', '${Prefs.kTripTabPrefix}1': 'plan'});
    signedOutUi = 0;
    c = ProviderContainer(
      overrides: [
        ...fakeDataOverrides(api, prefs: prefs),
        signOutUiProvider.overrideWithValue(() async => signedOutUi += 1),
      ],
    );
    cache = c.read(cacheProvider);
    await c.read(sessionProvider.notifier).refresh();
    await cache.load<List<Save>>(ResKey.saves);
    await cache.load<List<Trip>>(ResKey.trips);
    await cache.load<TripDetail>(ResKey.trip(1));
    actions = c.read(actionsProvider);
    api.calls.clear();
  });

  tearDown(() => c.dispose());

  group('투표', () {
    test('즉시 반영 → PUT 한 번', () async {
      final f = actions.castVote(1, 7, VoteValue.like);
      await settle();
      expect(tp(7).myVote, VoteValue.like);
      expect(tp(7).votes.like, 2);
      await f;
      expect(api.calls.where((x) => x.method == 'PUT').map((x) => x.body), [
        {'value': 'like'},
      ]);
      expect((api.serverTrip(1)['places']! as List).cast<Map<String, Object?>>().firstWhere((p) => p['tripPlaceId'] == 7)['myVote'], 'like');
    });

    test('빠르게 여러 번: PUT은 한 번에 하나씩, 마지막에 고른 값으로 끝남', () async {
      final gates = <Completer<void>>[];
      api.gate = (m, p) async {
        if (m != 'PUT') return;
        final g = Completer<void>();
        gates.add(g);
        await g.future;
      };
      final f1 = actions.castVote(1, 7, VoteValue.like);
      await settle();
      expect(tp(7).myVote, VoteValue.like);
      final f2 = actions.castVote(1, 7, VoteValue.must);
      expect(identical(f1, f2), isTrue, reason: '같은 줄은 같은 Future');
      expect(tp(7).myVote, VoteValue.must);
      expect(tp(7).votes.toJson(), {'like': 1, 'dislike': 0, 'must': 1});
      unawaited(actions.castVote(1, 7, null));
      expect(tp(7).myVote, isNull);
      expect(gates.length, 1, reason: '두 번째 PUT은 첫 PUT이 끝나야 감');
      gates[0].complete();
      await settle();
      expect(gates.length, 2);
      gates[1].complete();
      await f1;
      expect(api.calls.where((x) => x.method == 'PUT').map((x) => x.body), [
        {'value': 'like'},
        {'value': null},
      ]);
      expect(tp(7).myVote, isNull);
    });

    test('실패하면 줄 시작 값으로 되돌리고 던짐', () async {
      api.failNext('PUT', '/trips/1/places/7/vote', status: 500);
      final before = tp(7).votes.toJson();
      await expectLater(actions.castVote(1, 7, VoteValue.dislike), throwsA(isA<ApiError>()));
      expect(tp(7).myVote, isNull);
      expect(tp(7).votes.toJson(), before);
    });
  });

  group('준비물', () {
    test('추가: 응답 id로 목록 끝, 제목 trim + 60자', () async {
      final long = '  ${'가' * 70}  ';
      final id = await actions.addCheckItem(1, long, 'personal');
      final last = trip().checklist.last;
      expect(last.id, id);
      expect(last.title.length, 60);
      expect(last.scope, 'personal');
      expect(last.done, isFalse);
    });

    test('체크: 즉시 done·doneByName(내 닉네임), 실패하면 되돌림', () async {
      expect(item(2).done, isFalse);
      final f = actions.toggleCheck(1, item(2));
      await settle();
      expect(item(2).done, isTrue);
      expect(item(2).doneByName, '지우');
      await f;
      api.failNext('PATCH', '/checklist/2', status: 500);
      await expectLater(actions.toggleCheck(1, item(2)), throwsA(isA<ApiError>()));
      expect(item(2).done, isTrue);
      expect(item(2).doneByName, '지우');
    });

    test('삭제: 즉시 빼고, 실패하면 같은 자리에 되살림', () async {
      final idx = trip().checklist.indexWhere((i) => i.id == 2);
      final hold = Completer<void>();
      api.gate = (m, p) async {
        if (m == 'DELETE') await hold.future;
      };
      api.failNext('DELETE', '/checklist/2', status: 500);
      final f = expectLater(actions.deleteCheck(1, 2), throwsA(isA<ApiError>()));
      await settle();
      expect(trip().checklist.any((i) => i.id == 2), isFalse, reason: '응답 전에 이미 빠짐');
      hold.complete();
      await f;
      expect(trip().checklist.indexWhere((i) => i.id == 2), idx);
      api.gate = null;
      await actions.deleteCheck(1, 2);
      expect(trip().checklist.any((i) => i.id == 2), isFalse);
    });

    test('담당 정하기·지우기, 이름 바꾸기(응답 뒤)', () async {
      final minjun = trip().members.firstWhere((m) => m.nickname == '민준');
      await actions.setAssignee(1, 2, minjun);
      expect(item(2).assigneeId, minjun.id);
      expect(item(2).assigneeName, '민준');
      expect(api.calls.last.body, {'assigneeId': minjun.id});
      await actions.setAssignee(1, 2, null);
      expect(item(2).assigneeId, isNull);
      expect(api.calls.last.body, {'assigneeId': null});
      await actions.renameCheck(1, 2, '  새 이름  ');
      expect(item(2).title, '새 이름');
      api.failNext('PATCH', '/checklist/2', status: 400, error: '항목을 입력해 주세요');
      await expectLater(
        actions.renameCheck(1, 2, 'x'),
        throwsA(isA<ApiError>().having((e) => e.message, 'msg', '항목을 입력해 주세요')),
      );
      expect(item(2).title, '새 이름');
    });
  });

  group('담기·빼기', () {
    Future<int> newTrip() async {
      final id = await actions.createTrip(const TripDraft(city: '교토', title: '교토 산책'));
      await cache.load<List<Trip>>(ResKey.trips, force: true);
      return id;
    }

    test('addToTrip: saves.tripIds 추가 + trips.placeCount += added', () async {
      final id = await newTrip();
      expect(tripRow(id).placeCount, 0);
      await actions.addToTrip(9, id);
      expect(save(9).tripIds, contains(id));
      expect(tripRow(id).placeCount, 1);
    });

    test('addToTrip 실패는 던지고 아무것도 바꾸지 않음', () async {
      final id = await newTrip();
      api.failNext('POST', '/trips/$id/places', status: 500);
      await expectLater(actions.addToTrip(9, id), throwsA(isA<ApiError>()));
      expect(save(9).tripIds, isNot(contains(id)));
      expect(tripRow(id).placeCount, 0);
    });

    test('addPlacesToTrip: 실제로 담긴 수 + 여행 상세 캐시가 있으면 다시 받음', () async {
      final id = await newTrip();
      await cache.load<TripDetail>(ResKey.trip(id));
      api.calls.clear();
      final n = await actions.addPlacesToTrip(id, [9, 1, 9999]);
      expect(n, 2);
      expect(tripRow(id).placeCount, 2);
      expect(cache.peek<TripDetail>(ResKey.trip(id))!.places.length, 2);
      expect(api.calls.any((x) => x.method == 'GET' && x.path == '/trips/$id'), isTrue);
      expect(save(1).tripIds, containsAll([1, id]));
    });

    test('removeTripPlace: 응답 뒤 그 장소 제거 + tripIds·placeCount 고침', () async {
      final p = trip().places.firstWhere((x) => x.save.id == 1);
      final before = tripRow(1).placeCount!;
      await actions.removeTripPlace(1, p.tripPlaceId);
      expect(trip().places.any((x) => x.tripPlaceId == p.tripPlaceId), isFalse);
      expect(save(1).tripIds, isNot(contains(1)));
      expect(tripRow(1).placeCount, before - 1);
    });
  });

  group('이름 확정', () {
    test('응답 save로 saves·열린 trip:*를 교체(saves의 tripIds 보존) + 위치 다시 찾는 중', () async {
      final r = await actions.confirmPlace(1, '규카츠 모토무라 시부야점 본점');
      expect(r.tripIds, [1]);
      expect(save(1).placeConfirmed, '규카츠 모토무라 시부야점 본점');
      expect(save(1).tripIds, [1]);
      final inTrip = trip().places.firstWhere((p) => p.save.id == 1).save;
      expect(inTrip.placeConfirmed, '규카츠 모토무라 시부야점 본점');
      expect(inTrip.tripIds, isNull);
      expect(c.read(relocatingProvider).isRelocating(1), isTrue);
      await actions.confirmPlace(1, null);
      expect(c.read(relocatingProvider).isRelocating(1), isFalse);
      expect(save(1).placeConfirmed, isNull);
    });

    test('위치 다시 찾는 중: 받기 3회면 풀림', () async {
      await actions.confirmPlace(1, '새 이름');
      final r = c.read(relocatingProvider);
      for (var i = 0; i < 2; i++) {
        await cache.load<List<Save>>(ResKey.saves, force: true);
        expect(r.isRelocating(1), isTrue);
      }
      await cache.load<List<Save>>(ResKey.saves, force: true);
      expect(r.isRelocating(1), isFalse);
    });
  });

  group('만들기·참여·옮기기·가입·로그아웃', () {
    test('createTrip → id, 서버에 생김', () async {
      final id = await actions.createTrip(const TripDraft(city: '오사카', title: '오사카 먹방', tastes: ['맛집']));
      final trips = await cache.load<List<Trip>>(ResKey.trips, force: true);
      expect(trips.any((t) => t.id == id && t.title == '오사카 먹방'), isTrue);
    });

    test('joinTrip → tripId', () async {
      expect(await actions.joinTrip('TEST_INVITE'), 1);
      await expectLater(actions.joinTrip('nope'), throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.notFound)));
    });

    test('claimLink: 성공 → 옮긴 수 + saves 다시 받음, 두 번째는 ClaimFail(used)', () async {
      final r = await actions.claimLink('TEST_LINK');
      expect(r, isA<ClaimOk>().having((x) => x.moved, 'moved', 2));
      await settle();
      final again = await actions.claimLink('TEST_LINK');
      expect(again, isA<ClaimFail>().having((x) => x.status, 'status', 'used'));
      final saves = await cache.load<List<Save>>(ResKey.saves, force: true);
      expect(saves.length, 8);
    });

    test('signup: 빈 닉네임은 400 문구 그대로, 성공하면 세션이 새 사용자', () async {
      await expectLater(
        actions.signup('   '),
        throwsA(isA<ApiError>().having((e) => e.message, 'msg', '닉네임은 1~20자로 입력해 주세요')),
      );
      final u = await actions.signup('  새 친구 ');
      expect(u.nickname, '새 친구');
      expect(c.read(sessionProvider).user?.id, u.id);
      // 사용자가 바뀌면 캐시를 비움
      expect(cache.peek<List<Save>>(ResKey.saves), isNull);
    });

    test('signOut: sid 지움 · 캐시·세션 비움 · 기기 설정 정리 · 화면 정리 한 번', () async {
      await api.setSid('SID1');
      await actions.signOut();
      expect((api.sids as MemorySidStore).value, isNull);
      expect(c.read(sessionProvider).user, isNull);
      expect(cache.peek<TripDetail>(ResKey.trip(1)), isNull);
      expect(prefs.lastUserId, isNull);
      expect(prefs.tripTab(1), isNull);
      expect(prefs.lastSignedIn, isFalse);
      expect(signedOutUi, 1);
    });
  });

  test('내 저장(MySave): 캐시가 없으면 unknown, 있으면 yes/no', () {
    expect(actions.mySaveState(1), MySave.yes);
    expect(actions.mySaveState(3), MySave.no);
    cache.clearAll();
    expect(actions.mySaveState(1), MySave.unknown);
    expect(mineOrUnknown(MySave.no), isFalse);
    expect(mineOrUnknown(MySave.unknown), isNull);
  });
}
