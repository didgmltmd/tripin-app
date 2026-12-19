// 저장(릴스 하나)과 장소(백엔드 saveDto·placeDto, 웹 lib/types.ts).
import 'json.dart';

/// 장소 종류. foundation의 `Category`와 겹치지 않게 PlaceCategory(명세 §2.4). JSON 키는 그대로 'category'.
enum PlaceCategory {
  restaurant,
  cafe,
  bar,
  sight,
  shopping,
  stay,
  other;

  /// 모르는 값·null → other.
  static PlaceCategory parse(String? v) {
    for (final c in values) {
      if (c.name == v) return c;
    }
    return other;
  }
}

/// 장소 찾기 상태. 'no_location'·'not_place', 모르는 값·null → analyzing.
enum PlaceStatus {
  analyzing('analyzing'),
  found('found'),
  noLocation('no_location'),
  notPlace('not_place');

  const PlaceStatus(this.wire);

  /// JSON 글자
  final String wire;

  static PlaceStatus parse(String? v) {
    for (final s in values) {
      if (s.wire == v) return s;
    }
    return analyzing;
  }
}

class Place implements JsonModel {
  const Place({
    this.rawStatus = 'analyzing',
    this.source,
    this.name,
    this.nameLocal,
    this.address,
    this.city,
    this.area,
    this.rawCategory = 'other',
    this.cuisine,
    this.price,
    this.highlights = const [],
    this.lat,
    this.lng,
    this.matched,
    this.geoSource,
    this.hours,
    this.mapsUrl,
    this.directionsUrl,
  });

  factory Place.fromJson(Json j) => Place(
        rawStatus: asStringOrNull(j['status']),
        source: asStringOrNull(j['source']),
        name: asStringOrNull(j['name']),
        nameLocal: asStringOrNull(j['nameLocal']),
        address: asStringOrNull(j['address']),
        city: asStringOrNull(j['city']),
        area: asStringOrNull(j['area']),
        rawCategory: asStringOrNull(j['category']),
        cuisine: asStringOrNull(j['cuisine']),
        price: asStringOrNull(j['price']),
        highlights: asStringList(j['highlights']),
        lat: asDoubleOrNull(j['lat']),
        lng: asDoubleOrNull(j['lng']),
        matched: asStringOrNull(j['matched']),
        geoSource: asStringOrNull(j['geoSource']),
        hours: asStringListOrNull(j['hours']),
        mapsUrl: asStringOrNull(j['mapsUrl']),
        directionsUrl: asStringOrNull(j['directionsUrl']),
      );

  /// 서버가 준 상태 글자 그대로(모르는 값도 보관 — 판단은 [status]).
  final String? rawStatus;

  /// 'user' = 사람이 적은 이름으로 찾음. 그 밖은 캡션에서 읽은 값.
  final String? source;
  final String? name;
  final String? nameLocal;
  final String? address;
  final String? city;
  final String? area;

  /// 서버가 준 종류 글자 그대로(모르는 값 'zoo'도 보관 — 판단은 [category]).
  final String? rawCategory;
  final String? cuisine;
  final String? price;
  final List<String> highlights;
  final double? lat;
  final double? lng;
  final String? matched;
  final String? geoSource;
  final List<String>? hours;
  final String? mapsUrl;
  final String? directionsUrl;

  PlaceStatus get status => PlaceStatus.parse(rawStatus);
  PlaceCategory get category => PlaceCategory.parse(rawCategory);
  bool get hasCoord => lat != null && lng != null;

  @override
  Json toJson() => {
        'status': rawStatus,
        'source': source,
        'name': name,
        'nameLocal': nameLocal,
        'address': address,
        'city': city,
        'area': area,
        'category': rawCategory,
        'cuisine': cuisine,
        'price': price,
        'highlights': highlights,
        'lat': lat,
        'lng': lng,
        'matched': matched,
        'geoSource': geoSource,
        'hours': hours,
        'mapsUrl': mapsUrl,
        'directionsUrl': directionsUrl,
      };
}

class Save implements JsonModel {
  const Save({
    required this.id,
    this.type = 'ig_reel',
    this.title = '',
    this.subtitle,
    this.placeGuess,
    this.placeConfirmed,
    this.caption,
    this.duration,
    this.createdAt = 0,
    this.frames = const [],
    this.videoUrl,
    this.place = const Place(),
    this.reelUrl,
    this.embedUrl,
    this.tripIds,
  });

  /// id는 필수.
  factory Save.fromJson(Json j) => Save(
        id: reqInt(j, 'id'),
        type: asString(j['type']),
        title: asString(j['title']),
        subtitle: asStringOrNull(j['subtitle']),
        placeGuess: asStringOrNull(j['placeGuess']),
        placeConfirmed: asStringOrNull(j['placeConfirmed']),
        caption: asStringOrNull(j['caption']),
        duration: asIntOrNull(j['duration']),
        createdAt: asInt(j['createdAt']),
        frames: asStringList(j['frames']),
        videoUrl: asStringOrNull(j['videoUrl']),
        place: Place.fromJson(asMap(j['place'])),
        reelUrl: asStringOrNull(j['reelUrl']),
        embedUrl: asStringOrNull(j['embedUrl']),
        tripIds: asIntListOrNull(j['tripIds']),
      );

  final int id;
  final String type;
  final String title;
  final String? subtitle;
  final String? placeGuess;
  final String? placeConfirmed;
  final String? caption;

  /// 초
  final int? duration;

  /// epoch ms
  final int createdAt;

  /// '/api/saves/1/frames/0' 같은 상대 경로. 그리는 쪽이 frameUrl()로 출처를 붙인다.
  final List<String> frames;

  /// '/api/saves/1/video' 같은 상대 경로. 서버가 릴스 영상을 받아 두었을 때만 있다(없으면 프레임·임베드로 보여 준다).
  final String? videoUrl;
  final Place place;
  final String? reelUrl;
  final String? embedUrl;

  /// GET /saves에만 있다(그 밖 null — toJson에서 키를 뺀다).
  final List<int>? tripIds;

  Save copyWith({Object? tripIds = kKeep, Place? place, String? title, Object? placeConfirmed = kKeep}) => Save(
        id: id,
        type: type,
        title: title ?? this.title,
        subtitle: subtitle,
        placeGuess: placeGuess,
        placeConfirmed: identical(placeConfirmed, kKeep) ? this.placeConfirmed : placeConfirmed as String?,
        caption: caption,
        duration: duration,
        createdAt: createdAt,
        frames: frames,
        videoUrl: videoUrl,
        place: place ?? this.place,
        reelUrl: reelUrl,
        embedUrl: embedUrl,
        tripIds: identical(tripIds, kKeep) ? this.tripIds : tripIds as List<int>?,
      );

  @override
  Json toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'placeGuess': placeGuess,
        'placeConfirmed': placeConfirmed,
        'caption': caption,
        'duration': duration,
        'createdAt': createdAt,
        'frames': frames,
        'videoUrl': videoUrl,
        'place': place.toJson(),
        'reelUrl': reelUrl,
        'embedUrl': embedUrl,
        if (tripIds != null) 'tripIds': tripIds,
      };
}
