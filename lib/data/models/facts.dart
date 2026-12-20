// 여행의 정해진 사실: 항공편·숙소(GET /trips/:id의 flights·stays), 공항 표(GET /airports), 예약 확인 글 읽기(POST·GET /trips/:id/bookings/parse).
// 시각은 모두 그 공항·숙소의 현지 시각 글자('YYYY-MM-DDTHH:mm')로 주고받는다 — 앱은 시간대를 바꾸지 않는다.
import 'json.dart';
import 'save.dart';

/// 'arrive' = 가는 편(목적지 도착), 'depart' = 오는 편(목적지 출발)
enum FlightDir {
  arrive,
  depart;

  static FlightDir? parse(Object? v) {
    for (final x in values) {
      if (x.name == v) return x;
    }
    return null;
  }
}

class MemberFlight implements JsonModel {
  const MemberFlight({
    required this.userId,
    required this.direction,
    this.flightNo,
    this.depAirport,
    this.depLocal,
    this.depTz = '',
    this.arrAirport,
    this.arrLocal,
    this.arrTz = '',
    this.outsideTrip = false,
    this.updatedAt = 0,
  });

  factory MemberFlight.fromJson(Json j) => MemberFlight(
        userId: reqInt(j, 'userId'),
        direction: asString(j['direction']),
        flightNo: asStringOrNull(j['flightNo']),
        depAirport: asStringOrNull(j['depAirport']),
        depLocal: asStringOrNull(j['depLocal']),
        depTz: asString(j['depTz']),
        arrAirport: asStringOrNull(j['arrAirport']),
        arrLocal: asStringOrNull(j['arrLocal']),
        arrTz: asString(j['arrTz']),
        outsideTrip: asBool(j['outsideTrip']),
        updatedAt: asInt(j['updatedAt']),
      );

  final int userId;

  /// 'arrive'|'depart'(모르는 값도 글자 그대로)
  final String direction;
  final String? flightNo;
  final String? depAirport;

  /// 'YYYY-MM-DDTHH:mm'(출발 공항 현지)
  final String? depLocal;
  final String depTz;
  final String? arrAirport;

  /// 'YYYY-MM-DDTHH:mm'(도착 공항 현지)
  final String? arrLocal;
  final String arrTz;

  /// 여행 날짜에서 벗어난 편인지(서버 판정)
  final bool outsideTrip;
  final int updatedAt;

  FlightDir? get dir => FlightDir.parse(direction);

  @override
  Json toJson() => {
        'userId': userId,
        'direction': direction,
        'flightNo': flightNo,
        'depAirport': depAirport,
        'depLocal': depLocal,
        'depTz': depTz,
        'arrAirport': arrAirport,
        'arrLocal': arrLocal,
        'arrTz': arrTz,
        'outsideTrip': outsideTrip,
        'updatedAt': updatedAt,
      };
}

/// PUT /trips/:id/flights/:userId/:direction 본문. 가는 편은 arrLocal, 오는 편은 depLocal이 필수.
class FlightInput {
  const FlightInput({this.flightNo, this.depAirport, this.depLocal, this.arrAirport, this.arrLocal});

  final String? flightNo;
  final String? depAirport;
  final String? depLocal;
  final String? arrAirport;
  final String? arrLocal;

  Json toJson() => {
        'flightNo': flightNo,
        'depAirport': depAirport,
        'depLocal': depLocal,
        'arrAirport': arrAirport,
        'arrLocal': arrLocal,
      };
}

class TripStay implements JsonModel {
  const TripStay({
    required this.id,
    this.name = '',
    this.saveId,
    this.address,
    this.lat,
    this.lng,
    this.located = false,
    this.geoStatus = 'pending',
    this.checkInDate,
    this.checkOutDate,
    this.checkInTime = '15:00',
    this.checkOutTime = '10:00',
    this.everyone = true,
    this.memberIds = const [],
    this.source = 'manual',
    this.createdBy,
    this.outsideTrip = false,
  });

  factory TripStay.fromJson(Json j) => TripStay(
        id: reqInt(j, 'id'),
        name: asString(j['name']),
        saveId: asIntOrNull(j['saveId']),
        address: asStringOrNull(j['address']),
        lat: asDoubleOrNull(j['lat']),
        lng: asDoubleOrNull(j['lng']),
        located: asBool(j['located']),
        geoStatus: asString(j['geoStatus'], 'pending'),
        checkInDate: asStringOrNull(j['checkInDate']),
        checkOutDate: asStringOrNull(j['checkOutDate']),
        checkInTime: asString(j['checkInTime'], '15:00'),
        checkOutTime: asString(j['checkOutTime'], '10:00'),
        everyone: asBool(j['everyone'], true),
        memberIds: asIntListOrNull(j['memberIds']) ?? const [],
        source: asString(j['source'], 'manual'),
        createdBy: asIntOrNull(j['createdBy']),
        outsideTrip: asBool(j['outsideTrip']),
      );

  final int id;
  final String name;
  final int? saveId;
  final String? address;
  final double? lat;
  final double? lng;

  /// 지도에서 찾았는지
  final bool located;

  /// 'pending'|'found'|'not_found'
  final String geoStatus;

  /// 'YYYY-MM-DD'. 둘 다 없으면 날짜를 정하지 않은 기본 숙소.
  final String? checkInDate;
  final String? checkOutDate;

  /// 'HH:mm'
  final String checkInTime;
  final String checkOutTime;
  final bool everyone;
  final List<int> memberIds;

  /// 'manual'|'legacy'|'save'
  final String source;
  final int? createdBy;
  final bool outsideTrip;

