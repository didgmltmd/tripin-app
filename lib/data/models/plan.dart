// 여행 일정(GET /trips/:id/plan, 웹 lib/types.ts).
import 'json.dart';

/// 지도 좌표 한 점(latlong2의 LatLng와 이름이 겹치지 않게).
class LatLngLite implements JsonModel {
  const LatLngLite(this.lat, this.lng);

  factory LatLngLite.fromJson(Json j) => LatLngLite(asDouble(j['lat']), asDouble(j['lng']));

  final double lat;
  final double lng;

  @override
  Json toJson() => {'lat': lat, 'lng': lng};
}

class PlanStop implements JsonModel {
  const PlanStop({
    required this.id,
    this.name = '',
    this.lat = 0,
    this.lng = 0,
    this.category = 'other',
    this.arrive = '',
    this.leave = '',
    this.travelMin = 0,
    this.distanceKm = 0,
    this.mode = 'walk',
    this.directionsUrl,
    this.hours,
  });

  factory PlanStop.fromJson(Json j) => PlanStop(
        id: reqInt(j, 'id'),
        name: asString(j['name']),
        lat: asDouble(j['lat']),
        lng: asDouble(j['lng']),
        category: asString(j['category'], 'other'),
        arrive: asString(j['arrive']),
        leave: asString(j['leave']),
        travelMin: asInt(j['travelMin']),
        distanceKm: asDouble(j['distanceKm']),
        mode: asString(j['mode'], 'walk'),
        directionsUrl: asStringOrNull(j['directionsUrl']),
        hours: asStringListOrNull(j['hours']),
      );

  /// = tripPlaceId
  final int id;
  final String name;
  final double lat;
  final double lng;

  /// 장소 종류 글자(PlaceCategory.parse로 판단)
  final String category;

  /// '10:00'
  final String arrive;
  final String leave;

  /// 앞 정류장(또는 출발점)에서 오는 시간
  final int travelMin;
  final double distanceKm;

  /// 'walk'|'transit'
  final String mode;
  final String? directionsUrl;
  final List<String>? hours;

  @override
  Json toJson() => {
        'id': id,
        'name': name,
        'lat': lat,
        'lng': lng,
        'category': category,
        'arrive': arrive,
        'leave': leave,
        'travelMin': travelMin,
        'distanceKm': distanceKm,
        'mode': mode,
        'directionsUrl': directionsUrl,
        'hours': hours,
      };
}

/// 그날 일정을 짤 수 있는 시각(항공편·숙소에 맞춘 하루 창). 앱은 시각·꼬리표·한 줄 설명만 쓴다.
class PlanWindow implements JsonModel {
  const PlanWindow({this.start = '', this.end = '', this.tags = const [], this.reason});

  factory PlanWindow.fromJson(Json j) => PlanWindow(
        start: asString(j['start']),
        end: asString(j['end']),
        tags: asStringList(j['tags']),
        reason: asStringOrNull(j['reason']),
      );

  /// '16:30'
  final String start;
  final String end;

  /// 'arrive'|'depart'|'move'|'partial'. 비어 있으면 보통 날.
  final List<String> tags;

  /// 서버가 쓴 한국어 한 줄(예: '14:30 하네다 도착 뒤 16:30부터'). 보통 날은 null.
  final String? reason;

  @override
  Json toJson() => {'start': start, 'end': end, 'tags': tags, 'reason': reason};
}

/// 그날 따로 다니는 구간(일정 segments 중 kind split만 — 함께 다니는 구간은 stops가 말한다)
class PlanSplit {
  const PlanSplit({required this.splitId, this.start = '', this.end = '', this.meetName = '', this.groups = const []});

  factory PlanSplit.fromJson(Json j) => PlanSplit(
        splitId: asInt(j['splitId']),
        start: asString(j['start']),
        end: asString(j['end']),
        meetName: asString(asMap(j['meet'])['name']),
        groups: [
          for (final g in (j['groups'] is List ? j['groups']! as List : const []))
            if (g is Map)
              (
                no: asInt(g['no']),
                memberIds: asIntListOrNull(g['memberIds']) ?? const <int>[],
                arriveMeet: asString(g['arriveMeet']),
                lateMin: asInt(g['lateMin']),
                stopCount: g['stops'] is List ? (g['stops']! as List).length : 0,
              ),
        ],
      );

