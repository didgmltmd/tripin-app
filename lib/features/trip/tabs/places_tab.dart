// T4a 장소 탭(명세 §7 T4a, W4 — 웹 screens/trip/places-tab.tsx): 투표할 장소 목록. 행마다 본 릴스의 세로 썸네일이 앞에 선다.
// 틀(T4)의 CustomScrollView 안에 들어가는 Sliver를 돌려준다. 서명은 바꾸지 않는다: const PlacesTab({super.key, required this.ctx})
// - 16 → 지도 띠 88(→ R3) → 12 → 정렬 줄 32 '투표 많은 순' → 장소 행(161, 사이 1pt 선)
// - 정렬은 탭에 들어올 때 한 번(꼭 × 3 + 좋아요 − 글쎄, 같으면 담은 시각 최근 순). 투표·폴링으로 다시 섞지 않는다.
//   폴링으로 새 장소가 오면 끝에 붙이고 펼쳐지며(250ms) 번쩍, 빠진 장소는 150ms 접힌다.
// - 행을 누른 채 100ms 머물면 위 지도 띠에서 그 핀이 강조(G18), 떼면 그 행부터 몰입 보기(trip 맥락), 꾹 = 미리보기 메뉴(여행 맥락 줄).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/hero_tags.dart';
import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/map/paper_map.dart';
import '../../../ui/reel/reel_card.dart';
import '../../../ui/sheets/preview_menu.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../util/format.dart' show placeCount;
import '../../places/howto_sheet.dart';
import '../../viewer/viewer_context.dart' show ViewerItem;
import '../trip_contexts.dart';
import '../trip_sheets_w4.dart' show openTripMap;
import '../trip_tab_ctx.dart';
import '../trip_viewer.dart';
import 'common_parts.dart';
import 'places_parts.dart';
import 'suggest_rail.dart';

class PlacesTab extends ConsumerWidget {
  const PlacesTab({super.key, required this.ctx});
  final TripTabCtx ctx;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _PlacesSliver(ctx: ctx);
}

class _PlacesSliver extends ConsumerStatefulWidget {
  const _PlacesSliver({required this.ctx});
  final TripTabCtx ctx;

  @override
  ConsumerState<_PlacesSliver> createState() => _PlacesSliverState();
}

class _PlacesSliverState extends ConsumerState<_PlacesSliver> {
  final PaperMapController _strip = PaperMapController();
  List<int> _order = const [];
  bool _init = false;
  bool _wasActive = false;
  final Set<int> _fresh = {};
  final Map<int, TripPlace> _seen = {};
  final Set<int> _leaving = {};
  final Map<int, Timer> _leaveTimers = {};
  final Map<int, GlobalKey> _rowKeys = {};

  TripTabCtx get ctx => widget.ctx;

  @override
  void dispose() {
    for (final t in _leaveTimers.values) {
      t.cancel();
    }
    super.dispose();
  }

