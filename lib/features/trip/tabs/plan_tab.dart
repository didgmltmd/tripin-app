// T4b 일정 탭(명세 §7 T4b, W4 — 웹 screens/trip/plan-tab.tsx 순서·문구·상태 그대로, 앱에서 바뀐 것만 다름).
// 틀(T4)의 CustomScrollView 안에 들어가는 Sliver를 돌려준다. 서명은 바꾸지 않는다: const PlanTab({super.key, required this.ctx})
// 머리 줄 44(→ R4) → 8 → 일차 칩 52 → 12 → 그날 지도 260 → 12 → '이동 약 {km}km' 18 → 정류장 목록 → 16
// → [이 날 경로를 지도 앱에서 열기] → 24 → '일정에 없는 곳 {n}' → 24 → 다녀온 곳 체크 → (여행이 끝났으면) 여행 기록 영상.
// - 여행 중(오늘 날짜의 일정이 있음): 머리 줄 위에 '오늘' 카드(today/today_card.dart)와 처음 고른 날 = 오늘.
// - 데이터: planProvider(id) — 탭이 보일 때만 받는다. 다시 받는 조건(웹 그대로): 장소 서명이 바뀌면 즉시, 투표 합계만 바뀌면 3초 디바운스,
//   안 보이는 동안 바뀌면 보일 때 한 번. 다시 계산 중 = 칩 줄 위 2pt 흐름 줄 + 머리 줄 '동선을 다시 짜는 중이에요'.
// - 일차를 바꾸면(또는 이 탭이 첫 그림이면) SM12: 경로가 그려지며 번호 핀이 그 자리를 지날 때 떨어지고, 아래 정류장 줄이 40ms 간격으로 올라옴.
// - 그날 지도는 가로 밀기를 받지 않는다(누르면 R3만). 일차는 칩으로만.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/hero_tags.dart';
import '../../../copy/copy.dart' show kPlanFailText;
import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/graphics/scenes/empty_scene.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/map/paper_map.dart' show MapPoint;
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/disclosure.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../util/clock.dart';
import '../../../util/format.dart';
import '../../place/open_place_face.dart';
import '../facts/facts_logic.dart';
import '../facts/facts_sheets.dart' show showTripFacts;
import '../more/more_logic.dart' show dayCalendarNote, daySplitText, planHasCalendar;
import '../more/split_sheets.dart' show showSplitsSheet;
import '../more/recap_sheet.dart' show showRecapSheet;
import '../more/visit_sheet.dart';
import '../today/today_card.dart';
import '../today/today_logic.dart' show todayIndex, tripEnded;
import 'route_suggest.dart';
import '../../viewer/viewer_context.dart' show ViewerItem;
import '../trip_contexts.dart' show TripViewerContext, sortTripPlaceIds;
import '../trip_sheets_w4.dart' show openTripMap;
import '../trip_tab_ctx.dart';
import '../trip_viewer.dart';
import 'common_parts.dart';
import 'plan_parts.dart';

/// 투표 합계만 바뀌었을 때 다시 계산까지 기다리는 시간(웹 VOTE_DEBOUNCE_MS)
const kPlanVoteDebounce = Duration(seconds: 3);

class PlanTab extends ConsumerWidget {
  const PlanTab({super.key, required this.ctx});
  final TripTabCtx ctx;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _PlanSliver(ctx: ctx);
}

/// 일정 서명: 무엇이 바뀌면 일정을 다시 받나(웹 placeSig · voteSig)
({String place, String vote}) planSig(TripDetail d) {
  final t = d.trip;
  final sorted = [...d.places]..sort((a, b) => a.tripPlaceId.compareTo(b.tripPlaceId));
  final place = jsonEncode([
    t.startDate,
    t.endDate,
    t.pace,
    t.lodging,
    factsSig(d),
    [
      for (final p in sorted)
        [p.tripPlaceId, p.save.title, p.save.place.lat, p.save.place.lng, p.save.place.rawStatus, p.save.place.category.name],
    ],
  ]);
  final vote = jsonEncode([
    for (final p in sorted) [p.tripPlaceId, p.votes.must * 3 + p.votes.like - p.votes.dislike, p.votes.must > 0],
  ]);
  return (place: place, vote: vote);
}

