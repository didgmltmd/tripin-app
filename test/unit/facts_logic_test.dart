// 항공편·숙소 글자와 판단(lib/features/trip/facts/facts_logic.dart): 현지 시각 자르기, 한 줄 글자, 편명 꼴, 공항 순서,
// 예약 글 결과의 방향 추측·저장 가능 여부·입력 꼴, 일정 서명·권유·하루 창.
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/trip/facts/facts_logic.dart';
import 'package:tripin/features/trip_new/draft.dart' show isoDay;

const _airports = {
  'ICN': Airport(code: 'ICN', nameKo: '인천', city: '서울', tz: 'Asia/Seoul'),
  'NRT': Airport(code: 'NRT', nameKo: '나리타', city: '도쿄', tz: 'Asia/Tokyo'),
  'HND': Airport(code: 'HND', nameKo: '하네다', city: '도쿄', tz: 'Asia/Tokyo'),
  'KIX': Airport(code: 'KIX', nameKo: '간사이', city: '오사카', tz: 'Asia/Tokyo'),
};

const _trip = Trip(id: 1, city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18');

void main() {
  test('현지 시각 글자를 그대로 자른다(시간대를 바꾸지 않음)', () {
    expect(parseLocal('2027-01-15T14:30'), DateTime(2027, 1, 15, 14, 30));
    expect(parseLocal('2027-01-15'), DateTime(2027, 1, 15));
    expect(parseLocal('내일'), isNull);
    expect(isoLocal(DateTime(2027, 1, 5, 9, 5)), '2027-01-05T09:05');
    expect(isoDay(DateTime(2027, 12, 31)), '2027-12-31');
    expect(clockOf('2027-01-15T14:30'), '14:30');
    expect(clockOf('2027-01-15'), isNull);
    expect(dayOf('2027-01-15T14:30'), '2027-01-15');
  });

  test('항공편 한 줄: 가는 편은 도착 쪽, 오는 편은 출발 쪽 · 공항 이름은 표에서(없으면 코드)', () {
    const arrive = MemberFlight(userId: 1, direction: 'arrive', flightNo: 'KE703', depAirport: 'ICN', depLocal: '2027-01-15T10:10', arrAirport: 'NRT', arrLocal: '2027-01-15T12:30');
    const depart = MemberFlight(userId: 1, direction: 'depart', depAirport: 'CTS', depLocal: '2027-01-18T17:10');
    expect(flightLine(arrive, _airports), '1월 15일 (금) 12:30 나리타 도착 · KE703');
    expect(flightLine(depart, _airports), '1월 18일 (월) 17:10 CTS 출발');
    expect(flightLine(const MemberFlight(userId: 1, direction: 'arrive', arrLocal: '2027-01-15T12:30'), _airports), '1월 15일 (금) 12:30 도착');
    expect(flightTitle(FlightDir.arrive), '가는 편');
    expect(flightTitle(FlightDir.depart), '오는 편');
  });

  test('숙소 줄: 날짜가 있으면 범위와 박 수, 없으면 여행 내내 · 위치를 못 찾으면 덧붙임 · 고칠 수 있는 사람', () {
    const dated = TripStay(id: 1, name: 'A', checkInDate: '2027-01-15', checkOutDate: '2027-01-18', createdBy: 2);
    const whole = TripStay(id: 2, name: 'B', geoStatus: 'not_found');
    expect(stayDates(dated), '1월 15일 (금) – 1월 18일 (월) · 3박');
    expect(stayDates(whole), '여행 내내');
    expect(stayMeta(whole), '여행 내내 · 위치를 못 찾았어요');
    expect(canEditStay(dated, me: 2, isOwner: false), isTrue);
    expect(canEditStay(dated, me: 3, isOwner: false), isFalse);
    expect(canEditStay(dated, me: 3, isOwner: true), isTrue);
    expect(canEditStay(dated, me: null, isOwner: null), isFalse);
  });

  test('시각 고르기의 처음 값: 넣어 둔 값 → 여행 날짜 정오 → 내일 정오', () {
    final now = DateTime(2026, 12, 20, 9);
    const saved = MemberFlight(userId: 1, direction: 'arrive', arrLocal: '2027-01-15T12:30');
    expect(initialFlightTime(_trip, FlightDir.arrive, saved, now), DateTime(2027, 1, 15, 12, 30));
    expect(initialFlightTime(_trip, FlightDir.arrive, null, now), DateTime(2027, 1, 15, 12));
    expect(initialFlightTime(_trip, FlightDir.depart, null, now), DateTime(2027, 1, 18, 12));
    expect(initialFlightTime(const Trip(id: 2), FlightDir.depart, null, now), DateTime(2026, 12, 21, 12));
    // 가는 날만 있는 여행의 오는 편은 가는 날
    expect(initialFlightTime(const Trip(id: 3, startDate: '2027-02-01'), FlightDir.depart, null, now), DateTime(2027, 2, 1, 12));
  });

  test('편명 꼴: 공백을 빼고 대문자로 · 비어 있으면 통과', () {
    expect(normFlightNo(' ke 703 '), 'KE703');
    for (final ok in ['', 'KE703', '7C1104', 'oz 102', 'NH5a']) {
      expect(flightNoOk(ok), isTrue, reason: ok);
    }
    for (final bad in ['K', 'KOREAN', 'KE', 'KE70345', '대한703']) {
      expect(flightNoOk(bad), isFalse, reason: bad);
    }
  });

  test('공항 고르기: 이 도시 공항이 앞, 한국 공항은 뺌', () {
    expect([for (final a in airportChoices(_airports.values.toList(), '도쿄')) a.code], ['NRT', 'HND', 'KIX']);
    expect([for (final a in airportChoices(_airports.values.toList(), '오사카')) a.code], ['KIX', 'NRT', 'HND']);
    expect([for (final a in airportChoices(_airports.values.toList(), '')) a.code], ['NRT', 'HND', 'KIX']);
  });

  test('읽기 단계: masking 0 → rules 1 → ai 2 → checking 3 → 끝 4', () {
    expect(bookingStep(const BookingParse(parseId: 'p')), 0);
    expect(bookingStep(const BookingParse(parseId: 'p', stage: 'rules')), 1);
    expect(bookingStep(const BookingParse(parseId: 'p', stage: 'ai', aiRun: 2)), 2);
    expect(bookingStep(const BookingParse(parseId: 'p', stage: 'checking')), 3);
    expect(bookingStep(const BookingParse(parseId: 'p', status: 'done', stage: 'done')), 4);
    expect(kBookingSteps.length, 4);
  });

  test('읽은 항공편의 방향: 한국에서 떠나면 가는 편, 한국으로 가면 오는 편 · 공항을 모르면 날짜 · 그래도 모르면 순서', () {
    const out = BookingFlight(depIata: 'ICN', arrIata: 'NRT', depLocal: '2027-01-15T09:00', arrLocal: '2027-01-15T11:20');
    const back = BookingFlight(depIata: 'NRT', arrIata: 'ICN', depLocal: '2027-01-18T13:20');
    expect(guessDir(out, _airports, _trip, 1), FlightDir.arrive);
    expect(guessDir(back, _airports, _trip, 0), FlightDir.depart);
    expect(guessDir(const BookingFlight(depLocal: '2027-01-18T13:20'), _airports, _trip, 0), FlightDir.depart);
    expect(guessDir(const BookingFlight(depLocal: '2027-01-15T07:00'), _airports, _trip, 1), FlightDir.arrive);
    expect(guessDir(const BookingFlight(), _airports, _trip, 0), FlightDir.arrive);
    expect(guessDir(const BookingFlight(), _airports, _trip, 1), FlightDir.depart);
  });

  test('읽은 값의 저장 가능 여부와 입력 꼴', () {
    const out = BookingFlight(flightNo: 'OZ102', depIata: 'ICN', arrIata: 'NRT', depLocal: '2027-01-15T09:00', arrLocal: '2027-01-15T11:20');
    expect(bookingFlightReady(out, FlightDir.arrive), isTrue);
    expect(bookingFlightReady(const BookingFlight(depLocal: '2027-01-15T09:00'), FlightDir.arrive), isFalse, reason: '가는 편은 도착 시각이 있어야 한다');
    expect(bookingFlightReady(const BookingFlight(arrLocal: '2027-01-15'), FlightDir.arrive), isFalse, reason: '날짜만 있으면 시각이 없는 것');
    expect(flightInputOf(out).toJson(), {'flightNo': 'OZ102', 'depAirport': 'ICN', 'depLocal': '2027-01-15T09:00', 'arrAirport': 'NRT', 'arrLocal': '2027-01-15T11:20'});
    expect(bookingFlightLine(out, FlightDir.arrive, _airports), '1월 15일 (금) 11:20 나리타 도착 · OZ102');

    const stay = BookingStay(name: '호텔 그레이서리 신주쿠', checkIn: '2027-01-15T15:00', checkOut: '2027-01-18');
    expect(bookingStayReady(stay), isTrue);
    expect(bookingStayReady(const BookingStay(checkIn: '2027-01-15')), isFalse);
    expect(stayInputOf(stay).toJson(), {'name': '호텔 그레이서리 신주쿠', 'address': null, 'checkInDate': '2027-01-15', 'checkOutDate': '2027-01-18'});
    expect(bookingStayLine(stay), '1월 15일 (금) – 1월 18일 (월) · 3박');
    // 날짜가 하나만 읽혔거나 뒤집혔으면 날짜 없이(여행 내내)
    expect(stayInputOf(const BookingStay(name: 'A', checkIn: '2027-01-15')).checkInDate, isNull);
    expect(stayInputOf(const BookingStay(name: 'A', checkIn: '2027-01-18', checkOut: '2027-01-15')).checkOutDate, isNull);
    expect(bookingWarning('year_guessed'), '연도는 추측했어요');
    expect(bookingWarning('something_new'), isNull);
    expect(bookingSavedText(2, 1), '항공편 2개와 숙소 1곳을 넣었어요');
    expect(bookingSavedText(1, 0), '항공편 1개를 넣었어요');
    expect(bookingSavedText(0, 2), '숙소 2곳을 넣었어요');
  });

  test('예약 글 칸은 {value, source, span}에서 값만 읽는다', () {
    final p = BookingParse.fromJson({
      'parseId': 'p_1',
      'status': 'done',
      'stage': 'done',
      'flights': [
        {'flightNo': {'value': ' KE703 ', 'source': 'rule', 'span': [3, 8]}, 'depIata': null, 'arrLocal': {'value': '', 'source': 'ai', 'span': null}, 'warnings': ['outside_trip']},
      ],
      'stays': [
        {'name': {'value': '료칸', 'source': 'ai', 'span': null}},
      ],
    });
    expect(p.done, isTrue);
    expect(p.flights.single.flightNo, 'KE703');
    expect(p.flights.single.depIata, isNull);
    expect(p.flights.single.arrLocal, isNull, reason: '빈 값은 없음');
    expect(p.flights.single.warnings, ['outside_trip']);
    expect(p.stays.single.name, '료칸');
  });

  test('일정: 항공편 권유는 날짜가 있고 아무 편도 없을 때 · 항공편·숙소가 바뀌면 서명이 바뀜 · 하루 창 글자', () {
    const base = TripDetail(trip: _trip);
    expect(wantsFlightNudge(base), isTrue);
    expect(wantsFlightNudge(const TripDetail(trip: Trip(id: 1, city: '도쿄'))), isFalse, reason: '날짜가 없으면 권하지 않는다');
    final withFlight = base.copyWith(flights: const [MemberFlight(userId: 2, direction: 'arrive', arrLocal: '2027-01-15T12:30')]);
    expect(wantsFlightNudge(withFlight), isFalse);
    expect(factsSig(base), isNot(factsSig(withFlight)));
    final withStay = base.copyWith(stays: const [TripStay(id: 3, name: 'A')]);
    expect(factsSig(base).toString(), isNot(factsSig(withStay).toString()));
    expect(factsSig(withStay).toString(), isNot(factsSig(base.copyWith(stays: const [TripStay(id: 3, name: 'A', lat: 35.6, lng: 139.7)])).toString()));

    const normal = PlanDay(index: 1, window: PlanWindow(start: '10:00', end: '22:00'));
    const arrive = PlanDay(index: 0, window: PlanWindow(start: '14:20', end: '22:00', tags: ['arrive'], reason: '12:30 나리타 도착 뒤 14:20부터'));
    expect(dayWindowText(arrive), '12:30 나리타 도착 뒤 14:20부터');
    expect(dayWindowText(normal), '10:00부터 22:00까지');
    expect(dayWindowText(const PlanDay(index: 2)), '');
    expect(planHasWindows(const Plan(days: [normal])), isFalse);
    expect(planHasWindows(const Plan(days: [arrive, normal])), isTrue);
  });

  test('모델 왕복: 하루 창은 있을 때만 키를 내보낸다', () {
    final j = {'index': 0, 'date': '2027-01-15', 'stops': <Object?>[], 'totalKm': 0.0, 'center': null};
    expect(PlanDay.fromJson(j).toJson(), j);
    final w = {...j, 'window': {'start': '14:20', 'end': '22:00', 'tags': ['arrive'], 'reason': '12:30 나리타 도착 뒤 14:20부터'}};
    expect(PlanDay.fromJson(w).toJson(), w);
  });
}
