// 기기 저장(Prefs)·디스크 캐시·오프라인·보류 표시·세션·할 일·바뀜 비교.
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/cache/disk_cache.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/offline.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/data/relocating.dart';
import 'package:tripin/util/diff.dart';
import 'package:tripin/util/prefs.dart';
import 'package:tripin/util/todo.dart';

import '../support/fake_api.dart';

void main() {
  test('Prefs: 키 표(§4.10)와 로그아웃 정리', () async {
    final p = Prefs.memory();
    expect(p.placesView, 'list');
    p.placesView = 'map';
    expect(p.placesView, 'map');
    p.setTripTab(3, 'check');
    expect(p.tripTab(3), 'check');
    p.lastSignedIn = true;
    p.lastUserId = 7;
    p.connectCode = const ConnectCodeMemo(userId: 7, code: 'ABC', expiresAt: 1);
    await Future<void>.delayed(Duration.zero);
    expect(p.connectCode?.code, 'ABC');
    await p.clearOnSignOut();
    expect(p.tripTab(3), isNull);
    expect(p.lastUserId, isNull);
    expect(p.connectCode, isNull);
    expect(p.placesView, 'map', reason: '보기 설정은 남김');
    expect(p.lastSignedIn, isTrue, reason: 'lastSignedIn은 세션이 바꿈');
  });

  test('DiskCache: 500ms 모아 쓰기 · 같은 사용자만 읽기 · 지우기', () async {
    final dir = await Directory.systemTemp.createTemp('tripin_disk_');
    try {
      final disk = DiskCache(supportDir: () async => dir, cacheDir: () async => dir, debounce: const Duration(milliseconds: 10));
      final saves = asModelList(FakeApi.fromFixtures().serverSaves, Save.fromJson);
      disk.scheduleWrite(ResKey.saves, encodeModel(saves), userId: 1);
      disk.scheduleWrite(ResKey.session, {'user': {'id': 1, 'nickname': '지우'}}, userId: 1);
      disk.scheduleWrite(ResKey.trips, <Object?>[], userId: null);
      await disk.flush();
      expect(await disk.readBody(ResKey.saves, userId: 2), isNull);
      final first = await disk.preload(1, timeout: const Duration(seconds: 2));
      expect((first[ResKey.saves]! as List<Save>).length, saves.length);
      expect((first[ResKey.session]! as Session).user?.nickname, '지우');
      expect(first.containsKey(ResKey.trips), isFalse);
      expect(DiskCache.fileName(ResKey.trip(1)), endsWith('.json'));
      await disk.clearResponses();
      expect(await disk.readBody(ResKey.saves, userId: 1), isNull);
      disk.dispose();
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('OfflineState: connectivity none → 켬, 살아나면 끄지 않고 다시 연결 시도 알림', () {
    final o = OfflineState();
    var retries = 0;
    o.onRetry(() => retries += 1);
    o.handleConnectivity([ConnectivityResult.none]);
    expect(o.isOffline, isTrue);
    o.handleConnectivity([ConnectivityResult.wifi]);
    expect(o.isOffline, isTrue);
    expect(retries, 1);
    o.set(false);
    o.handleConnectivity([ConnectivityResult.wifi]);
    expect(retries, 1, reason: '온라인일 때는 알리지 않음');
  });

  test('Relocating: 서명이 바뀌면 풀림, 12초면 풀림', () {
    fakeAsync((fa) {
      final r = Relocating();
      final s = Save.fromJson(FakeApi.fromFixtures().serverSaves.first);
      r.start(s);
      expect(r.isRelocating(s.id), isTrue);
      final moved = s.copyWith(place: Place.fromJson({...s.place.toJson(), 'lat': 1.0}));
      r.check(ResKey.saves, [moved]);
      expect(r.isRelocating(s.id), isFalse);
      r.start(s);
      fa.elapse(const Duration(seconds: 12));
      expect(r.isRelocating(s.id), isFalse);
      r.dispose();
    });
  });

  test('세션: 실패를 로그아웃으로 뭉개지 않음, clearSession은 사람 정보만', () async {
    final api = FakeApi.fromFixtures();
    final prefs = Prefs.memory();
    final c = ProviderContainer(overrides: fakeDataOverrides(api, prefs: prefs));
    addTearDown(c.dispose);
    final s = c.read(sessionProvider.notifier);
    expect(c.read(sessionProvider).status, SessionStatus.idle);
    expect(await s.refresh(), SessionStatus.ok);
    expect(c.read(sessionProvider).user?.nickname, '지우');
    expect(prefs.lastSignedIn, isTrue);
    expect(prefs.lastUserId, 1);
    api.offlineMode = true;
    expect(await s.refresh(), SessionStatus.offline);
    expect(c.read(sessionProvider).user?.id, 1);
    api.offlineMode = false;
    s.clearSession();
    expect(c.read(sessionProvider).user, isNull);
    expect(c.read(sessionProvider).features.places, 'osm');
    expect(s.expectSignedIn(), isFalse);
  });

  test('공급자: savesProvider가 처음 구독될 때 받고, 캐시 변화를 따라감', () async {
    final api = FakeApi.fromFixtures();
    final c = ProviderContainer(overrides: fakeDataOverrides(api));
    addTearDown(c.dispose);
    final sub = c.listen(savesProvider, (a, b) {});
    expect(sub.read().loading, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(sub.read().data?.length, 6);
    expect(c.read(mySaveProvider(1)), MySave.yes);
    expect(c.read(mySaveProvider(3)), MySave.no);
    final trip = c.listen(tripProvider(0), (a, b) {});
    expect(trip.read().loading, isTrue);
    expect(api.calls.where((x) => x.path.startsWith('/trips/')), isEmpty, reason: 'id <= 0이면 받지 않음');
    api.failNext('GET', '/trips/77', status: 404, error: '여행을 찾을 수 없어요');
    final missing = c.listen(tripProvider(77), (a, b) {});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(missing.read().error?.code, ApiCode.notFound);
    sub.close();
    trip.close();
    missing.close();
  });

  test('할 일: 투표 안 한 곳 · 내가 맡은 것 · 담당 없는 준비물(2명 이상일 때만)', () {
    final d = TripDetail.fromJson(FakeApi.fromFixtures().serverTrip(1));
    const me = User(id: 1, nickname: '지우');
    final todos = computeTodos(d, me);
    expect(todos.map((t) => t.id), everyElement(isIn(TodoId.values)));
    expect(countTodo(d, me, TodoId.unvoted), d.places.where((p) => p.myVote == null).length);
    final solo = d.copyWith(members: d.members.take(1).toList());
    expect(countTodo(solo, me, TodoId.unassigned), 0);
    expect(todoLabel(TodoId.unvoted, 2), '투표 안 한 곳 2');
  });

  test('diffById: 추가·삭제·바뀜·순서', () {
    final a = asModelList(FakeApi.fromFixtures().serverSaves, Save.fromJson);
    final b = [a[1], a[0].copyWith(title: '바뀜'), ...a.skip(2).take(3)];
    final r = diffById<Save>(a, b, (s) => s.id, saveSig);
    expect(r.added, isEmpty);
    expect(r.removed.map((s) => s.id), [a.last.id]);
    expect(r.changed.map((s) => s.id), [a[0].id]);
    expect(r.same, isFalse);
    expect(diffById<Save>(a, a, (s) => s.id, saveSig).same, isTrue);
  });
}