  final int splitId;
  final String start;
  final String end;
  final String meetName;
  final List<({int no, List<int> memberIds, String arriveMeet, int lateMin, int stopCount})> groups;
}

class PlanDay implements JsonModel {
  const PlanDay({required this.index, this.date, this.stops = const [], this.totalKm = 0, this.center, this.window, this.splits = const [], this.rawSegments});

  factory PlanDay.fromJson(Json j) {
    final c = asMapOrNull(j['center']);
    final w = asMapOrNull(j['window']);
    return PlanDay(
      index: asInt(j['index']),
      date: asStringOrNull(j['date']),
      stops: asModelList(j['stops'], PlanStop.fromJson),
      totalKm: asDouble(j['totalKm']),
      center: c == null ? null : LatLngLite.fromJson(c),
      window: w == null ? null : PlanWindow.fromJson(w),
      splits: [
        for (final x in (j['segments'] is List ? j['segments']! as List : const []))
          if (x is Map && x['kind'] == 'split') PlanSplit.fromJson(asMap(x)),
      ],
      rawSegments: j['segments'] is List ? j['segments']! as List : null,
    );
  }

  /// 0부터
  final int index;

  /// YYYY-MM-DD
  final String? date;
  final List<PlanStop> stops;
  final double totalKm;
  final LatLngLite? center;

  /// 하루 창(옛 응답·옛 디스크 캐시에는 없음 — 없으면 toJson에서 키를 뺀다)
  final PlanWindow? window;

  /// 그날 따로 다니는 구간(없으면 빈 목록)
  final List<PlanSplit> splits;

  /// 받은 segments 그대로(디스크 캐시 왕복용 — 없으면 toJson에서 키를 뺀다)
  final List<Object?>? rawSegments;

  @override
  Json toJson() => {
        'index': index,
        'date': date,
        'stops': [for (final s in stops) s.toJson()],
        'totalKm': totalKm,
        'center': center?.toJson(),
        if (window != null) 'window': window!.toJson(),
        'segments': ?rawSegments,
      };
}

class PlanStart implements JsonModel {
  const PlanStart({required this.lat, required this.lng, this.exact = false});

  factory PlanStart.fromJson(Json j) =>
      PlanStart(lat: asDouble(j['lat']), lng: asDouble(j['lng']), exact: asBool(j['exact']));

  final double lat;
  final double lng;
  final bool exact;

  @override
  Json toJson() => {'lat': lat, 'lng': lng, 'exact': exact};
}

class Unplaced implements JsonModel {
  const Unplaced({required this.id, this.name = '', this.reason = 'no_room'});

  factory Unplaced.fromJson(Json j) =>
      Unplaced(id: reqInt(j, 'id'), name: asString(j['name']), reason: asString(j['reason'], 'no_room'));

  final int id;
  final String name;

  /// 'no_location'|'no_room'|'analyzing'
  final String reason;

  @override
  Json toJson() => {'id': id, 'name': name, 'reason': reason};
}

/// GET /trips/:id/plan
class Plan implements JsonModel {
  const Plan({this.days = const [], this.unplaced = const [], this.start, this.lodging});

  factory Plan.fromJson(Json j) {
    final s = asMapOrNull(j['start']);
    return Plan(
      days: asModelList(j['days'], PlanDay.fromJson),
      unplaced: asModelList(j['unplaced'], Unplaced.fromJson),
      start: s == null ? null : PlanStart.fromJson(s),
      lodging: asStringOrNull(j['lodging']),
    );
  }

  final List<PlanDay> days;
  final List<Unplaced> unplaced;
  final PlanStart? start;
  final String? lodging;

  @override
  Json toJson() => {
        'days': [for (final d in days) d.toJson()],
        'unplaced': [for (final u in unplaced) u.toJson()],
        'start': start?.toJson(),
        'lodging': lodging,
      };
}
