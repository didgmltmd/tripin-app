// W3 순수 계산(웹 screens/trips.tsx · trip-new/steps.tsx · trip/sheets/*.tsx 규칙) + 문구 동등(웹 원본에 같은 글자가 있는지).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/trip_new/draft.dart';
import 'package:tripin/features/trip_new/new_trip_screen.dart' show kQuitTitle, kQuitSub;
import 'package:tripin/features/trip_new/steps/date_step.dart';
import 'package:tripin/features/trips/trips_logic.dart';

final _today = DateTime(2026, 12, 8, 12);

Trip _t(int id, {String? s, String? e}) => Trip(id: id, title: 't$id', city: '도쿄', startDate: s, endDate: e);

void main() {
  group('T3 정렬·고르기(웹 sortTrips·unassignedOf)', () {
    test('여행 중 → 다가오는 순 → 날짜 미정 → 지난 여행(최근 순)', () {
      final trips = [
        _t(1, s: '2026-11-01', e: '2026-11-03'), // 지난
        _t(2, s: '2027-02-01', e: '2027-02-03'), // 다가옴(늦음)
        _t(3), // 미정
        _t(4, s: '2026-12-07', e: '2026-12-10'), // 여행 중
        _t(5, s: '2026-12-20', e: '2026-12-22'), // 다가옴(빠름)
        _t(6, s: '2026-10-01', e: '2026-10-02'), // 지난(더 예전)
        _t(7), // 미정(id 큼 → 먼저)
      ];
      expect(sortTrips(trips, today: _today).map((t) => t.id), [4, 5, 2, 7, 3, 1, 6]);
      expect(isPastTrip(trips[0], today: _today), isTrue);
      expect(isPastTrip(trips[3], today: _today), isFalse);
    });

    test('안 담은 장소: 장소 없는 릴스·담긴 것 제외, 최신이 먼저', () {
      Save s(int id, {List<int>? trips, String status = 'found', int at = 0}) => Save.fromJson({
            'id': id,
            'title': 's$id',
            'createdAt': at,
            'tripIds': trips,
            'place': {'status': status},
          });
      final list = [s(1, at: 10), s(2, trips: [1], at: 20), s(3, status: 'not_place', at: 30), s(4, at: 40), s(5, trips: [], at: 5)];
      expect(unassignedOf(list).map((x) => x.id), [4, 1, 5]);
      expect(unassignedOf(null), isEmpty);
    });

    test('제목·발 줄·적은 여행', () {
      expect(tripsTitle(null), '여행');
      expect(tripsTitle(0), '여행');
      expect(tripsTitle(3), '여행 3개');
      expect(tripFoot(const Trip(id: 1, placeCount: 9, memberCount: 3)), '장소 9곳 · 3명');
      expect(tripFoot(const Trip(id: 1)), '장소 0곳 · 1명');
      expect(fewTrips(2), isTrue);
      expect(fewTrips(3), isFalse);
    });
  });

  group('F1 초안(웹 Draft 규칙)', () {
    test('미리 채우는 이름·티켓 이름·dirty·요청 몸통', () {
      const d0 = Draft();
      expect(d0.defaultTitle, '');
      expect(d0.ticketTitle, '새 여행');
      expect(d0.dirty, isFalse);
      final d1 = d0.copyWith(cityTile: '도쿄');
      expect(d1.defaultTitle, '도쿄 여행');
      expect(d1.copyWith(startDate: '2027-01-15').defaultTitle, '도쿄 1월 여행');
      expect(d1.dirty, isTrue);
      final d2 = d1.copyWith(cityText: ' 나가사키 ', cityTile: null);
      expect(d2.city, '나가사키');
      final d3 = d2.copyWith(title: '', titleTouched: true);
      expect(d3.shownTitle, '');
      expect(d3.ticketTitle, '새 여행');
      final body = d1.copyWith(lodging: '  ', budget: '1일 1만엔', tastes: ['맛집']).toTripDraft();
      expect(body.city, '도쿄');
      expect(body.title, '도쿄 여행');
      expect(body.lodging, isNull);
      expect(body.budget, '1일 1만엔');
      expect(body.pace, 'normal');
    });

    test('날짜: 둘 다 없음 또는 둘 다 있음만 [다음] 켜짐, 요약 줄', () {
      expect(const Draft().datesOk, isTrue);
      expect(const Draft(startDate: '2027-01-15').datesOk, isFalse);
      expect(const Draft(startDate: '2027-01-15', endDate: '2027-01-18').datesOk, isTrue);
      expect(datesSummary(null, null), '가는 날을 골라 주세요');
      expect(datesSummary('2027-01-15', null), '오는 날을 골라 주세요');
      expect(datesSummary('2027-01-15', '2027-01-18'), '3박 4일');
      expect(datesSummary('2027-01-15', '2027-01-15'), '당일치기');
    });

    test('달력 누름 규칙', () {
      expect(pickDay(null, null, '2027-01-15'), (start: '2027-01-15', end: null));
      expect(pickDay('2027-01-15', null, '2027-01-18'), (start: '2027-01-15', end: '2027-01-18'));
      expect(pickDay('2027-01-15', null, '2027-01-15'), (start: '2027-01-15', end: '2027-01-15'));
      expect(pickDay('2027-01-15', null, '2027-01-10'), (start: '2027-01-10', end: null));
      expect(pickDay('2027-01-15', '2027-01-18', '2027-01-20'), (start: '2027-01-20', end: null));
    });

    test('달력 격자(일요일 0, 2026-12-01은 화요일)', () {
      expect(firstWeekdayOf(2026, 12), 2);
      expect(daysIn(2026, 12), 31);
      expect(daysIn(2028, 2), 29);
      expect(cellOf(DateTime(2026, 12, 15)), (2, 2));
      expect(parseDay('2027-01-05'), DateTime(2027, 1, 5));
      expect(isoDay(DateTime(2027, 1, 5)), '2027-01-05');
      expect(stampDay(DateTime(2027, 1, 5)), '2027.01.05');
    });

    test('발 줄(웹 previewFoot)', () {
      expect(previewFoot('normal', null), '적당히 · 하루 4곳');
      expect(previewFoot('relaxed', ' 시부야 '), '여유롭게 · 하루 3곳 · 시부야');
      expect(previewFoot('packed', ''), '알차게 · 하루 6곳');
    });
  });

  group('R4·R5 문구', () {
    test('여행 정보 여섯 줄(웹 trip-info.tsx lines)', () {
      const trip = Trip(id: 1, city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal', tastes: ['맛집', ' ', '카페'], lodging: '시부야');
      final l = tripInfoLines(trip);
      expect(l.map((x) => x.label), ['도시', '날짜', '속도', '숙소', '관심사', '식비']);
      expect(l[1].value, '1월 15일 (금) – 1월 18일 (월) · 3박 4일');
      expect(l[2].value, '적당히 · 하루 4곳');
      expect(l[4].value, '맛집, 카페');
      expect(l[5].value, isNull);
      expect(tripInfoLines(const Trip(id: 2)).every((x) => x.value == null), isTrue);
    });

    test('함께하는 사람 제목·공유 글', () {
      expect(membersTitle(1), '아직 나 혼자예요');
      expect(membersTitle(3), '함께하는 사람 3명');
      expect(inviteShareText('도쿄 먹방', 'http://x/join?t=A'), '도쿄 먹방 같이 계획해요\nhttp://x/join?t=A');
    });
  });

  group('문구 동등(웹 원본에 같은 글자)', () {
    const web = 'D:/orca/tripin-frontend/src';
    final hasWeb = Directory(web).existsSync();
    // [웹 파일, 앱이 쓰는 글자들]
    final table = <(String, List<String>)>[
      (
        'screens/trips.tsx',
        ['다가오는 여행', '지난 여행', '아직 여행에 안 담은 장소', '모두 보기', '첫 여행을 만들어 볼까요?', '친구를 초대해 장소에 투표하고 동선을 함께 짜요.', '새 여행 만들기', '다음 여행은 어디로 갈까요?', '여행 목록을 불러오지 못했어요'],
      ),
      ('screens/trip-new/steps.tsx', [...kStepTitles, ...kCities, ...kTastes, ...kBudgets, '다른 도시', '직접 입력', '일정 속도', '숙소(선택)', '숙소 이름이나 동네', '하루 동선이 숙소에서 출발해요', '여행 이름', '취향 남기기(선택)', '관심사(여러 개)', '1인 하루 식비', '함께하는 친구들이 여행 정보에서 볼 수 있어요.', '곳쯤 다녀요']),
      ('screens/trip-new/index.tsx', [kQuitTitle, kQuitSub, '그만두기', '계속 만들기', '여행 만들기', '아직 몰라요', '다음']),
      ('screens/trip-new/route.tsx', kStepNames),
      ('screens/trip-new/preview.tsx', ['바로 담아요']),
      ('screens/trip/sheets/trip-info.tsx', ['여행 정보', '정하지 않았어요', '도시', '날짜', '속도', '숙소', '관심사', '식비']),
      ('screens/trip/sheets/members.tsx', ['함께하는 사람', '아직 나 혼자예요', '링크를 받은 친구는 투표와 준비물 체크를 같이 할 수 있어요.', '초대 링크 보내기', '초대 링크를 복사했어요', '같이 계획해요', '방장']),
      ('screens/trip/header.tsx', ['아직 나 혼자예요, 친구 초대하기', '초대하기']),
      ('screens/trip/index.tsx', ['여행 메뉴', '일정', '준비물']),
      ('lib/trip-todo.ts', ['투표 안 한 곳', '내가 맡은 것', '담당 없는 준비물', '할 일을 모두 마쳤어요']),
      ('screens/trip/todo.tsx', ['할 일']),
    ];
    for (final (file, words) in table) {
      test(file, () {
        final src = File('$web/$file').readAsStringSync();
        for (final w in words) {
          expect(src.contains(w), isTrue, reason: '$file 에 "$w" 없음');
        }
      }, skip: hasWeb ? false : '웹 원본 폴더 없음(이 PC 밖)');
    }
  });
}