/// 일정 머리 줄 알림(우선순위대로 하나만, 없으면 null) — 웹 planAlert
String? planAlert(TripDetail detail, Plan plan, bool recalc) {
  if (recalc) return '동선을 다시 짜는 중이에요';
  final analyzing = plan.unplaced.where((u) => u.reason == 'analyzing').length;
  if (analyzing > 0) return '$analyzing곳은 아직 위치를 찾는 중이에요';
  if (plan.days.isNotEmpty && plan.days.every((d) => d.date == null)) return '날짜가 없어 ${plan.days.length}일로 나눠 봤어요';
  final start = plan.start;
  if ((detail.trip.lodging ?? '').isNotEmpty && start != null && !start.exact) return '숙소 위치를 못 찾아 시내 중심에서 출발해요';
  if (start == null) return '출발점이 없어 투표가 많은 곳부터 이어 짰어요';
  if (wantsFlightNudge(detail)) return kPlanFactsNudge;
  return null;
}

/// 그날 경로를 Google 지도 길찾기로. 정류장 2곳 미만이거나 경유지가 한도(터치 기기 3)를 넘으면 null — 웹 routeUrl
String? planRouteUrl(Plan plan, PlanDay day, {int limit = 3}) {
  final stops = day.stops;
  if (stops.length < 2) return null;
  String pt(double lat, double lng) => '$lat,$lng';
  final start = plan.start != null && plan.start!.exact ? plan.start : null;
  final origin = start != null ? pt(start.lat, start.lng) : pt(stops.first.lat, stops.first.lng);
  final dest = pt(stops.last.lat, stops.last.lng);
  final via = (start != null ? stops : stops.skip(1).toList()).toList();
  if (via.isNotEmpty) via.removeLast();
  if (via.length > limit) return null;
  final q = <String, String>{'api': '1', 'origin': origin, 'destination': dest};
  if (via.isNotEmpty) q['waypoints'] = via.map((s) => pt(s.lat, s.lng)).join('|');
  return Uri.https('www.google.com', '/maps/dir/', q).toString();
}

/// '일정에 없는 곳': 서버가 알려 준 곳(찾는 중 제외) + 말없이 빠진 숙소 — 웹 offPlan
List<({int id, String name, String meta})> offPlan(TripDetail detail, Plan plan) {
  final titleOf = {for (final p in detail.places) p.tripPlaceId: p.save.title};
  final out = [
    for (final u in plan.unplaced)
      if (u.reason != 'analyzing')
        (
          id: u.id,
          name: titleOf[u.id] ?? u.name,
          meta: u.reason == 'no_room' ? '일정이 꽉 찼어요 · 투표가 많은 곳부터 넣었어요' : '위치를 못 찾았어요',
        ),
  ];
  final inPlan = {for (final d in plan.days) for (final s in d.stops) s.id};
  final told = {for (final u in plan.unplaced) u.id};
  for (final p in detail.places) {
    final pl = p.save.place;
    if (pl.lat == null || pl.lng == null || inPlan.contains(p.tripPlaceId) || told.contains(p.tripPlaceId)) continue;
    if (pl.category != PlaceCategory.stay) continue;
    out.add((id: p.tripPlaceId, name: p.save.title, meta: '숙소는 일정에 넣지 않아요'));
  }
  return out;
}

class _PlanSliver extends ConsumerStatefulWidget {
  const _PlanSliver({required this.ctx});
  final TripTabCtx ctx;

  @override
  ConsumerState<_PlanSliver> createState() => _PlanSliverState();
}

class _PlanSliverState extends ConsumerState<_PlanSliver> {
  TripTabCtx get ctx => widget.ctx;

  late bool _opened = ctx.active;
  bool _wasActive = false;
  ({String place, String vote})? _asked;
  ({String place, String vote})? _shown;
  int? _shownStamp;
  Timer? _debounce;
  String? _debounceVote;
  int _inflight = 0;

  int? _sel;
  int _drawSeq = 0;
  bool _skeletonShown = false;
  bool _decided = false;
  final Map<int, GlobalKey> _stopKeys = {};

