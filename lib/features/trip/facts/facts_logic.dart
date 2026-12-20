// 항공편·숙소 화면의 글자와 판단(위젯 없음 — test/unit/facts_logic_test.dart).
// 시각은 서버가 준 현지 시각 글자('YYYY-MM-DDTHH:mm')를 그대로 자른다. 시간대를 바꾸지 않는다.
import '../../../data/models/models.dart';
import '../../../util/format.dart';
import '../../trip_new/draft.dart' show isoDay;

final _local = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?');

/// 'YYYY-MM-DDTHH:mm' → DateTime(그 숫자 그대로). 꼴이 다르면 null.
DateTime? parseLocal(String? s) {
  final m = _local.firstMatch(s ?? '');
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4] ?? '0'), int.parse(m[5] ?? '0'));
}

String _two(int n) => n < 10 ? '0$n' : '$n';

/// DateTime → 'YYYY-MM-DDTHH:mm'(날짜 부분은 여행 만들기의 isoDay와 같은 함수)
String isoLocal(DateTime d) => '${isoDay(d)}T${_two(d.hour)}:${_two(d.minute)}';

/// 'YYYY-MM-DDTHH:mm' → 'HH:mm'(시각이 없으면 null)
String? clockOf(String? local) {
  final m = _local.firstMatch(local ?? '');
  return m == null || m[4] == null ? null : '${m[4]}:${m[5]}';
}

/// 'YYYY-MM-DD…' → 'YYYY-MM-DD'
String? dayOf(String? local) {
  final m = _local.firstMatch(local ?? '');
  return m == null ? null : '${m[1]}-${m[2]}-${m[3]}';
}

/// 공항 이름(표에 있으면 한국어 이름, 없으면 코드, 코드도 없으면 null)
String? airportName(String? code, Map<String, Airport> airports) {
  final c = (code ?? '').trim().toUpperCase();
  if (c.isEmpty) return null;
  final a = airports[c];
  return a == null || a.nameKo.isEmpty ? c : a.nameKo;
}

const kFlightNone = '넣지 않았어요';

String flightTitle(FlightDir dir) => dir == FlightDir.arrive ? '가는 편' : '오는 편';

/// 한 줄: '1월 15일 (금) 14:30 나리타 도착 · KE703' / '1월 18일 (월) 17:10 나리타 출발'.
/// 가는 편은 도착(목적지) 쪽, 오는 편은 출발(목적지) 쪽을 말한다 — 일정이 쓰는 값이다.
String flightLine(MemberFlight f, Map<String, Airport> airports) {
  final arrive = f.direction == FlightDir.arrive.name;
  final local = arrive ? f.arrLocal : f.depLocal;
  final port = airportName(arrive ? f.arrAirport : f.depAirport, airports);
  final parts = [
    fmtDate(dayOf(local)),
    ?clockOf(local),
    if (port != null) '$port ${arrive ? '도착' : '출발'}' else (arrive ? '도착' : '출발'),
  ].where((s) => s.isNotEmpty).join(' ');
  final no = (f.flightNo ?? '').trim();
  return no.isEmpty ? parts : '$parts · $no';
}

/// 숙소 날짜 줄: '1월 15일 (금) – 1월 18일 (월) · 3박' / 날짜가 없으면 '여행 내내'.
String stayDates(TripStay s) {
  final a = parseLocal(s.checkInDate), b = parseLocal(s.checkOutDate);
  if (a == null || b == null) return kStayWhole;
  final nights = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  return '${fmtDate(s.checkInDate)} – ${fmtDate(s.checkOutDate)}${nights > 0 ? ' · $nights박' : ''}';
}

const kStayWhole = '여행 내내';

/// 숙소 줄의 보조 글자: 날짜(+ 지도에서 못 찾았으면 그 안내)
String stayMeta(TripStay s) => s.geoStatus == 'not_found' ? '${stayDates(s)} · 위치를 못 찾았어요' : stayDates(s);

/// 그 숙소를 고치거나 지울 수 있는지(만든 사람 또는 방장)
bool canEditStay(TripStay s, {required int? me, required bool? isOwner}) => (isOwner ?? false) || (me != null && s.createdBy == me);

