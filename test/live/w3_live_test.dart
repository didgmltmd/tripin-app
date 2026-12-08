// W3 쓰기 흐름을 격리 백엔드 사본에서(명세 §10.5·§10.6): F1 [여행 만들기]가 보내는 몸통(Draft.toTripDraft)으로 만들고,
// addSaveId 담기(addPlacesToTrip)까지 — 목록(T3)·상세(T4 머리·할 일)·R4 여섯 줄·R5 초대 주소가 그 값으로 나오는지.
//   bash: 사본을 포트 3203에 띄운 뒤
//   flutter test test/live/w3_live_test.dart --dart-define=TRIPIN_LIVE=1 --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3203
//   --dart-define=W3_DEMO_JSON=D:/orca/tripin-app-work/backend-3203/data/demo.json
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/trip_new/draft.dart';
import 'package:tripin/features/trips/trips_logic.dart';
import 'package:tripin/util/todo.dart';

import 'live_harness.dart';

const _demoPath = String.fromEnvironment('W3_DEMO_JSON');

void main() {
  HttpOverrides.global = null;

  if (!kLive || _demoPath.isEmpty) {
    test('W3 격리 백엔드 시험(TRIPIN_LIVE·W3_DEMO_JSON 없음 — 건너뜀)', () {}, skip: '--dart-define=TRIPIN_LIVE=1 · W3_DEMO_JSON로 돌린다');
    return;
  }

  late LiveClient demo;
  late int saveId;

  setUpAll(() async {
    guardLiveOrigin();
    final j = (jsonDecode(File(_demoPath).readAsStringSync()) as Map).cast<String, Object?>();
    demo = LiveClient(sid: j['sid']! as String);
    await demo.container.read(sessionProvider.notifier).refresh();
  });

  tearDownAll(() => demo.dispose());

  test('1. 저장 목록 → 담을 저장 하나(장소 찾음)', () async {
    final saves = await demo.api.getSaves();
    final found = saves.where((s) => s.place.status == PlaceStatus.found).toList();
    expect(found, isNotEmpty);
    saveId = found.first.id;
  });

  test('2. F1 몸통 그대로 만들기(날짜·속도·숙소·취향) + addSaveId 담기 → 목록·상세·R4·R5', () async {
    const draft = Draft(
      cityTile: '후쿠오카',
      startDate: '2027-03-20',
      endDate: '2027-03-22',
      pace: 'relaxed',
      lodging: ' 하카타역 앞 ',
      tastes: ['맛집', '온천'],
      budget: '1일 1만엔',
    );
    final body = draft.toTripDraft();
    expect(body.title, '후쿠오카 3월 여행');
    final id = await demo.actions.createTrip(body);
    expect(id, greaterThan(0));
    final added = await demo.actions.addPlacesToTrip(id, [saveId]);
    expect(added, 1);

    // T3 목록: 정렬·발 줄
    final trips = await demo.api.getTrips();
    final t = trips.firstWhere((x) => x.id == id);
    expect(t.title, '후쿠오카 3월 여행');
    expect(tripFoot(t), '장소 1곳 · 1명');
    expect(sortTrips(trips, today: DateTime(2026, 12, 8)).map((x) => x.id), contains(id));

    // T4 상세: 머리·할 일(담은 곳은 아직 투표 안 함 → 투표 안 한 곳 1)
    final d = await demo.api.getTrip(id);
    expect(d.trip.isOwner, isTrue);
    expect(d.members, hasLength(1));
    expect(d.places.map((p) => p.save.id), [saveId]);
    final me = demo.session.user!;
    expect(countTodo(d, me, TodoId.unvoted), 1);
    expect(countTodo(d, me, TodoId.unassigned), 0, reason: '혼자인 여행은 담당 없는 준비물을 세지 않음');

    // R4 여섯 줄(서버가 돌려준 값으로)
    final lines = tripInfoLines(d.trip);
    expect(lines[0].value, '후쿠오카');
    expect(lines[1].value, '3월 20일 (토) – 3월 22일 (월) · 2박 3일');
    expect(lines[2].value, '여유롭게 · 하루 3곳');
    expect(lines[3].value, '하카타역 앞');
    expect(lines[4].value, '맛집, 온천');
    expect(lines[5].value, '1일 1만엔');

    // R5 초대 주소·제목
    expect(d.inviteUrl, contains('/join?t='));
    expect(membersTitle(d.members.length), '아직 나 혼자예요');
  });

  test('3. [아직 몰라요] — 날짜 없이 만들기 + 이름을 고친 여행', () async {
    const draft = Draft(cityText: '나가사키', title: '짬뽕 여행', titleTouched: true);
    final id = await demo.actions.createTrip(draft.toTripDraft());
    final d = await demo.api.getTrip(id);
    expect(d.trip.title, '짬뽕 여행');
    expect(d.trip.city, '나가사키');
    expect(d.trip.startDate, isNull);
    expect(tripInfoLines(d.trip)[1].value, isNull);
    expect(tripInfoLines(d.trip)[2].value, '적당히 · 하루 4곳');
  });

  test('4. 이미 담긴 저장을 다시 담으면 0곳(완료 보조 문구 addFailed)', () async {
    final trips = await demo.api.getTrips();
    final id = trips.firstWhere((x) => x.title == '후쿠오카 3월 여행').id;
    final added = await demo.actions.addPlacesToTrip(id, [saveId]);
    expect(added, 0);
  });
}