  @override
  void didUpdateWidget(_PlanSliver old) {
    super.didUpdateWidget(old);
    if (ctx.active) _opened = true;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  // ---------- 다시 계산 ----------

  void _refetch() {
    _asked = _sig;
    setState(() => _inflight++);
    unawaited(ref.read(planProvider(ctx.tripId).notifier).refresh().then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (mounted) setState(() => _inflight = _inflight > 0 ? _inflight - 1 : 0);
    }));
  }

  ({String place, String vote})? _sig;

  /// 서명이 바뀌었는지 보고 다시 받기를 정한다(빌드 뒤에 — 빌드 중 setState 금지)
  void _recalc(bool hasPlan) {
    final now = _sig;
    if (now == null) return;
    if (!ctx.active) {
      _wasActive = false;
      _debounce?.cancel();
      _debounce = null;
      return;
    }
    final became = !_wasActive;
    _wasActive = true;
    if (became) {
      final s = _shown;
      if (hasPlan && s != null && (s.place != now.place || s.vote != now.vote)) {
        _refetch();
      } else {
        _asked = now;
      }
      return;
    }
    final a = _asked;
    if (a == null) {
      _asked = now;
      return;
    }
    if (a.place != now.place) {
      _debounce?.cancel();
      _debounce = null;
      _refetch();
      return;
    }
    if (a.vote != now.vote) {
      if (_debounce != null && _debounceVote == now.vote) return;
      _debounce?.cancel();
      _debounceVote = now.vote;
      setState(() {});
      _debounce = Timer(kPlanVoteDebounce, () {
        _debounce = null;
        if (mounted) _refetch();
      });
      return;
    }
    if (_debounce != null) {
      _debounce!.cancel();
      _debounce = null;
      setState(() {});
    }
  }

  bool get _recalcOn => _debounce != null || _inflight > 0;

  // ---------- 손 ----------

  void _selectDay(int i) {
    setState(() {
      _sel = i;
      _drawSeq++;
    });
  }

  void _openStop(int day, int stopIndex) {
    unawaited(openRouteViewerFrom(context, ctx.tripId, dayIndex: day, stopIndex: stopIndex, onClosingTo: _revealStop));
  }

  /// SM1: 동선 몰입 보기가 멈출 때마다 지금 저장 — 그 정류장 줄이 화면 밖이면 바로 보이게
  void _revealStop(int saveId) {
    final d = ref.read(cachedProvider(ResKey.trip(ctx.tripId))).data as TripDetail?;
    int? tp;
    for (final p in d?.places ?? const <TripPlace>[]) {
      if (p.save.id == saveId) tp = p.tripPlaceId;
    }
    final rowCtx = tp == null ? null : _stopKeys[tp]?.currentContext;
    if (rowCtx == null) return;
    final rect = globalRectOf(rowCtx);
    final pos = Scrollable.maybeOf(rowCtx)?.position;
    if (rect == null || pos == null) return;
    final h = MediaQuery.sizeOf(context).height;
    final top = ctx.stickyTop + 44;
    final bottom = h - T.contentBottom(context) + T.s4;
    double delta = 0;
    if (rect.top < top) delta = rect.top - top - T.s2;
    if (rect.bottom > bottom) delta = rect.bottom - bottom + T.s2;
    if (delta != 0) pos.jumpTo((pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(cachedProvider(ResKey.trip(ctx.tripId))).data as TripDetail?;
    if (d == null) {
      return SliverToBoxAdapter(
        child: DelayedSkeleton(
          loading: true,
          skeleton: const PlanSkeleton(),
          onSkeletonShown: () => _skeletonShown = true,
          child: const SizedBox.shrink(),
        ),
      );
    }
    if (d.places.isEmpty) {
      return SliverToBoxAdapter(child: _PlanEmpty(onPick: (r) => ctx.openPickSaves(from: r)));
    }
    if (!_opened) return const SliverToBoxAdapter(child: SizedBox.shrink());
    final plan = ref.watch(planProvider(ctx.tripId));
    _sig = planSig(d);
    if (plan.hasData && plan.stamp != _shownStamp) {
      _shownStamp = plan.stamp;
      _shown = _asked ?? _sig;
    }
    final hasPlan = plan.hasData;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _recalc(hasPlan);
    });

    final p = plan.data;
    if (p == null) {
      if (plan.failed && plan.error != null) {
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: T.s2),
            child: ErrorView(
              plan.error!,
              retry: () => unawaited(ref.read(planProvider(ctx.tripId).notifier).refresh().then<void>((_) {}, onError: (Object _) {})),
              inlineTitle: kPlanFailText,
              minHeight: 376,
            ),
          ),
        );
      }
      return SliverToBoxAdapter(
        child: DelayedSkeleton(
          loading: true,
          skeleton: const PlanSkeleton(),
          onSkeletonShown: () => _skeletonShown = true,
          child: const SizedBox.shrink(),
        ),
      );
    }
    // 첫 그림 연출: 이 화면에 처음 보인 탭이 일정이고, 그 사이 스켈레톤을 보이지 않았을 때만(한 번 정함)
    if (!_decided) {
      _decided = true;
      if (ctx.firstPlay && !_skeletonShown && !reduceMotion(context)) _drawSeq = 1;
    }
    return _content(context, d, p);
  }

  Widget _content(BuildContext context, TripDetail d, Plan plan) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final days = plan.days;
    final n = days.length;
    final now = AppClock.now();
    final today = todayIndex(plan, now);
    final init = ctx.initialDay ?? today ?? 0;
    final sel = n == 0 ? 0 : (_sel ?? init).clamp(0, n - 1);
    final day = n == 0 ? null : days[sel];
    final pace = paceInfo(d.trip.pace);
    final alert = planAlert(d, plan, _recalcOn);
    final unplaced = offPlan(d, plan);
    final url = day == null ? null : planRouteUrl(plan, day);
    final points = day == null ? const <MapPoint>[] : dayPoints(plan, day, d.trip.lodging);
    final route = day == null ? null : dayRoute(plan, day);
    final saveOf = {for (final p in d.places) p.tripPlaceId: p.save};
    final heroScope = HeroScope.plan(ctx.tripId);
    final range = d.trip.startDate == null ? null : (from: d.trip.startDate!, to: d.trip.endDate ?? d.trip.startDate!);
    final cal = range == null ? const CalendarInfo() : (ref.watch(calendarProvider(range)).valueOrNull ?? const CalendarInfo());

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: T.s2),
          // 여행 중: 오늘의 다음 정류장·길찾기·다녀왔어요·다시 만날 시각 알림
          if (today != null)
            TodayCard(
              key: ValueKey('today-$today'),
              tripId: ctx.tripId,
              day: days[today],
              dayIndex: today,
              lastDay: today == n - 1,
              onOpenStop: (i) => _openStop(today, i),
            ),
          PlanHead(
            alert: alert,
            paceText: '${pace.label} · 하루 ${pace.perDay}곳',
            // 항공편 권유 줄이면 바로 넣는 시트로, 그 밖에는 여행 정보(R4)로
            openLabel: alert == kPlanFactsNudge ? '항공편·숙소 넣기' : '여행 정보 보기',
            onOpen: alert == kPlanFactsNudge ? () => unawaited(showTripFacts(context, ctx.tripId)) : ctx.openTripInfo,
          ),
          const SizedBox(height: T.s2),
          DayChips(days: days, sel: sel, recalc: _recalcOn, onSelect: _selectDay),
          const SizedBox(height: T.s3),
          // 항공편·숙소에 맞춘 날이 하나라도 있으면 모든 날에 같은 높이의 한 줄(그날 일정을 짤 수 있는 시각)을 둔다
          if (day != null && planHasWindows(plan)) DayWindowLine(day: day),
          // 공휴일·혼잡 시기: 여행 중 한 날이라도 있으면 날마다 같은 높이의 줄(없는 날은 빈 줄)
          if (day != null && planHasCalendar(plan, cal)) DayCalendarLine(text: dayCalendarNote(day.date, cal, edge: sel == 0 || sel == n - 1) ?? ''),
          // 그날 따로 다니는 구간(누르면 따로 다니는 시간 시트)
          if (day != null)
            for (final sp in day.splits)
              DaySplitLine(
                key: ValueKey('day-split-${sp.splitId}'),
                text: daySplitText(sp, me: ctx.me.id, names: {for (final m in d.members) m.id: m.nickname}),
                late: sp.groups.any((g) => g.lateMin > 0),
                onTap: () => unawaited(showSplitsSheet(context, ctx.tripId)),
              ),
          if (day != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: PlanDayMap(
                points: points,
                route: route,
                hasStart: plan.start != null,
                drawSeq: _drawSeq,
                emptyCenter: day.center ?? (plan.start == null ? null : LatLngLite(plan.start!.lat, plan.start!.lng)),
                label: '${sel + 1}일차 지도',
                onTap: () => unawaited(openTripMap(context, ctx.tripId, dayIndex: sel)),
              ),
            ),
          const SizedBox(height: T.s3),
          SizedBox(
            height: 18,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: Text(day == null ? '' : totalKmText(day), style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
            ),
          ),
          if (day != null)
            _DayStops(
              key: ValueKey('stops-$sel'),
              plan: plan,
              day: day,
              dayIndex: sel,
              saveOf: saveOf,
              heroScope: heroScope,
              draw: _drawSeq > 0,
              stopKeys: _stopKeys,
              onOpen: (i) => _openStop(sel, i),
            ),
          if (url != null) ...[
            const SizedBox(height: T.s4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: TButton(
                '이 날 경로를 지도 앱에서 열기',
                size: TButtonSize.m,
                tone: TButtonTone.secondary,
                icon: TI.route,
                full: true,
                onPressed: () => unawaited(openMapUrl(url)),
              ),
            ),
          ],
          if (unplaced.isNotEmpty) ...[
            const SizedBox(height: T.s6),
            Disclosure(
              '일정에 없는 곳 ${unplaced.length}',
              child: Column(
                children: [
                  for (final u in unplaced)
                    ListRow(
                      key: ValueKey('off-${u.id}'),
                      title: u.name,
                      meta: u.meta,
                      ugcTitle: true,
                      trailing: TripinIcon(TI.chevronRight, size: 20, color: c.text3),
                      onTap: () => _openOff(d, u.id),
                    ),
                ],
              ),
            ),
          ],
          // 같은 도시를 다녀온 사람들의 공개 동선(없으면 자리도 없음)
          TripRouteSuggestions(tripId: ctx.tripId, city: d.trip.city),
          // 여행이 시작되면(날짜 없는 여행은 언제나) 다녀온 곳 체크
          if (visitsOpen(d.trip, now)) ...[
            const SizedBox(height: T.s5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: TButton(
                '다녀온 곳 체크하기',
                size: TButtonSize.m,
                tone: TButtonTone.secondary,
                icon: TI.checkCircle,
                full: true,
                onPressed: () => unawaited(showVisitSheet(context, ctx.tripId)),
              ),
            ),
          ],
          // 여행이 끝나면 기록 영상
          if (tripEnded(d.trip, now)) ...[
            const SizedBox(height: T.s3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: TButton(
                '여행 기록 영상 만들기',
                size: TButtonSize.m,
                tone: TButtonTone.secondary,
                icon: TI.reel,
                full: true,
                onPressed: () => unawaited(showRecapSheet(context, ctx.tripId)),
              ),
            ),
          ],
          const SizedBox(height: T.s6),
        ],
      ),
    );
  }

  /// '일정에 없는 곳' 행 → 그 장소의 장소 면(V2, 여행 맥락)
  void _openOff(TripDetail d, int tp) {
    TripPlace? p;
    for (final x in d.places) {
      if (x.tripPlaceId == tp) p = x;
    }
    if (p == null) return;
    final c = TripViewerContext(ctx.tripId, sortTripPlaceIds(d.places));
    unawaited(openPlaceFace(context, c, ViewerItem(save: p.save, tripId: ctx.tripId, tp: p)));
  }
}