/// 항공편 시각 고르기의 처음 값: 이미 넣은 값 → 여행 날짜(가는 편 = 가는 날, 오는 편 = 오는 날) 정오 → 내일 정오.
DateTime initialFlightTime(Trip trip, FlightDir dir, MemberFlight? saved, DateTime now) {
  final had = parseLocal(dir == FlightDir.arrive ? saved?.arrLocal : saved?.depLocal);
  if (had != null) return had;
  final day = parseLocal(dir == FlightDir.arrive ? trip.startDate : (trip.endDate ?? trip.startDate));
  final base = day ?? DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
  return DateTime(base.year, base.month, base.day, 12);
}

/// 편명 꼴(서버 검사와 같음): 공백을 빼고 대문자로 — 영숫자 2자 + 숫자 1~4자 + 영문 0~1자. 비어 있으면 통과.
final _flightNo = RegExp(r'^[A-Z0-9]{2}\d{1,4}[A-Z]?$');
String normFlightNo(String s) => s.replaceAll(RegExp(r'\s+'), '').toUpperCase();
bool flightNoOk(String s) => normFlightNo(s).isEmpty || _flightNo.hasMatch(normFlightNo(s));

/// 이 여행 도시의 공항을 앞에, 그 밖의 공항(한국 공항 제외)을 뒤에. 한국 쪽 공항은 일정에 쓰이지 않아 고르지 않는다.
List<Airport> airportChoices(List<Airport> all, String city) {
  final c = city.trim();
  final abroad = [for (final a in all) if (a.tz != 'Asia/Seoul') a];
  return [
    for (final a in abroad) if (c.isNotEmpty && a.city == c) a,
    for (final a in abroad) if (c.isEmpty || a.city != c) a,
  ];
}

// ---------------------------------------------------------------------------
// 예약 확인 글 읽기
// ---------------------------------------------------------------------------

/// 서버가 받는 가장 짧은 글(정리 뒤 20자)
const kBookingMinChars = 20;

/// 진행 단계 네 줄(서버 stage: masking → rules → ai → checking)
const kBookingSteps = ['개인정보 가리기', '항공편·숙소 찾기', '한 번 더 확인하기', '찾은 값 검사하기'];

/// 지금 단계 번호(0~3). 끝났으면 4.
int bookingStep(BookingParse p) => switch (p.stage) {
      'masking' => 0,
      'rules' => 1,
      'ai' => 2,
      'checking' => 3,
      _ => p.running ? 0 : 4,
    };

/// 읽은 항공편이 가는 편인지 오는 편인지: 출발 공항이 한국이면 가는 편, 도착 공항이 한국이면 오는 편.
/// 공항으로 알 수 없으면 날짜가 여행의 가는 날·오는 날 중 어디에 가까운지, 그래도 모르면 순서(첫 편 = 가는 편).
FlightDir guessDir(BookingFlight f, Map<String, Airport> airports, Trip trip, int index) {
  bool korea(String? code) => airports[(code ?? '').toUpperCase()]?.tz == 'Asia/Seoul';
  if (korea(f.depIata) && !korea(f.arrIata)) return FlightDir.arrive;
  if (korea(f.arrIata) && !korea(f.depIata)) return FlightDir.depart;
  final at = parseLocal(f.depLocal ?? f.arrLocal);
  final start = parseLocal(trip.startDate), end = parseLocal(trip.endDate);
  if (at != null && start != null && end != null) {
    final toStart = at.difference(start).inHours.abs(), toEnd = at.difference(end).inHours.abs();
    if (toStart != toEnd) return toStart < toEnd ? FlightDir.arrive : FlightDir.depart;
  }
  return index == 0 ? FlightDir.arrive : FlightDir.depart;
}

/// 저장에 꼭 필요한 시각이 읽혔는지(가는 편 = 도착 시각, 오는 편 = 출발 시각)
bool bookingFlightReady(BookingFlight f, FlightDir dir) => clockOf(dir == FlightDir.arrive ? f.arrLocal : f.depLocal) != null;

