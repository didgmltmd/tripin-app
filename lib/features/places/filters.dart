// 장소 탭 거르기·분류(명세 §7 T1·T2, 웹 screens/places/shared.tsx 규칙 그대로). 목록·지도 보기와 몰입 보기 저장 맥락이 함께 쓴다.
// - ?filter=unassigned|offmap|cat:<종류>(모르는 값은 '전체'). 칩은 들어올 때 한 번 정하고 폴링으로 생기거나 없어지지 않는다(숫자만).
// - 한 번이라도 거르기에 맞았던 카드는 거르기를 바꿀 때까지 남는다(StickyFilter — 웹 useSticky).
import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../util/format.dart' show catLabel, placeCount;

/// 장소 있는 저장(not_place 제외 — 찾는 중 포함)
bool isPlace(Save s) => s.place.status != PlaceStatus.notPlace;

/// 좌표가 있음
bool hasCoords(Save s) => s.place.lat != null && s.place.lng != null;

/// 지도에 없는 곳 = 장소 있음 + 좌표 없음(찾는 중 + 위치 확인 필요)
bool isOffmap(Save s) => isPlace(s) && !hasCoords(s);

/// 아직 어느 여행에도 안 담김
bool isUnassigned(Save s) => s.tripIds == null || s.tripIds!.isEmpty;

/// 최신 저장이 먼저(createdAt 내림차순, 같으면 id 내림차순)
int byNewest(Save a, Save b) {
  final d = b.createdAt.compareTo(a.createdAt);
  return d != 0 ? d : b.id.compareTo(a.id);
}

enum PlacesFilterKind { all, unassigned, offmap, cat }

/// 거르기 하나
@immutable
class PlacesFilter {
  const PlacesFilter._(this.kind, [this.cat]);

  static const all = PlacesFilter._(PlacesFilterKind.all);
  static const unassigned = PlacesFilter._(PlacesFilterKind.unassigned);
  static const offmap = PlacesFilter._(PlacesFilterKind.offmap);
  const PlacesFilter.category(PlaceCategory c) : this._(PlacesFilterKind.cat, c);

  final PlacesFilterKind kind;
  final PlaceCategory? cat;

  /// ?filter 값 → 거르기. 모르는 값은 null(화면이 '전체'로 봄).
  static PlacesFilter? parse(String? v) {
    if (v == null || v.isEmpty) return all;
    if (v == 'unassigned') return unassigned;
    if (v == 'offmap') return offmap;
    if (v.startsWith('cat:')) {
      final name = v.substring(4);
      for (final c in PlaceCategory.values) {
        if (c.name == name) return PlacesFilter.category(c);
      }
    }
    return null;
  }

  /// 쿼리 값(전체면 null)
  String? get value => switch (kind) {
        PlacesFilterKind.all => null,
        PlacesFilterKind.unassigned => 'unassigned',
        PlacesFilterKind.offmap => 'offmap',
        PlacesFilterKind.cat => 'cat:${cat!.name}',
      };

  /// 칩·몰입 보기 위 가운데 이름('전체'면 '장소')
  String get label => switch (kind) {
        PlacesFilterKind.all => '장소',
        PlacesFilterKind.unassigned => '안 담은 곳',
        PlacesFilterKind.offmap => '지도에 없는 곳',
        PlacesFilterKind.cat => catLabel(cat!),
      };

  bool matches(Save s) => switch (kind) {
        PlacesFilterKind.all => true,
        PlacesFilterKind.unassigned => isUnassigned(s),
        PlacesFilterKind.offmap => isOffmap(s),
        PlacesFilterKind.cat => s.place.category == cat,
      };

  @override
  bool operator ==(Object other) => other is PlacesFilter && other.kind == kind && other.cat == cat;

  @override
  int get hashCode => Object.hash(kind, cat);

  @override
  String toString() => value ?? 'all';
}

/// 칩 숫자(지금 값으로 셈)
@immutable
class ChipCounts {
  const ChipCounts({this.unassigned = 0, this.offmap = 0, this.cat = const {}});
  final int unassigned;
  final int offmap;
  final Map<PlaceCategory, int> cat;
}

ChipCounts countChips(Iterable<Save> places) {
  var un = 0, off = 0;
  final cat = <PlaceCategory, int>{};
  for (final s in places) {
    if (isUnassigned(s)) un++;
    if (isOffmap(s)) off++;
    final k = s.place.category;
    cat[k] = (cat[k] ?? 0) + 1;
  }
  return ChipCounts(unassigned: un, offmap: off, cat: cat);
}

const _kCats = [
  PlaceCategory.restaurant,
  PlaceCategory.cafe,
  PlaceCategory.bar,
  PlaceCategory.sight,
  PlaceCategory.shopping,
  PlaceCategory.stay,
  PlaceCategory.other,
];

/// 종류 칩(들어올 때 한 번): 장소 6곳 이상이면 그때 있는 종류('기타' 제외). 주소로 고른 종류는 끌 수 있게 넣어 둔다.
List<PlaceCategory> entryCats(List<Save> places, PlacesFilter filter) {
  final present = places.length >= 6
      ? [
          for (final c in _kCats)
            if (c != PlaceCategory.other && places.any((s) => s.place.category == c)) c,
        ]
      : <PlaceCategory>[];
  if (filter.kind == PlacesFilterKind.cat && !present.contains(filter.cat)) present.add(filter.cat!);
  return present;
}

/// 거른 목록(웹 useSticky): 거르기에 한 번 맞았던 카드는 거르기를 바꿀 때까지 남는다.
class StickyFilter {
  String _key = 'all';
  final Set<int> _ids = {};

  List<Save> apply(List<Save> list, PlacesFilter f) {
    final key = f.value ?? 'all';
    if (key != _key) {
      _key = key;
      _ids.clear();
    }
    if (f.kind == PlacesFilterKind.all) return list;
    return [
      for (final s in list)
        if (f.matches(s) ? _ids.add(s.id) || true : _ids.contains(s.id)) s,
    ];
  }
}

/// 큰 제목 글자: '장소 n곳'(not_place 제외), 0곳이면 '내 장소', 받기 전 '장소'
String placesTitle(List<Save>? saves) {
  if (saves == null) return '장소';
  final n = placeCount(saves);
  return n > 0 ? '장소 $n곳' : '내 장소';
}