/// 장소 0: '장소를 담으면 하루 동선을 짜 드려요' + [장소 담기](그 버튼 사각에서 R2) — 웹 plan-empty
class _PlanEmpty extends StatefulWidget {
  const _PlanEmpty({required this.onPick});
  final void Function(Rect from) onPick;

  @override
  State<_PlanEmpty> createState() => _PlanEmptyState();
}

class _PlanEmptyState extends State<_PlanEmpty> {
  final GlobalKey _btn = GlobalKey();

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 360),
        child: Padding(
          padding: const EdgeInsets.only(top: T.s8, bottom: T.s6),
          child: StatusView(
            mode: StatusMode.section,
            scene: EmptySceneKind.plan,
            title: '장소를 담으면 하루 동선을 짜 드려요',
            extra: Padding(
              padding: const EdgeInsets.only(top: T.s2),
              child: KeyedSubtree(
                key: _btn,
                child: TButton('장소 담기', icon: TI.plus, onPressed: () => widget.onPick(globalRectOf(_btn.currentContext) ?? Rect.zero)),
              ),
            ),
          ),
        ),
      );
}

/// 고른 날의 정류장. 이 날을 처음 그릴 때(draw) 줄이 40ms 간격으로 아래 8에서 올라오고(상한 5) 세로 점선이 그려진다.
/// 같은 날 다시 계산으로 새로 들어온 정류장만 번쩍(날을 바꿔 새로 그린 줄은 번쩍이지 않음).
class _DayStops extends StatefulWidget {
  const _DayStops({
    super.key,
    required this.plan,
    required this.day,
    required this.dayIndex,
    required this.saveOf,
    required this.heroScope,
    required this.draw,
    required this.stopKeys,
    required this.onOpen,
  });

