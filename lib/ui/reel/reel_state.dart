// 릴스 카드 상태와 포스터 얼굴 규칙(명세 §6.2-3, 웹 ui/reel/reel-card.tsx).
// - ReelState: found · analyzing · relocating(PATCH 뒤 위치 다시 찾는 중) · noLocation · notPlace
// - 포스터 번갈이 톤(웹 posterTone): 내 저장 목록(캐시)에 있으면 '그 종류에서 오래된 것부터 몇 번째인지'의 홀짝,
//   없으면(친구 장소·링크) id 홀짝 — 같은 종류 포스터가 격자에서 이웃해도 같은 면이 되지 않고, 새 저장이 와도 이미 있는 카드 톤은 안 바뀜.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cache/resource_key.dart';
import '../../data/models/save.dart';
import '../../data/providers.dart' show cacheProvider;

enum ReelState { found, analyzing, relocating, noLocation, notPlace }

ReelState reelStateOf(Save s, {bool relocating = false}) {
  if (relocating) return ReelState.relocating;
  return switch (s.place.status) {
    PlaceStatus.found => ReelState.found,
    PlaceStatus.analyzing => ReelState.analyzing,
    PlaceStatus.noLocation => ReelState.noLocation,
    PlaceStatus.notPlace => ReelState.notPlace,
  };
}

bool isFinding(ReelState s) => s == ReelState.analyzing || s == ReelState.relocating;

final Expando<Map<int, int>> _toneTables = Expando();

Map<int, int> _catOrder(List<Save> list) {
  final hit = _toneTables[list];
  if (hit != null) return hit;
  final t = <int, int>{};
  final seen = <PlaceCategory, int>{};
  final asc = [...list]..sort((a, b) => a.createdAt != b.createdAt ? a.createdAt.compareTo(b.createdAt) : a.id.compareTo(b.id));
  for (final s in asc) {
    final c = s.place.category;
    final k = seen[c] ?? 0;
    seen[c] = k + 1;
    t[s.id] = k;
  }
  _toneTables[list] = t;
  return t;
}

/// 번갈이 톤(bgAlt)인지. mySaves는 내 저장 목록(없으면 id 홀짝)
bool posterAlt(int id, List<Save>? mySaves) {
  final k = mySaves == null ? null : _catOrder(mySaves)[id];
  return (k ?? id) % 2 == 1;
}

/// 지금 캐시의 내 저장 목록(웹 peekSaves) — ProviderScope가 없거나 캐시가 비면 null
List<Save>? peekMySaves(BuildContext context) {
  if (context.getElementForInheritedWidgetOfExactType<UncontrolledProviderScope>() == null) return null;
  try {
    return ProviderScope.containerOf(context, listen: false).read(cacheProvider).peek<List<Save>>(ResKey.saves);
  } catch (_) {
    return null;
  }
}
