// 모델 왕복(명세 §4.5): 고정 자료를 fromJson으로 읽고 toJson()이 원본과 값으로 같음(DeepCollectionEquality, 키 순서 무시).
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';

Map<String, Object?> fx(String rel) =>
    (jsonDecode(File('test/fixtures/api/$rel').readAsStringSync()) as Map).cast<String, Object?>();

const deep = DeepCollectionEquality();

void expectSame(Object? a, Object? b) {
  expect(deep.equals(a, b), isTrue, reason: '원본: ${jsonEncode(b)}\n결과: ${jsonEncode(a)}');
}

void main() {
  test('session·session_logged_out 왕복', () {
    for (final f in ['session.json', 'session_logged_out.json']) {
      final j = fx(f);
      expectSame(Session.fromJson(j).toJson(), j);
    }
    expect(Session.fromJson(fx('session.json')).user?.nickname, '지우');
    expect(Session.fromJson(fx('session_logged_out.json')).user, isNull);
  });

  test('saves 왕복 + tripIds는 GET /saves에만', () {
    for (final f in ['saves.json', 'hand/saves_unassigned.json', 'hand/saves_frames.json']) {
      final j = fx(f);
      final list = asModelList(j['saves'], Save.fromJson);
      expectSame({'saves': [for (final s in list) s.toJson()]}, j);
    }
    final saves = asModelList(fx('saves.json')['saves'], Save.fromJson);
    expect(saves.length, 6);
    expect(saves.every((s) => s.tripIds != null), isTrue);
    expect(saves.last.place.status, PlaceStatus.notPlace);
  });

  test('trips 왕복: memberCount·placeCount는 있고 isOwner는 없음', () {
    final j = fx('trips.json');
    final list = asModelList(j['trips'], Trip.fromJson);
    expectSame({'trips': [for (final t in list) t.toJson()]}, j);
    expect(list.first.isOwner, isNull);
    expect(list.first.toJson().containsKey('isOwner'), isFalse);
    expect(list.first.memberCount, 3);
  });

  test('trip_1 왕복: isOwner 있음, places[].save에는 tripIds 없음', () {
    final j = fx('trip_1.json');
    final d = TripDetail.fromJson(j);
    expectSame(d.toJson(), j);
    expect(d.trip.isOwner, isTrue);
    expect(d.trip.toJson().containsKey('memberCount'), isFalse);
    expect(d.places.every((p) => !p.save.toJson().containsKey('tripIds')), isTrue);
    expect(d.places.length, 9);
    expect(d.members.firstWhere((m) => m.isOwner).nickname, '지우');
  });

  test('plan_1 왕복(정수 모양 totalKm 3 와 3.0도 같음)', () {
    final j = fx('plan_1.json');
    final p = Plan.fromJson(j);
    expectSame(p.toJson(), j);
    expect(p.days.length, 4);
    expect(p.days.first.totalKm, 3.0);
    expect(p.start?.exact, isTrue);
  });

  test('흐름 응답 왕복: link·join·hand/link_valid', () {
    for (final f in ['link_expired.json', 'link_invalid.json', 'hand/link_valid.json']) {
      final j = fx(f);
      expectSame(LinkInfo.fromJson(j).toJson(), j);
    }
    expect(LinkInfo.fromJson(fx('link_expired.json')), isA<LinkClosed>());
    expect(LinkInfo.fromJson(fx('link_invalid.json')), isA<LinkInvalid>());
    final valid = LinkInfo.fromJson(fx('hand/link_valid.json')) as LinkValid;
    expect(valid.saves.length, 2);
    expect(valid.saves.first.frames.first, endsWith('?t=TEST_LINK'));
    for (final f in ['join_valid.json', 'join_invalid.json']) {
      final j = fx(f);
      expectSame(JoinResponse.fromJson(j).toJson(), j);
    }
    final info = JoinResponse.fromJson(fx('join_valid.json')) as JoinInfo;
    expect(info.owner, '지우');
    expect(info.members, ['지우', '민준', '서연']);
  });

  test('ClaimResult·ConnectCode·ConnectStatus 모양', () {
    final ok = {'ok': true, 'moved': 2, 'username': 'jiwoo.trip'};
    final fail = {'ok': false, 'status': 'used'};
    expectSame(ClaimResult.fromJson(ok).toJson(), ok);
    expectSame(ClaimResult.fromJson(fail).toJson(), fail);
    final code = {'code': 'ABC123', 'expiresAt': 1796698800000, 'account': null, 'deepLink': null};
    expectSame(ConnectCode.fromJson(code).toJson(), code);
    final st = {'status': 'pending', 'username': null};
    expectSame(ConnectStatus.fromJson(st).toJson(), st);
  });

  test('손 변형: no_location + placeGuess, myVote null, start null, 모르는 category zoo', () {
    final trip = fx('trip_1.json');
    final places = (trip['places']! as List).cast<Map<String, Object?>>();
    final p0 = jsonDecode(jsonEncode(places.first)) as Map<String, Object?>;
    final save = (p0['save']! as Map).cast<String, Object?>();
    final place = (save['place']! as Map).cast<String, Object?>();
    place['status'] = 'no_location';
    place['lat'] = null;
    place['lng'] = null;
    place['category'] = 'zoo';
    save['placeGuess'] = '어딘가 가게';
    p0['myVote'] = null;
    final tp = TripPlace.fromJson(p0);
    expectSame(tp.toJson(), p0);
    expect(tp.save.place.status, PlaceStatus.noLocation);
    expect(tp.save.place.category, PlaceCategory.other);
    expect(tp.save.place.rawCategory, 'zoo');
    expect(tp.save.place.hasCoord, isFalse);
    expect(tp.myVote, isNull);

    final plan = fx('plan_1.json')..['start'] = null;
    final pl = Plan.fromJson(plan);
    expect(pl.start, isNull);
    expectSame(pl.toJson(), plan);
  });

  test('없는 키·null·타입 틀림은 기본값, 필수 키가 없으면 FormatException', () {
    final s = Save.fromJson({'id': 3, 'title': 5, 'frames': 'x', 'place': null, 'duration': 'no'});
    expect(s.title, '');
    expect(s.frames, isEmpty);
    expect(s.place.status, PlaceStatus.analyzing);
    expect(s.duration, isNull);
    expect(() => Save.fromJson({'title': 'x'}), throwsFormatException);
    expect(() => User.fromJson({'id': 1}), throwsFormatException);
    expect(() => TripDetail.fromJson({'members': <Object?>[]}), throwsFormatException);
    expect(PlaceStatus.parse('weird'), PlaceStatus.analyzing);
    expect(PlaceCategory.parse(null), PlaceCategory.other);
    expect(VoteValue.parse('like'), VoteValue.like);
    expect(VoteValue.parse('nope'), isNull);
  });

  test('Votes.apply: 이전 표 빼고 새 표 더함(0 아래로 내려가지 않음)', () {
    const v = Votes(like: 1, dislike: 0, must: 2);
    expect(v.apply(VoteValue.like, VoteValue.must).toJson(), {'like': 0, 'dislike': 0, 'must': 3});
    expect(v.apply(VoteValue.dislike, null).toJson(), {'like': 1, 'dislike': 0, 'must': 2});
    expect(v.apply(null, VoteValue.dislike).toJson(), {'like': 1, 'dislike': 1, 'must': 2});
  });
}