  final Plan plan;
  final PlanDay day;
  final int dayIndex;
  final Map<int, Save> saveOf;
  final String heroScope;
  final bool draw;
  final Map<int, GlobalKey> stopKeys;
  final ValueChanged<int> onOpen;

  @override
  State<_DayStops> createState() => _DayStopsState();
}

class _DayStopsState extends State<_DayStops> with SingleTickerProviderStateMixin {
  late final AnimationController _in;
  late final bool _play;
  Set<int>? _seen;
  final Map<int, int> _flash = {};
  final Map<int, String> _sig = {};

  @override
  void initState() {
    super.initState();
    _play = widget.draw;
    final n = widget.day.stops.length.clamp(0, 5);
    _in = AnimationController(vsync: this, duration: Dur.base + Stagger.of(n, step: Stagger.item, max: Stagger.maxItem), value: _play ? 0 : 1);
    _seen = {for (final s in widget.day.stops) s.id};
    for (final s in widget.day.stops) {
      _sig[s.id] = _stopSig(s, widget.day.stops.indexOf(s));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_play && _in.value == 0 && !_in.isAnimating) {
      if (reduceMotion(context)) {
        _in.value = 1;
      } else {
        unawaited(_in.forward());
      }
    }
  }

  String _stopSig(PlanStop s, int i) => '${i + 1}|${s.name}|${s.arrive}|${s.leave}';