FlightInput flightInputOf(BookingFlight f) => FlightInput(
      flightNo: f.flightNo,
      depAirport: f.depIata,
      depLocal: clockOf(f.depLocal) == null ? null : f.depLocal,
      arrAirport: f.arrIata,
      arrLocal: clockOf(f.arrLocal) == null ? null : f.arrLocal,
    );

/// 읽은 항공편 한 줄: '가는 편 · 1월 15일 (금) 14:30 나리타 도착 · KE703'
String bookingFlightLine(BookingFlight f, FlightDir dir, Map<String, Airport> airports) => flightLine(
      MemberFlight(
        userId: 0,
        direction: dir.name,
        flightNo: f.flightNo,
        depAirport: f.depIata,
        depLocal: f.depLocal,
        arrAirport: f.arrIata,
        arrLocal: f.arrLocal,
      ),
      airports,
    );

/// 숙소는 이름이 있어야 저장할 수 있다. 날짜는 둘 다 읽혔을 때만 넣는다(하나만이면 '여행 내내').
bool bookingStayReady(BookingStay s) => (s.name ?? '').isNotEmpty;

StayInput stayInputOf(BookingStay s) {
  final a = dayOf(s.checkIn), b = dayOf(s.checkOut);
  final both = a != null && b != null && a.compareTo(b) < 0;
  return StayInput(name: s.name ?? '', address: s.address, checkInDate: both ? a : null, checkOutDate: both ? b : null);
}

String bookingStayLine(BookingStay s) {
  final i = stayInputOf(s);
  return stayDates(TripStay(id: 0, checkInDate: i.checkInDate, checkOutDate: i.checkOutDate));
}

/// 경고 꼬리표 글자(모르는 값은 버린다)
String? bookingWarning(String code) => switch (code) {
      'outside_trip' => '여행 날짜와 달라요',
      'year_guessed' => '연도는 추측했어요',
      'long_flight' => '비행 시간이 아주 길어요',
      'unknown_airline' => '처음 보는 항공사예요',
      _ => null,
    };

/// 넣은 뒤 토스트: '항공편 2개와 숙소 1곳을 넣었어요'
String bookingSavedText(int flights, int stays) {
  if (flights > 0 && stays > 0) return '항공편 $flights개와 숙소 $stays곳을 넣었어요';
  if (flights > 0) return '항공편 $flights개를 넣었어요';
  return '숙소 $stays곳을 넣었어요';
}

// ---------------------------------------------------------------------------
// 일정 탭
// ---------------------------------------------------------------------------

/// 일정 머리 줄의 권유: 날짜가 있는데 아무도 항공편을 넣지 않았을 때.
const kPlanFactsNudge = '항공편을 넣으면 도착·출발 시각에 맞춰 짜요';

bool wantsFlightNudge(TripDetail d) => d.trip.startDate != null && d.flights.isEmpty;

/// 항공편·숙소에 맞춘 날(서버가 한 줄 설명을 붙인 날)이 하나라도 있는지 — 있으면 일정 탭이 날마다 '하루 창' 한 줄을 그린다.
bool planHasWindows(Plan p) => p.days.any((d) => (d.window?.reason ?? '').isNotEmpty);

/// 하루 창 한 줄: 서버 한 줄 → 없으면 '10:00부터 22:00까지' → 창이 없으면 ''.
String dayWindowText(PlanDay d) {
  final w = d.window;
  if (w == null) return '';
  final r = (w.reason ?? '').trim();
  if (r.isNotEmpty) return r;
  return w.start.isEmpty || w.end.isEmpty ? '' : '${w.start}부터 ${w.end}까지';
}

/// 항공편·숙소가 바뀌면 일정을 다시 받게 하는 서명 조각
List<Object?> factsSig(TripDetail d) => [
      for (final f in [...d.flights]..sort((a, b) => '${a.userId}${a.direction}'.compareTo('${b.userId}${b.direction}')))
        [f.userId, f.direction, f.depLocal, f.arrLocal, f.depAirport, f.arrAirport],
      for (final s in [...d.stays]..sort((a, b) => a.id.compareTo(b.id)))
        [s.id, s.name, s.checkInDate, s.checkOutDate, s.lat, s.lng, s.everyone, s.memberIds],
    ];
