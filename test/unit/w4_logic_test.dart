// W4 순수 계산: 장소 탭 순서 · 일정 문구(이동 줄·자유 시간·알림·지도 앱 주소·일정에 없는 곳) · SM12 경로 비율 · R2 후보 · R7 제목 조사.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/trip/tabs/common_parts.dart';
import 'package:tripin/features/trip/tabs/places_parts.dart';
import 'package:tripin/features/trip/tabs/plan_parts.dart';
import 'package:tripin/features/trip/tabs/plan_tab.dart';
import 'package:tripin/features/trip/trip_contexts.dart';
import 'package:tripin/features/trip/trip_sheets_w4.dart';
import 'package:tripin/ui/widgets/badge.dart';

Map<String, Object?> _fx(String rel) => (jsonDecode(File('test/fixtures/$rel').readAsStringSync()) as Map).cast<String, Object?>();

void main() {
  final detail = TripDetail.fromJson(_fx('api/trip_1.json'));
  final plan = Plan.fromJson(_fx('api/plan_1.json'));
  final saves = [for (final s in _fx('api/saves.json')['saves']! as List) Save.fromJson((s as Map).cast<String, Object?>())];

  test('장소 탭 순서: 꼭×3 + 좋아요 − 글쎄, 같으면 담은 시각 최근 순(웹 sortIds)', () {
    final order = sortTripPlaceIds(detail.places);
    final byId = {for (final p in detail.places) p.tripPlaceId: p};
    for (var i = 1; i < order.length; i++) {
      final a = byId[order[i - 1]]!, b = byId[order[i]]!;
      expect(placeScore(a) >= placeScore(b), isTrue);
      if (placeScore(a) == placeScore(b)) expect(a.addedAt >= b.addedAt, isTrue);
    }
    expect(order.length, 9);
    expect(placeScore(byId[order.first]!), 7);
  });

  test('행 메타·배지(웹 rowMeta·rowBadge)', () {
    final p8 = detail.places.firstWhere((p) => p.tripPlaceId == 8);
    expect(tripRowMeta(p8, false), '쇼핑 · 긴자 · 서연님이 담음 · 銀座 伊東屋 本店');
    expect(tripRowMeta(p8, null), '쇼핑 · 긴자 · 銀座 伊東屋 本店');
    expect(tripRowBadge(const Votes(must: 3), 3), isNotNull);
    expect(tripRowBadge(const Votes(like: 1, dislike: 1), 3), isNotNull);
    expect(tripRowBadge(const Votes(like: 2), 3), isNull);
    // 방장 결정이 투표 배지보다 먼저
    expect((tripRowBadge(const Votes(must: 3), 3, decision: 'exclude')! as TBadge).label, '방장이 뺌');
    expect((tripRowBadge(const Votes(), 3, decision: 'include')! as TBadge).label, '방장이 꼭 넣음');
  });

  test('이동 줄·자유 시간·합계 글자(웹 travelText·freeTimeText)', () {
    final d0 = plan.days[0];
    expect(legText(plan, 0, d0.stops[0]), '숙소에서 출발 · 걸어서 3분 · 0.2km');
    expect(legText(plan, 1, d0.stops[1]), '대중교통 17분 · 1.4km');
    expect(totalKmText(d0), '이동 약 3km');
    expect(totalKmText(plan.days[1]), '이동 약 6.8km');
    // 3일차: 후운지 12:15 떠나 13분 이동 → 오모이데요코초 18:00 = 5시간 32분 빔
    final d2 = plan.days[2];
    expect(freeTimeText(d2.stops[0], d2.stops[1]), '자유 시간 5시간 32분');
    expect(freeTimeText(null, d2.stops[0]), isNull);
    const noStart = Plan(days: []);
    expect(legText(noStart, 0, d0.stops[0]), isNull);
    expect(travelText(const PlanStop(id: 1, travelMin: 5, distanceKm: 0, mode: 'transit')), '대중교통 5분');
  });

  test('일정 머리 줄 알림(웹 planAlert 우선순위)', () {
    expect(planAlert(detail, plan, true), '동선을 다시 짜는 중이에요');
    expect(planAlert(detail, plan, false), isNull);
    expect(planAlert(detail, const Plan(days: [PlanDay(index: 0)]), false), '날짜가 없어 1일로 나눠 봤어요');
    expect(
      planAlert(detail, const Plan(days: [PlanDay(index: 0, date: '2027-01-15')], start: PlanStart(lat: 1, lng: 1)), false),
      '숙소 위치를 못 찾아 시내 중심에서 출발해요',
    );
    expect(planAlert(detail, const Plan(days: [PlanDay(index: 0, date: '2027-01-15')]), false), '출발점이 없어 투표가 많은 곳부터 이어 짰어요');
    expect(planAlert(detail, const Plan(unplaced: [Unplaced(id: 1, reason: 'analyzing'), Unplaced(id: 2, reason: 'analyzing')]), false),
        '2곳은 아직 위치를 찾는 중이에요');
  });

  test('지도 앱 주소: 정류장 2곳 미만 · 경유지 3곳 넘음이면 null(웹 routeUrl, 터치 한도 3)', () {
    final url = planRouteUrl(plan, plan.days[0])!;
    final u = Uri.parse(url);
    expect(u.host, 'www.google.com');
    expect(u.queryParameters['api'], '1');
    expect(u.queryParameters['origin'], '35.6575,139.7031');
    expect(u.queryParameters['waypoints']!.split('|').length, 2);
    expect(planRouteUrl(plan, const PlanDay(index: 0, stops: [PlanStop(id: 1)])), isNull);
    final many = PlanDay(index: 0, stops: [for (var i = 0; i < 6; i++) PlanStop(id: i + 1, lat: 35, lng: 139)]);
    expect(planRouteUrl(plan, many), isNull);
  });

  test('일정에 없는 곳: 찾는 중 제외 + 말없이 빠진 숙소(웹 offPlan)', () {
    final p = Plan(days: plan.days, start: plan.start, unplaced: const [
      Unplaced(id: 3, name: 'x', reason: 'no_room'),
      Unplaced(id: 4, name: 'y', reason: 'analyzing'),
      Unplaced(id: 5, name: 'z', reason: 'no_location'),
    ]);
    final out = offPlan(detail, p);
    expect([for (final o in out) o.id], [3, 5]);
    expect(out.first.meta, '일정이 꽉 찼어요 · 투표가 많은 곳부터 넣었어요');
    expect(out.last.meta, '위치를 못 찾았어요');
    expect(out.first.name, '후글렌 도쿄');
  });

  test('SM12 경로 비율: 누적 길이 ÷ 전체 길이(출발점 포함), 0 → 1로 늘어남', () {
    final route = dayRoute(plan, plan.days[0])!;
    final fr = routeFractions(route, hasStart: true, stops: 3);
    expect(fr.length, 3);
    expect(fr.last, closeTo(1, 1e-9));
    expect(fr[0] > 0 && fr[0] < fr[1] && fr[1] < fr[2], isTrue);
    // 숙소에서 첫 정류장은 0.2km, 그 뒤 1.4km씩 — 첫 비율이 작다
    expect(fr[0], lessThan(0.2));
    expect(routeFractions(const [LatLngLite(1, 1), LatLngLite(1, 1)], hasStart: false, stops: 2), [0.0, 0.0]);
    final pts = dayPoints(plan, plan.days[0], '호텔');
    expect(pts.first.id, kStayPinId);
    expect([for (final p in pts.skip(1)) p.num], [1, 2, 3]);
  });

  test('R2 후보: not_place·이미 담긴 곳 제외, 여행 도시 → 도시 모름 → 다른 도시(최신순)', () {
    Save mk(int id, String? city, int at, {String status = 'found', List<int> trips = const []}) => Save.fromJson({
          'id': id,
          'title': 's$id',
          'createdAt': at,
          'tripIds': trips,
          'place': {'status': status, 'city': city, 'category': 'cafe'},
        });
    final list = [
      mk(1, '오사카', 10),
      mk(2, '도쿄', 5),
      mk(3, null, 50),
      mk(4, '도쿄', 20),
      mk(5, '도쿄', 30, status: 'not_place'),
      mk(6, '도쿄', 40, trips: [1]),
      mk(7, '도쿄', 60),
    ];
    final c = pickCandidates(list, 1, {7}, '도쿄');
    expect([for (final s in c.list) s.id], [4, 2, 3, 1]);
    expect(c.total, 6);
    expect(pickSubText(c), '저장한 장소 6곳 중 4곳을 담을 수 있어요');
    expect(pickCandidates(saves, 1, const {}, '도쿄').list, isEmpty);
  });

  test('R7 제목 조사는 괄호 앞 낱말에(웹 topicParticle)', () {
    expect(assigneeTitle('여권 (유효기간 6개월 이상)'), '여권 (유효기간 6개월 이상)은 누가 챙길까요?');
    expect(assigneeTitle('돼지코 (110V 어댑터)'), '돼지코 (110V 어댑터)는 누가 챙길까요?');
    expect(assigneeTitle('상비약'), '상비약은 누가 챙길까요?');
    expect(assigneeTitle('우산'), '우산은 누가 챙길까요?');
  });

  test('도장 날짜·일차 칩 글자', () {
    expect(checkStampDate('2027-01-15'), '2027.01.15');
    expect(checkStampDate(null), isNull);
    expect(daySub(plan.days[0], short: true), '1/15 (금)');
    expect(daySub(plan.days[0], short: false), '1월 15일 (금)');
    expect(daySub(const PlanDay(index: 0, stops: [PlanStop(id: 1), PlanStop(id: 2)]), short: true), '2곳');
  });

  test('일정 서명: 장소 서명은 투표에 안 바뀌고, 투표 서명은 바뀜', () {
    final a = planSig(detail);
    final voted = detail.copyWith(places: [for (final p in detail.places) p.tripPlaceId == 7 ? p.copyWith(votes: const Votes(must: 3)) : p]);
    final b = planSig(voted);
    expect(b.place, a.place);
    expect(b.vote, isNot(a.vote));
  });
}
