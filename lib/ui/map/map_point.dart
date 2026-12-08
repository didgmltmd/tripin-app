// 지도 점(명세 §6.3 MapPoint): {id, lat, lng, kind(reel·number·stay·category), category, num, photo, title}.
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../data/models/plan.dart' show LatLngLite;
import '../../data/models/save.dart';
import '../graphics/pins.dart' show PinKind;

@immutable
class MapPoint {
  const MapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    this.kind = PinKind.reel,
    this.category,
    this.num,
    this.photo,
    this.title = '',
  });

  final int id;
  final double lat, lng;
  final PinKind kind;
  final PlaceCategory? category;

  /// 번호 핀 숫자
  final int? num;

  /// 릴스 핀 사진(프레임 상대 경로)
  final String? photo;
  final String title;

  LatLng get latLng => LatLng(lat, lng);

  /// 핀 크기(릴스 40 · 종류 32 · 번호·숙소 28)
  double get size => switch (kind) {
        PinKind.reel => 40,
        PinKind.number || PinKind.stay => 28,
        _ => 32,
      };

  @override
  bool operator ==(Object other) =>
      other is MapPoint &&
      other.id == id &&
      other.lat == lat &&
      other.lng == lng &&
      other.kind == kind &&
      other.category == category &&
      other.num == num &&
      other.photo == photo &&
      other.title == title;

  @override
  int get hashCode => Object.hash(id, lat, lng, kind, category, num, photo, title);
}

/// 저장 → 릴스 점(좌표 없으면 null). 사진 = 첫 프레임.
MapPoint? reelPoint(Save save) {
  final p = save.place;
  if (p.lat == null || p.lng == null) return null;
  return MapPoint(
    id: save.id,
    lat: p.lat!,
    lng: p.lng!,
    kind: PinKind.reel,
    category: p.category,
    photo: save.frames.isEmpty ? null : save.frames.first,
    title: p.name ?? save.title,
  );
}

LatLng toLatLng(LatLngLite p) => LatLng(p.lat, p.lng);

/// 일본 본섬(점 0개일 때 처음 보이는 곳)
const kJapanCenter = LatLng(36.2, 138.25);
const double kJapanZoom = 5;