  /// 들어올 때 한 번 정하는 순서 + 그 뒤 새 장소는 끝에(이 탭이 보이는 동안이면 펼쳐짐)
  void _syncOrder(List<TripPlace> places) {
    final active = ctx.active;
    if (!_init || (active && !_wasActive)) {
      _order = sortTripPlaceIds(places);
      _fresh.clear();
      _init = true;
    } else {
      final known = _order.toSet();
      final add = [for (final p in places) if (!known.contains(p.tripPlaceId)) p]..sort((a, b) => a.addedAt.compareTo(b.addedAt));
      if (add.isNotEmpty) {
        _order = [..._order, for (final p in add) p.tripPlaceId];
        if (active) _fresh.addAll([for (final p in add) p.tripPlaceId]);
      }
    }
    _wasActive = active;
    for (final p in places) {
      _seen[p.tripPlaceId] = p;
    }
    // 빠진 장소: 접히는 동안(150ms) 마지막 값으로 그린 뒤 순서에서 뺀다
    final live = {for (final p in places) p.tripPlaceId};
    for (final id in _order) {
      if (live.contains(id) || _leaving.contains(id)) continue;
      _leaving.add(id);
      final wait = active ? const Duration(milliseconds: 150) : Duration.zero;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _leaveTimers[id] = Timer(wait, () {
          _leaveTimers.remove(id);
          if (!mounted) return;
          setState(() {
            _leaving.remove(id);
            _seen.remove(id);
            _fresh.remove(id);
            _order = [for (final x in _order) if (x != id) x];
          });
        });
      });
    }
  }

  List<int> get _visibleOrder => [for (final id in _order) if (!_leaving.contains(id)) id];

  void _open(int tp) {
    final order = _visibleOrder;
    final i = order.indexOf(tp);
    if (i < 0) return;
    unawaited(openTripViewerFrom(context, ctx.tripId, orderTpIds: order, initialIndex: i, onClosingTo: _revealSave));
  }

  /// SM1: 몰입 보기가 멈출 때마다 지금 저장 — 그 행이 화면 밖이면 바로 보이게 jumpTo(닫기 손동작이 시작되기 전에 배치가 맞아 있게)
  void _revealSave(int saveId) {
    int? tp;
    for (final e in _seen.entries) {
      if (e.value.save.id == saveId) tp = e.key;
    }
    final key = tp == null ? null : _rowKeys[tp];
    final rowCtx = key?.currentContext;
    if (rowCtx == null) return;
    final rect = globalRectOf(rowCtx);
    final pos = Scrollable.maybeOf(rowCtx)?.position;
    if (rect == null || pos == null) return;
    final h = MediaQuery.sizeOf(context).height;
    final top = ctx.stickyTop + 44; // 붙은 탭 줄 아래
    final bottom = h - T.contentBottom(context) + T.s4;
    double delta = 0;
    if (rect.top < top) delta = rect.top - top - T.s2;
    if (rect.bottom > bottom) delta = rect.bottom - bottom + T.s2;
    if (delta == 0) return;
    pos.jumpTo((pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  void _preview(TripPlace p, Rect from) {
    final c = TripViewerContext(ctx.tripId, _visibleOrder);
    final item = ViewerItem(save: p.save, tripId: ctx.tripId, tp: p);
    unawaited(showPreviewMenu(
      context,
      // 떠오르는 동안 상자 크기가 바뀌어도 카드는 240×427로 배치하고 크기만 줄임(작은 칸에서 글자가 넘치지 않게)
      preview: FittedBox(child: SizedBox.fromSize(size: T.reelPreview, child: ReelCard(save: p.save, size: ReelSize.m, bare: true))),
      from: from,
      entries: tripPlaceMenu(context, ref, c, item),
      onPreviewTap: () => _open(p.tripPlaceId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(cachedProvider(ResKey.trip(ctx.tripId))).data as TripDetail?;
    if (d == null) {
      return const SliverToBoxAdapter(
        child: DelayedSkeleton(loading: true, skeleton: PlacesTabSkeleton(), child: SizedBox.shrink()),
      );
    }
    final places = d.places;
    _syncOrder(places);
    final byId = {for (final p in places) p.tripPlaceId: p};
    final rows = [
      for (final id in _order)
        if ((byId[id] ?? _seen[id]) != null) (p: (byId[id] ?? _seen[id])!, leaving: byId[id] == null),
    ];

    if (places.isEmpty && rows.isEmpty) {
      final saves = ref.watch(savesProvider).data;
      return SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TripPlacesEmpty(
              saves: saves == null ? null : placeCount(saves),
              onPick: (r) => ctx.openPickSaves(from: r),
              onHowto: (r) => unawaited(showHowtoSheet(context, from: r)),
            ),
            // 아직 아무것도 안 담은 여행: 내 저장에서 어울리는 곳을 바로 담을 수 있게
            TripSuggestRail(tripId: ctx.tripId),
          ],
        ),
      );
    }

    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final points = [for (final p in places) ?tripPoint(p)];
    final tag = HeroScope.trip(ctx.tripId);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(T.gutter, T.s4, T.gutter, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TripMapStrip(
                  points: points,
                  controller: _strip,
                  title: d.trip.title,
                  onOpen: () => unawaited(openTripMap(context, ctx.tripId)),
                ),
                const SizedBox(height: T.s3),
                SizedBox(
                  height: 32,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('투표 많은 순', style: t.caption.copyWith(color: c.text2)),
                  ),
                ),
              ],
            ),
          ),
        ),
        // 행은 Column으로 모두 배치한다(SM1 칸으로 돌아가기 — 화면 밖 행도 자리를 잴 수 있게. 여행 장소는 수십 곳 안)
        SliverToBoxAdapter(
          child: Semantics(
            label: '여행 장소',
            container: true,
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const RowLine(),
                  TripPlaceRow(
                    key: _rowKeys.putIfAbsent(rows[i].p.tripPlaceId, GlobalKey.new),
                    place: rows[i].p,
                    tripId: ctx.tripId,
                    members: d.members.length,
                    heroTag: reelHeroTag(tag, rows[i].p.save.id),
                    grow: _fresh.contains(rows[i].p.tripPlaceId),
                    leaving: rows[i].leaving,
                    onOpen: () => _open(rows[i].p.tripPlaceId),
                    onLongPress: (r) => _preview(rows[i].p, r),
                    onHold: (on) => _strip.highlight(on ? rows[i].p.tripPlaceId : null),
                  ),
                ],
              ],
            ),
          ),
        ),
        // 내 저장에서 이 여행에 어울리는 곳(없으면 자리도 없음)
        SliverToBoxAdapter(child: TripSuggestRail(tripId: ctx.tripId)),
      ],
    );
  }
}