  @override
  void didUpdateWidget(_DayStops old) {
    super.didUpdateWidget(old);
    final stops = widget.day.stops;
    for (var i = 0; i < stops.length; i++) {
      final s = stops[i];
      final sig = _stopSig(s, i);
      final fresh = !(_seen?.contains(s.id) ?? true);
      if (fresh || (_sig[s.id] != null && _sig[s.id] != sig)) _flash[s.id] = (_flash[s.id] ?? 0) + 1;
      _sig[s.id] = sig;
    }
    _seen = {for (final s in stops) s.id};
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  /// i번째 줄의 등장 진행(0~1): 40ms 간격(상한 5), 각 250ms
  double _rise(int i) {
    final total = _in.duration!.inMicroseconds;
    if (total == 0) return 1;
    final start = Stagger.of(i, step: Stagger.item, max: Stagger.maxItem).inMicroseconds / total;
    final len = Dur.base.inMicroseconds / total;
    return Ease.out.transform(((_in.value - start) / len).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final stops = widget.day.stops;
    if (stops.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, 0),
        child: Text('이 날은 일정이 없어요 · 장소를 더 담으면 채워져요', style: t.body2.copyWith(color: c.text2)),
      );
    }
    return AnimatedBuilder(
      animation: _in,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < stops.length; i++)
            Builder(
              key: ValueKey('stop-${stops[i].id}'),
              builder: (context) {
                final s = stops[i];
                final leg = legText(widget.plan, i, s);
                final free = freeTimeText(i > 0 ? stops[i - 1] : null, s);
                final r = _rise(i);
                final save = widget.saveOf[s.id];
                return FadeTransition(
                  opacity: _in.drive(_RiseTween(this, i)),
                  child: Transform.translate(
                    offset: Offset(0, Move.y * (1 - r)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (leg != null) LegRow(text: leg, walk: s.mode != 'transit', free: free, draw: r),
                        FlashBox(
                          key: widget.stopKeys.putIfAbsent(s.id, GlobalKey.new),
                          seq: _flash[s.id] ?? 0,
                          child: StopRow(
                            stop: s,
                            num: i + 1,
                            save: save,
                            heroTag: save == null ? null : reelHeroTag(widget.heroScope, save.id),
                            numScale: _play ? (0.4 + 0.6 * r) : 1,
                            onTap: () => widget.onOpen(i),
                            onDirections: s.directionsUrl == null ? null : () => unawaited(openMapUrl(s.directionsUrl!)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// i번째 줄 등장 진행(FadeTransition용 — 큰 서브트리에 Opacity를 쓰지 않음)
class _RiseTween extends Animatable<double> {
  _RiseTween(this.state, this.i);
  final _DayStopsState state;
  final int i;

  @override
  double transform(double t) => state._rise(i);
}
