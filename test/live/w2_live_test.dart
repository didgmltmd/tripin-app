// W2 쓰기 흐름 통합 시험(명세 §10.6 — 격리 백엔드 사본에서만, testWidgets 없이 test()만).
//   flutter test test/live/w2_live_test.dart --dart-define=TRIPIN_LIVE=1 --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3202
// 화면이 부르는 쓰기를 화면과 같은 순서로: P5 담기(+ 같은 여행 다시 담기는 그대로) → V2 바닥 줄 판단(모든 여행에 담김)
// → P4 여행에서 빼기 → P3 이름 고치기 → M1 '캡션에서 찾은 이름으로 되돌리기'. 이름 고치기는 백엔드가 외부 위치 찾기를 한 번 부른다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';

import 'live_harness.dart';

/// 격리 사본의 demo.json(W2 사본 폴더 → 없으면 원본 .dev 복사본, 읽기만)
Map<String, Object?> _demo() {
  final port = Uri.parse(liveOrigin).port;
  for (final p in [
    'D:/orca/tripin-app-work/backend-$port/data/demo.json',
    '.dev/backend-$port/data/demo.json',
    'D:/orca/tripin-app/.dev/pristine-demo.json',
  ]) {
    final f = File(p);
    if (f.existsSync()) return (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();
  }
  throw StateError('demo.json이 없어요');
}

void main() {
  HttpOverrides.global = null;
  if (!kLive) {
    test('W2 격리 백엔드 통합 시험(TRIPIN_LIVE 없음 — 건너뜀)', () {}, skip: '--dart-define=TRIPIN_LIVE=1로 돌린다');
    return;
  }

  late LiveClient demo;
  late int newTrip;
  late Save a;
  late Save b;

  setUpAll(() {
    guardLiveOrigin();
    demo = LiveClient(sid: _demo()['sid']! as String);
  });
  tearDownAll(() => demo.dispose());

  test('준비: 시연 계정 저장 목록 + 담을 새 여행', () async {
    final saves = await demo.cache.load<List<Save>>(ResKey.saves);
    final found = saves.where((s) => s.place.status == PlaceStatus.found).toList();
    expect(found.length, greaterThanOrEqualTo(2));
    a = found[0];
    b = found[1];
    newTrip = await demo.actions.createTrip(
      const TripDraft(city: '도쿄', title: 'W2 담기 시험', startDate: '2027-04-01', endDate: '2027-04-02', pace: 'normal', tastes: ['맛집']),
    );
    await demo.cache.load<List<Trip>>(ResKey.trips, force: true);
  });

  test('P5 담기: addToTrip → 서버 저장의 tripIds·여행 장소 수가 바뀜 · 캐시도 같음', () async {
    await demo.actions.addToTrip(a.id, newTrip);
    final server = (await demo.api.getSaves()).firstWhere((s) => s.id == a.id);
    expect(server.tripIds, contains(newTrip));
    expect(demo.cache.peek<List<Save>>(ResKey.saves)!.firstWhere((s) => s.id == a.id).tripIds, contains(newTrip));
    final trips = await demo.api.getTrips();
    expect(trips.firstWhere((t) => t.id == newTrip).placeCount, 1);
  });

  test('V2 바닥 줄 판단: 모든 여행에 담김이면 [새 여행 만들어 담기] 조건이 참', () async {
    final trips = await demo.api.getTrips();
    final save = (await demo.api.getSaves()).firstWhere((s) => s.id == a.id);
    final ids = save.tripIds ?? const <int>[];
    final all = trips.isNotEmpty && trips.every((t) => ids.contains(t.id));
    expect(all, isTrue, reason: '시연 저장은 여행 1에도 담겨 있음 → 두 여행 모두');
  });

  test('P5 같은 여행 다시 담기: 오류 없이 그대로(장소 수 1)', () async {
    await demo.actions.addToTrip(a.id, newTrip);
    final trips = await demo.api.getTrips();
    expect(trips.firstWhere((t) => t.id == newTrip).placeCount, 1);
  });

  test('P4 여행에서 빼기: removeTripPlace → 서버 여행·저장에서 빠짐', () async {
    final detail = await demo.cache.load<TripDetail>(ResKey.trip(newTrip), force: true);
    final tp = detail.places.firstWhere((p) => p.save.id == a.id).tripPlaceId;
    await demo.actions.removeTripPlace(newTrip, tp);
    expect((await demo.api.getTrip(newTrip)).places.any((p) => p.tripPlaceId == tp), isFalse);
    expect((await demo.api.getSaves()).firstWhere((s) => s.id == a.id).tripIds, isNot(contains(newTrip)));
  });

  test('P3 이름 고치기 → M1 되돌리기: placeConfirmed가 생겼다 사라짐 · 다시 찾는 중 표시 켜졌다 꺼짐', () async {
    final named = await demo.actions.confirmPlace(b.id, '시부야 스카이 전망대');
    expect(named.placeConfirmed, '시부야 스카이 전망대');
    expect(demo.container.read(relocatingProvider).isRelocating(b.id), isTrue);
    final server = (await demo.api.getSaves()).firstWhere((s) => s.id == b.id);
    expect(server.placeConfirmed, '시부야 스카이 전망대');
    final back = await demo.actions.confirmPlace(b.id, null);
    expect(back.placeConfirmed, isNull);
    expect(demo.container.read(relocatingProvider).isRelocating(b.id), isFalse);
  });
}
