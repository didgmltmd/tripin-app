// ResourceCache(명세 §4.6): 같은 값 공유 · 세대 · applyServerData(toJson와toJson) · 받기 합치기 · 무효화 · 비우기.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/cache/resource_cache.dart';
import 'package:tripin/data/models/models.dart';

import '../support/clock.dart';

List<Save> savesFx() => asModelList(
      (jsonDecode(File('test/fixtures/api/saves.json').readAsStringSync()) as Map)['saves'],
      Save.fromJson,
    );
TripDetail tripFx() =>
    TripDetail.fromJson((jsonDecode(File('test/fixtures/api/trip_1.json').readAsStringSync()) as Map).cast());

void main() {
  test('put: 같은 id·같은 값 행은 이전 객체 그대로, 바뀐 행만 새 객체', () {
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null);
    final a = savesFx();
    cache.put(ResKey.saves, a);
    final b = savesFx();
    final changed = b[1].copyWith(title: '바뀐 제목');
    b[1] = changed;
    cache.put(ResKey.saves, b);
    final got = cache.peek<List<Save>>(ResKey.saves)!;
    expect(identical(got[0], a[0]), isTrue);
    expect(identical(got[1], changed), isTrue);
    expect(identical(got[2], a[2]), isTrue);
    // 전부 같으면 목록 자체도 이전 것
    cache.put(ResKey.saves, savesFx()..[1] = changed);
    expect(identical(cache.peek<List<Save>>(ResKey.saves), got), isTrue);
  });

  test('TripDetail 같은 값 공유: places·checklist·members 행 단위', () {
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null);
    final k = ResKey.trip(1);
    final d1 = tripFx();
    cache.put(k, d1);
    final d2 = tripFx();
    final p0 = d2.places[0].copyWith(myVote: VoteValue.dislike);
    cache.put(k, d2.copyWith(places: [p0, ...d2.places.skip(1)]));
    final got = cache.peek<TripDetail>(k)!;
    expect(identical(got.places[1], d1.places[1]), isTrue);
    expect(identical(got.checklist, d1.checklist), isTrue);
    expect(identical(got.members, d1.members), isTrue);
    expect(got.places[0].myVote, VoteValue.dislike);
    // 숙소·항공편도 다시 받은 값에 남고(떨어뜨리지 않음), 같은 값이면 이전 목록 그대로
    expect(got.stays.length, d1.stays.length);
    expect(identical(got.stays, d1.stays), isTrue);
    expect(identical(got.flights, d1.flights), isTrue);
  });

  test('TripDetail: 숙소·항공편만 바뀌어도 새 값으로 바뀐다(바뀐 줄만 새 객체)', () {
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null);
    final k = ResKey.trip(1);
    final d1 = tripFx();
    cache.put(k, d1);
    expect(d1.stays, isNotEmpty);
    expect(d1.flights.length, 3);

    // 숙소 이름만 바뀜
    final renamed = TripStay.fromJson({...d1.stays.first.toJson(), 'name': '시부야 호텔'});
    cache.put(k, tripFx().copyWith(stays: [renamed]));
    var got = cache.peek<TripDetail>(k)!;
    expect(identical(got, d1), isFalse);
    expect(got.stays.single.name, '시부야 호텔');
    expect(identical(got.flights, d1.flights), isTrue);
    expect(identical(got.places, d1.places), isTrue);

    // 내 오는 편이 지워지고 다른 사람 편은 그대로
    final fx = tripFx();
    cache.put(k, fx.copyWith(stays: [renamed], flights: [for (final f in fx.flights) if (!(f.userId == 1 && f.direction == 'depart')) f]));
    got = cache.peek<TripDetail>(k)!;
    expect([for (final f in got.flights) '${f.userId}:${f.direction}'], ['1:arrive', '2:arrive']);
    expect(identical(got.flights[0], d1.flights[0]), isTrue, reason: '안 바뀐 편은 이전 객체');

    // 모두 비면 빈 목록
    cache.put(k, tripFx().copyWith(stays: const [], flights: const []));
    got = cache.peek<TripDetail>(k)!;
    expect(got.stays, isEmpty);
    expect(got.flights, isEmpty);
  });

  test('applyServerData: toJson이 같으면 false(정수 3 와 3.0도 같음), 다르면 true', () {
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null);
    final plan = Plan.fromJson((jsonDecode(File('test/fixtures/api/plan_1.json').readAsStringSync()) as Map).cast());
    cache.put(ResKey.plan(1), plan);
    final again = Plan.fromJson((jsonDecode(File('test/fixtures/api/plan_1.json').readAsStringSync()) as Map).cast());
    expect(cache.applyServerData(ResKey.plan(1), again), isFalse);
    expect(identical(cache.peek<Plan>(ResKey.plan(1)), plan), isTrue);
    final changed = Plan(days: again.days.take(1).toList(), unplaced: again.unplaced, start: again.start, lodging: again.lodging);
    expect(cache.applyServerData(ResKey.plan(1), changed), isTrue);
  });

  test('beginWrite: 시작·끝 모두 세대가 오르고 끝나면 쓰기 중이 풀림(두 번 닫아도 한 번)', () {
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null);
    final k = ResKey.trip(1);
    expect(cache.writeGen(k), 0);
    final done = cache.beginWrite([k, ResKey.saves]);
    expect(cache.isWriting(k), isTrue);
    expect(cache.writeGen(k), 1);
    done();
    done();
    expect(cache.isWriting(k), isFalse);
    expect(cache.writeGen(k), 2);
    expect(cache.writeGen(ResKey.saves), 2);
  });

  test('load: 같은 키 진행 중이면 합침, force가 아니고 값이 있으면 바로 그 값', () async {
    var n = 0;
    final gate = Completer<void>();
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async {
      n += 1;
      await gate.future;
      return savesFx();
    });
    final a = cache.load<List<Save>>(ResKey.saves);
    final b = cache.load<List<Save>>(ResKey.saves);
    expect(cache.read<List<Save>>(ResKey.saves).fetching, isTrue);
    gate.complete();
    expect(identical(await a, await b), isTrue);
    expect(n, 1);
    await cache.load<List<Save>>(ResKey.saves);
    expect(n, 1);
    await cache.load<List<Save>>(ResKey.saves, force: true);
    expect(n, 2);
  });

  test('받기 실패: 데이터가 없으면 error 상태, 있으면 데이터 유지(오류는 조용히 남음)', () async {
    var fail = true;
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async {
      if (fail) throw const ApiError(0, ApiCode.offline, kOfflineText);
      return savesFx();
    });
    await expectLater(cache.load<List<Save>>(ResKey.saves), throwsA(isA<ApiError>()));
    expect(cache.read<List<Save>>(ResKey.saves).failed, isTrue);
    fail = false;
    await cache.load<List<Save>>(ResKey.saves, force: true);
    fail = true;
    await expectLater(cache.load<List<Save>>(ResKey.saves, force: true), throwsA(isA<ApiError>()));
    final s = cache.read<List<Save>>(ResKey.saves);
    expect(s.hasData, isTrue);
    expect(s.failed, isFalse);
  });

  test('hold: 진행 중 받기를 취소하고 낡은 응답은 캐시에 들어오지 않음', () async {
    final gate = Completer<void>();
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async {
      await gate.future;
      if (cancel?.isCancelled ?? false) throw const ApiError(0, ApiCode.aborted, '');
      return tripFx();
    });
    final k = ResKey.trip(1);
    final f = cache.load<TripDetail>(k);
    await cache.hold(k);
    gate.complete();
    await expectLater(f, throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.aborted)));
    expect(cache.peek<TripDetail>(k), isNull);
    expect(cache.read<TripDetail>(k).failed, isFalse);
  });

  test('invalidate: 구독 중인 키만 즉시 다시 받음(묶음 trip(*))', () async {
    final got = <ResKey>[];
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async {
      got.add(k);
      return tripFx();
    });
    final l = cache.listen(ResKey.trip(1));
    void cb() {}
    l.addListener(cb);
    cache.put(ResKey.trip(2), tripFx());
    await cache.invalidate(ResKeyPrefix.allTrips);
    expect(got, [ResKey.trip(1)]);
    l.removeListener(cb);
  });

  test('clearAll: 값을 비우고 진행 중 받기 결과도 버림, 구독자에게 알림', () async {
    final gate = Completer<void>();
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async {
      await gate.future;
      return savesFx();
    });
    cache.put(ResKey.trips, <Trip>[]);
    var notified = 0;
    final l = cache.listen(ResKey.trips)..addListener(() => notified += 1);
    final f = cache.load<List<Save>>(ResKey.saves, force: true);
    cache.clearAll();
    gate.complete();
    await expectLater(f, throwsA(isA<ApiError>()));
    expect(cache.peek<List<Save>>(ResKey.saves), isNull);
    expect(cache.peek<List<Trip>>(ResKey.trips), isNull);
    expect(notified, greaterThan(0));
    expect(l.value.data, isNull);
  });

  test('setData: 값이 없으면 아무것도 안 함, 같은 객체면 알림 없음', () {
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null);
    cache.setData<List<Save>>(ResKey.saves, (l) => throw StateError('불리면 안 됨'));
    cache.put(ResKey.saves, savesFx());
    var n = 0;
    cache.listen(ResKey.saves).addListener(() => n += 1);
    cache.setData<List<Save>>(ResKey.saves, (l) => l);
    expect(n, 0);
    cache.setData<List<Save>>(ResKey.saves, (l) => l.sublist(1));
    expect(n, 1);
    expect(cache.peek<List<Save>>(ResKey.saves)!.length, 5);
  });

  test('받기 알림: load 성공과 폴러 회차(emitPolled) 모두', () async {
    final seen = <ResKey>[];
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => savesFx());
    final off = cache.addFetchListener((k, d) => seen.add(k));
    await cache.load<List<Save>>(ResKey.saves);
    cache.emitPolled(ResKey.trip(1), null);
    expect(seen, [ResKey.saves, ResKey.trip(1)]);
    off();
    cache.emitPolled(ResKey.saves, null);
    expect(seen.length, 2);
  });

  test('수명(gcTime): 구독이 모두 풀린 뒤 앱 시계로 잰다 — 수명 안은 남고, 지나면 다음 접근 때 정리', () {
    var now = DateTime(2026, 12, 8, 12);
    fixClock(() => now);
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null, gcTime: const Duration(hours: 1));
    void listener() {}
    cache.listen(ResKey.saves).addListener(listener);
    cache.put(ResKey.saves, savesFx());
    cache.listen(ResKey.saves).removeListener(listener); // 여기서부터 쉬는 시간
    now = now.add(const Duration(minutes: 59));
    cache.listen(ResKey.trips); // 다음 접근 — 정리 판단
    expect(cache.peek<List<Save>>(ResKey.saves), isNotNull, reason: '수명 안');
    now = now.add(const Duration(minutes: 2));
    cache.listen(ResKey.trips);
    expect(cache.peek<List<Save>>(ResKey.saves), isNull, reason: '수명 1시간이 지나면 정리');
  });

  test('수명: 구독 중인 키는 시간이 지나도 남음 · 시계가 뒤로 가면 쉬던 키는 수명이 끝난 것', () {
    var now = DateTime(2026, 12, 8, 12);
    fixClock(() => now);
    final cache = ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) async => null, gcTime: const Duration(hours: 1));
    void listener() {}
    cache.listen(ResKey.saves).addListener(listener);
    cache.put(ResKey.saves, savesFx());
    cache.listen(ResKey.trip(1)).addListener(listener);
    cache.put(ResKey.trip(1), tripFx());
    cache.listen(ResKey.trip(1)).removeListener(listener);
    now = now.add(const Duration(hours: 5));
    cache.listen(ResKey.trips);
    expect(cache.peek<List<Save>>(ResKey.saves), isNotNull, reason: '구독 중');
    cache.put(ResKey.trip(1), tripFx());
    cache.listen(ResKey.trip(1)).addListener(listener);
    cache.listen(ResKey.trip(1)).removeListener(listener);
    now = now.subtract(const Duration(days: 1));
    cache.listen(ResKey.trips);
    expect(cache.peek<TripDetail>(ResKey.trip(1)), isNull, reason: '뒤로 간 시계에서 수명이 늘어나지 않음');
  });

  test('ResKey: 같음·디스크 이름·묶음', () {
    expect(ResKey.trip(3), ResKey.trip(3));
    expect(ResKey.trip(3) == ResKey.plan(3), isFalse);
    expect(ResKey.plan(7).diskName, 'plan_7');
    expect(ResKey.saves.diskName, 'saves');
    expect(ResKeyPrefix.allPlans.matches(ResKey.plan(2)), isTrue);
    expect(ResKeyPrefix.allPlans.matches(ResKey.trip(2)), isFalse);
  });
}
