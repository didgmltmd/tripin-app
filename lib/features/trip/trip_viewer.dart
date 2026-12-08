// V1 여행 맥락 3종 열기(trip·vote·route, W4). 화면은 W2의 openViewer를 그대로 쓰고, 맥락은 trip_contexts.dart.
// 서명(§11.2)은 바꾸지 않는다. 장소 탭·일정 탭이 SM1 '지금 보는 릴스의 칸으로 돌아가기'를 하려고 onClosingTo를 넘기는
// 같은 꼴의 함수(…From)를 하나씩 더 둔다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../viewer/open_viewer.dart';
import 'trip_contexts.dart';

/// 여행 장소 몰입 보기(T4a 행 떼기 — 지금 목록 순, 그 행부터)
Future<void> openTripViewer(BuildContext context, int tripId, {required List<int> orderTpIds, required int initialIndex}) =>
    openTripViewerFrom(context, tripId, orderTpIds: orderTpIds, initialIndex: initialIndex);

/// openTripViewer + 페이지가 멈출 때마다 지금 저장 id(SM1 — 부른 목록이 그 칸을 보이게 둠)
Future<void> openTripViewerFrom(
  BuildContext context,
  int tripId, {
  required List<int> orderTpIds,
  required int initialIndex,
  ValueChanged<int>? onClosingTo,
}) {
  final ctx = TripViewerContext(tripId, orderTpIds);
  final n = orderTpIds.length;
  return openViewer(context, ctx, initialIndex: n == 0 ? 0 : initialIndex.clamp(0, n - 1), onClosingTo: onClosingTo);
}

/// 넘기며 투표(SM10) — 열 때 '내가 투표 안 한 곳'(장소 탭 순). 할 일 칩 사각에서 화면 가득(sourceRect).
Future<void> openVoteViewer(BuildContext context, int tripId, {Rect? sourceRect}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final d = container.read(cacheProvider).peek<TripDetail>(ResKey.trip(tripId));
  final places = d?.places ?? const <TripPlace>[];
  final byTp = {for (final p in places) p.tripPlaceId: p};
  final order = [for (final id in sortTripPlaceIds(places)) if (byTp[id]!.myVote == null) id];
  final ctx = VoteViewerContext(tripId, order, {for (final p in places) p.tripPlaceId});
  return openViewer(context, ctx, initialIndex: 0, sourceRect: sourceRect);
}

/// 동선 따라 넘기기(SM11) — 그날 정류장 순, 누른 정류장부터
Future<void> openRouteViewer(BuildContext context, int tripId, {required int dayIndex, required int stopIndex}) =>
    openRouteViewerFrom(context, tripId, dayIndex: dayIndex, stopIndex: stopIndex);

/// openRouteViewer + onClosingTo(SM1)
Future<void> openRouteViewerFrom(
  BuildContext context,
  int tripId, {
  required int dayIndex,
  required int stopIndex,
  ValueChanged<int>? onClosingTo,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final cache = container.read(cacheProvider);
  final d = cache.peek<TripDetail>(ResKey.trip(tripId));
  final plan = cache.peek<Plan>(ResKey.plan(tripId));
  final stops = plan != null && dayIndex >= 0 && dayIndex < plan.days.length ? plan.days[dayIndex].stops : const <PlanStop>[];
  final known = {for (final p in d?.places ?? const <TripPlace>[]) p.tripPlaceId};
  // 저장을 못 찾은 정류장은 맥락 항목에서 빠지므로 그만큼 앞으로 당긴다
  var index = 0;
  for (var i = 0; i < stops.length && i < stopIndex; i++) {
    if (known.contains(stops[i].id)) index++;
  }
  return openViewer(context, RouteViewerContext(tripId, dayIndex), initialIndex: index, onClosingTo: onClosingTo);
}