  @override
  Json toJson() => {
        'id': id,
        'name': name,
        'saveId': saveId,
        'address': address,
        'lat': lat,
        'lng': lng,
        'located': located,
        'geoStatus': geoStatus,
        'checkInDate': checkInDate,
        'checkOutDate': checkOutDate,
        'checkInTime': checkInTime,
        'checkOutTime': checkOutTime,
        'everyone': everyone,
        'memberIds': memberIds,
        'source': source,
        'createdBy': createdBy,
        'outsideTrip': outsideTrip,
      };
}

/// POST·PATCH /trips/:id/stays 본문. 날짜는 둘 다 있거나 둘 다 없어야 한다.
class StayInput {
  const StayInput({required this.name, this.address, this.checkInDate, this.checkOutDate});

  final String name;
  final String? address;
  final String? checkInDate;
  final String? checkOutDate;

  Json toJson() => {
        'name': name,
        'address': address,
        'checkInDate': checkInDate,
        'checkOutDate': checkOutDate,
      };
}

/// GET /airports의 한 줄
class Airport {
  const Airport({required this.code, this.nameKo = '', this.city = '', this.tz = ''});

  factory Airport.fromJson(Json j) => Airport(
        code: asString(j['code']),
        nameKo: asString(j['nameKo']),
        city: asString(j['city']),
        tz: asString(j['tz']),
      );

  /// IATA 3글자
  final String code;
  final String nameKo;
  final String city;
  final String tz;
}

// ---------------------------------------------------------------------------
// 예약 확인 글 읽기
// ---------------------------------------------------------------------------

/// 읽은 칸 하나의 값(없으면 null — 서버 `{value, source, span}`에서 값만 쓴다)
String? _field(Object? v) {
  if (v is Map) {
    final x = v['value'];
    return x is String && x.trim().isNotEmpty ? x.trim() : null;
  }
  return v is String && v.trim().isNotEmpty ? v.trim() : null;
}

class BookingFlight {
  const BookingFlight({this.flightNo, this.depIata, this.arrIata, this.depLocal, this.arrLocal, this.warnings = const []});

  factory BookingFlight.fromJson(Json j) => BookingFlight(
        flightNo: _field(j['flightNo']),
        depIata: _field(j['depIata']),
        arrIata: _field(j['arrIata']),
        depLocal: _field(j['depLocal']),
        arrLocal: _field(j['arrLocal']),
        warnings: asStringList(j['warnings']),
      );

  final String? flightNo;
  final String? depIata;
  final String? arrIata;
  final String? depLocal;
  final String? arrLocal;

  /// 'outside_trip'|'unknown_airline'|'long_flight'|'year_guessed'
  final List<String> warnings;
}

class BookingStay {
  const BookingStay({this.name, this.address, this.checkIn, this.checkOut, this.warnings = const []});

  factory BookingStay.fromJson(Json j) => BookingStay(
        name: _field(j['name']),
        address: _field(j['address']),
        checkIn: _field(j['checkIn']),
        checkOut: _field(j['checkOut']),
        warnings: asStringList(j['warnings']),
      );

  final String? name;
  final String? address;

  /// 'YYYY-MM-DD' 또는 'YYYY-MM-DDTHH:mm'
  final String? checkIn;
  final String? checkOut;
  final List<String> warnings;
}

/// GET /trips/:id/bookings/parse/:parseId (POST의 202도 같은 꼴 — parseId·status·stage만)
class BookingParse {
  const BookingParse({
    required this.parseId,
    this.status = 'running',
    this.stage = 'masking',
    this.aiRun,
    this.flights = const [],
    this.stays = const [],
  });

  factory BookingParse.fromJson(Json j) => BookingParse(
        parseId: asString(j['parseId']),
        status: asString(j['status'], 'running'),
        stage: asString(j['stage'], 'masking'),
        aiRun: asIntOrNull(j['aiRun']),
        flights: asModelList(j['flights'], BookingFlight.fromJson),
        stays: asModelList(j['stays'], BookingStay.fromJson),
      );

  final String parseId;

  /// 'running'|'done'|'failed'
  final String status;

  /// 'masking'|'rules'|'ai'|'checking'|'done'
  final String stage;

  /// ai 단계의 몇 번째(1~3)
  final int? aiRun;
  final List<BookingFlight> flights;
  final List<BookingStay> stays;

  bool get running => status == 'running';
  bool get done => status == 'done';
  bool get failed => status == 'failed';
}

// ---------------------------------------------------------------------------
// 내 저장에서 이 여행에 어울리는 곳(GET /trips/:id/suggestions)
// ---------------------------------------------------------------------------

class Suggestion {
  const Suggestion({required this.saveId, required this.save, this.recId, this.rank = 0, this.cityMatch = 'unknown', this.reason = '', this.notes = const []});

  factory Suggestion.fromJson(Json j) => Suggestion(
        saveId: reqInt(j, 'saveId'),
        save: Save.fromJson(reqMap(j, 'save')),
        recId: asStringOrNull(j['recId']),
        rank: asInt(j['rank']),
        cityMatch: asString(j['cityMatch'], 'unknown'),
        reason: asString(j['reason']),
        notes: asStringList(j['notes']),
      );

  final int saveId;
  final Save save;

  /// 담을 때 함께 보내는 추천 번호(사용 기록을 껐으면 null)
  final String? recId;
  final int rank;

  /// 'same'(이 여행 도시) | 'unknown' | 'other'
  final String cityMatch;

  /// 서버가 쓴 한 줄(30자 이하 — 예: '취향에 맞는 라멘집')
  final String reason;
  final List<String> notes;
}
