// T4 여행 상세 틀(명세 §7 T4, 웹 screens/trip/index.tsx). 탭 몸통(장소·일정·준비물)은 W4의 PlacesTab·PlanTab·CheckTab(Sliver).
// 배치(390×844, 위 안전 영역 47):
//   0~176   CityArt band(TripBand) — 화면 맨 위부터, 위로 스크롤하면 0.5배 속도로 올라감(시차)
//   47~103  위 바(TopBar 56): s < s*(=47)이면 투명 + ←·⋯는 raised 원 36, s ≥ s*이면 bg 불투명(150ms), s ≥ s* + 64이면 가운데 제목
//   150     머리 티켓 header 110(옆 20) — 띠 아래 26을 덮음
//   272     할 일 줄 44 · 328 탭 줄 44(스크롤하면 위 바 아랫변에 붙음) · 372~ 탭 본문
// 본문 스크롤(티켓·할 일·탭 줄·탭 본문)은 언제나 바 아랫변(오프라인이면 띠 아랫변)에서 잘린다(ClipRect) — 띠만 바 뒤로 비친다.
// 데이터: tripProvider(id) + PollScope(trip(id), 5초) 하나. extra.seed(목록 Trip)가 있으면 머리를 바로 그림.
// 처음 탭: focus > tab > 여행마다 기억한 탭(prefs) > 장소. 탭을 바꿀 때마다 기억. 알약 행동: 장소·일정 '장소 담기', 준비물 '준비물 추가'.
// 첫 진입 연출(PlayOnce): 띠 시차 → 루트(300ms 뒤 700ms) → (티켓 밖에서 왔으면 티켓 올라옴·D-day 넘김) → 아바타 톡(420ms) → 할 일·탭 줄
//   페이드(600ms, 150ms). 티켓에서 왔으면 Hero(450ms)가 끝난 뒤, 완료(/done) 밑에서 만들어졌으면 덮임이 풀리고 TicketAnchors가
//   release된 뒤(SM14) 시작한다.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/route_watch.dart';
import '../../app/shell.dart';
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/poll/poll_scope.dart';
import '../../data/providers.dart';
import '../../copy/status_copy.dart' show StatusKind;
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/motion/play_once.dart';
import '../../ui/routes/covered_scope.dart';
import '../../ui/routes/hero_fade_page.dart' show kHeroFadeIn;
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/icon_btn.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/pin_refresh.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/top_bar.dart';
import 'tabs/check_parts.dart' show CheckSkeleton;
import 'tabs/check_tab.dart';
import 'tabs/places_parts.dart' show PlacesTabSkeleton;
import 'tabs/places_tab.dart';
import 'tabs/plan_parts.dart' show PlanSkeleton;
import 'tabs/plan_tab.dart';
import 'todo_row.dart';
import 'trip_header.dart';
import 'trip_sheets.dart';
import 'trip_sheets_w4.dart';
import 'trip_tab_ctx.dart';
import 'trip_tabs_bar.dart';
import 'trip_viewer.dart';
import '../trips/trips_logic.dart' show tripToday;

export 'trip_tab_ctx.dart' show TripOpen, TripTabId;

class TripScreen extends ConsumerStatefulWidget {
  const TripScreen({super.key, required this.tripId, this.tab, this.focus, this.day, this.invite = false, this.open});

  final int tripId;

  /// `?tab=places|plan|check`
  final TripTabId? tab;

  /// `?focus=unvoted|mine|unassigned`
  final TodoId? focus;

  /// `?day=<0부터>`
  final int? day;

  /// `?invite=1` → 첫 프레임 뒤 R5 한 번
  final bool invite;

  /// extra(티켓에서 열었는지 · 목록의 Trip)
  final TripOpen? open;

  @override
  ConsumerState<TripScreen> createState() => _TripScreenState();
}

/// 장소 면 바닥 줄 '{여행}에 담겨 있어요 ›' → 지금 가지 Navigator에 coveredCupertinoRoute로 push(§5.2).
/// ←·가장자리 밀기가 장소 면으로 돌아온다.
Future<void> openTripScreen(BuildContext context, int tripId, {Trip? seed}) => Navigator.of(context).push<void>(
      coveredCupertinoRoute<void>((_) => TripScreen(tripId: tripId, open: TripOpen(seed: seed))),
    );

/// 불투명 전환 문턱 s* = 티켓 시작 y − 바 아랫변 = 103 − 56 = 47(기기와 무관)
const double kTripSolidAt = 47;

/// 가운데 제목이 나타나는 스크롤(티켓 제목 줄 아랫변이 바 아랫변을 지날 때)
const double kTripTitleAt = kTripSolidAt + 64;

/// 첫 진입 박자(연출 시작 기준)
const Duration _kCrewAt = Duration(milliseconds: 420);
const Duration _kChromeAt = Duration(milliseconds: 600);

class _TripScreenState extends ConsumerState<TripScreen> with TickerProviderStateMixin {
  late TripTabId _tab = _initialTab();
  late final Set<TripTabId> _visited = {_tab};
  final ValueNotifier<int> _addItem = ValueNotifier(0);
  late final ValueNotifier<PillAction?> _action = ValueNotifier(_actionFor(_tab));
  ({TodoId target, int seq})? _focus;

  // 스크롤 연동
  final ValueNotifier<double> _offset = ValueNotifier(0);
  final ValueNotifier<bool> _bandVisible = ValueNotifier(true);
  late final AnimationController _bar;
  bool _solid = false;
  bool _titleShown = false;
  final GlobalKey _tabsMark = GlobalKey(debugLabel: 'tabsMark');
  final GlobalKey<TripBandState> _band = GlobalKey();

  // 첫 진입
  final PlayOnce _playOnce = PlayOnce();
  bool _visible = false;
  bool _sawCovered = false;
  bool _underDone = false;
  bool _checked = false;
  bool _play = false;
  int _gen = 0;
  TripTabId? _firstTab;
  Duration _playDelay = Duration.zero;
  AnimationController? _chrome;
  late final AnimationController _tabFade;
  VoidCallback? _heldListener;

  // 스켈레톤(200ms 규칙)
  Timer? _skelTimer;
  bool _skel = false;

  // 쿼리(?focus=unvoted · ?invite=1)는 한 번만
  bool _focusConsumed = false;
  bool _inviteConsumed = false;

  int get _id => widget.tripId;

  /// 첫 진입 연출 대상: 상세 캐시가 없을 때(웹 useScreen keys) 또는 사용자가 방금 한 일의 결과(티켓에서 엶 · 완료에서 옴)
  late final bool _enter;

  TripTabId _initialTab() {
    final f = widget.focus;
    if (f != null) {
      if (f != TodoId.unvoted) _focus = (target: f, seq: 1);
      return f == TodoId.unvoted ? TripTabId.places : TripTabId.check;
    }
    return widget.tab ?? TripTabId.parse(ref.read(prefsProvider).tripTab(_id)) ?? TripTabId.places;
  }

  PillAction _actionFor(TripTabId tab) => tab == TripTabId.check
      ? PillAction(semanticsLabel: '준비물 추가', onTap: (_) => _addItem.value++)
      : PillAction(semanticsLabel: '장소 담기', onTap: (_) => showPickSaves(context, _id));

  @override
  void initState() {
    super.initState();
    // 컨트롤러는 여기서 만든다(dispose에서 처음 만들어지면 오류 — F-b 교훈)
    // 들어올 때 한 번 정한다(데이터가 온 뒤에 읽으면 캐시가 생겨 늘 false가 됨)
    _enter = (widget.open?.fromTicket ?? false) || ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(_id)) == null;
    _bar = AnimationController(vsync: this, duration: Dur.fast);
    _tabFade = AnimationController(vsync: this, duration: Dur.fast, value: 1);
    ref.read(prefsProvider).setTripTab(_id, _tab.name);
    if (widget.invite) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _inviteConsumed) return;
        _inviteConsumed = true;
        unawaited(showMembersSheet(context, _id));
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = CoveredScope.isCovered(context);
    if (covered) _sawCovered = true;
    if (!_checked) {
      _checked = true;
      // 완료(/done) 밑에서 만들어졌으면 덮임이 풀린 뒤에 시작(보이지 않는 곳에서 연출을 소모하지 않음)
      final stack = RouteWatch.root.stack;
      _underDone = stack.isNotEmpty && stack.last.settings.name == '/done';
      if (!_underDone && !covered) {
        _visible = true;
      } else if (!_underDone) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeVisible());
      }
      return;
    }
    if (!covered && (_sawCovered || !_underDone)) _maybeVisible();
  }

  void _maybeVisible() {
    if (!mounted || _visible || CoveredScope.isCovered(context)) return;
    if (TicketAnchors.held.value.contains(_id)) {
      if (_heldListener != null) return;
      void l() {
        if (TicketAnchors.held.value.contains(_id)) return;
        TicketAnchors.held.removeListener(l);
        _heldListener = null;
        _becomeVisible();
      }

      _heldListener = l;
      TicketAnchors.held.addListener(l);
      return;
    }
    _becomeVisible();
  }

  void _becomeVisible() {
    if (!mounted || _visible) return;
    setState(() => _visible = true);
  }

  /// 연출을 틀지 정한다(내용이 처음 준비된 순간, 보일 때 한 번)
  void _decidePlay(bool ready) {
    if (!_visible || _playOnce.decided || !ready) return;
    _play = _playOnce.decide(context, enter: _enter || _underDone, ready: true);
    _firstTab = _tab;
    if (!_play) return;
    _gen++;
    final fromTicket = widget.open?.fromTicket ?? false;
    _playDelay = fromTicket && !_underDone ? kHeroFadeIn : Duration.zero;
    final total = _playDelay + _kChromeAt + Dur.fast;
    final start = (_playDelay + _kChromeAt).inMicroseconds / total.inMicroseconds;
    _chrome = AnimationController(vsync: this, duration: total)..forward();
    _chromeFade = CurvedAnimation(parent: _chrome!, curve: Interval(start, 1, curve: Ease.out));
  }

  Animation<double>? _chromeFade;

  @override
  void dispose() {
    final l = _heldListener;
    if (l != null) TicketAnchors.held.removeListener(l);
    _skelTimer?.cancel();
    _addItem.dispose();
    _action.dispose();
    _offset.dispose();
    _bandVisible.dispose();
    _bar.dispose();
    _chrome?.dispose();
    _tabFade.dispose();
    super.dispose();
  }

  // ---------- 스크롤 ----------

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final s = n.metrics.pixels;
    _offset.value = s;
    final solid = s >= kTripSolidAt - 0.5;
    final title = s >= kTripTitleAt;
    if (solid != _solid || title != _titleShown) {
      if (solid != _solid) solid ? _bar.forward() : _bar.reverse();
      setState(() {
        _solid = solid;
        _titleShown = title;
      });
    }
    // 띠가 위 바 뒤로 완전히 숨으면 루프를 멈춘다
    final top = MediaQuery.paddingOf(context).top;
    final hidden = tripBandHeight(context) - math.max(0, s) / 2 <= top + T.topBar + OfflineBand.inset(context);
    _bandVisible.value = !hidden;
    return false;
  }

  /// 탭 줄이 바 아랫변에 붙는 스크롤 값
  double? _tabsStickOffset() {
    final box = _tabsMark.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    final sliver = box.parent;
    if (sliver is! RenderSliver) return null;
    return sliver.constraints.precedingScrollExtent + box.size.height;
  }

  ScrollPosition? get _position {
    final pc = PrimaryScrollController.maybeOf(context);
    if (pc == null || !pc.hasClients) return null;
    return pc.positions.length == 1 ? pc.position : null;
  }

  // ---------- 탭·할 일 ----------

  void _switch(TripTabId t) {
    if (t == _tab) return;
    final pos = _position;
    final stick = _tabsStickOffset();
    if (pos != null && stick != null && pos.pixels > stick) pos.jumpTo(stick);
    setState(() {
      _tab = t;
      _visited.add(t);
    });
    if (reduceMotion(context)) {
      _tabFade.value = 1;
    } else {
      _tabFade.forward(from: 0);
    }
    _action.value = _actionFor(t);
    ref.read(prefsProvider).setTripTab(_id, t.name);
  }

  void _onTodo(TodoId id, Rect chip) {
    if (id == TodoId.unvoted) {
      unawaited(openVoteViewer(context, _id, sourceRect: chip == Rect.zero ? null : chip));
      return;
    }
    _switch(TripTabId.check);
    setState(() => _focus = (target: id, seq: (_focus?.seq ?? 0) + 1));
  }

  Future<void> _refresh() async {
    final cache = ref.read(cacheProvider);
    try {
      await ref.read(tripProvider(_id).notifier).refresh();
      if (cache.peek<Plan>(ResKey.plan(_id)) != null) unawaited(cache.invalidate(ResKey.plan(_id)));
      _band.currentState?.startRound();
    } on ApiError catch (e) {
      reportActionError(e);
    }
  }

  void _consumeFocus(TripDetail d) {
    if (_focusConsumed || widget.focus != TodoId.unvoted) return;
    _focusConsumed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(openVoteViewer(context, _id));
    });
  }

  // ---------- 스켈레톤 ----------

  void _armSkeleton(bool loading) {
    if (!loading) {
      _skelTimer?.cancel();
      _skelTimer = null;
      return;
    }
    if (_skel || _skelTimer != null) return;
    _skelTimer = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      _playOnce.markSkeleton();
      setState(() => _skel = true);
    });
  }

  // ---------- 그리기 ----------

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final res = ref.watch(tripProvider(_id));
    final detail = res.data;
    final seed = widget.open?.seed;
    final me = ref.watch(sessionProvider).user;
    final trip = detail?.trip ?? seed;
    final notFound = _id <= 0 || (detail == null && isApiError(res.error, ApiCode.notFound));
    final failed = !notFound && detail == null && res.failed;

    _armSkeleton(trip == null && !notFound && !failed);
    _decidePlay(trip != null);
    if (detail != null) _consumeFocus(detail);

    final Widget body;
    if (notFound || failed) {
      body = _statusBody(context, notFound, res.error);
    } else {
      body = _scrollBody(context, detail: detail, trip: trip, me: me);
    }
    return PollScope(
      resKey: detail != null ? ResKey.trip(_id) : null,
      every: PollEvery.trip,
      child: ChromeScope(
        action: _action,
        child: Scaffold(
          primary: true,
          resizeToAvoidBottomInset: false,
          backgroundColor: c.bg,
          body: Stack(
            children: [
              if (!notFound && !failed) _bandLayer(context, trip),
              body,
              _topBar(context, trip, solidAlways: notFound || failed),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bandLayer(BuildContext context, Trip? trip) {
    final c = TripinColors.of(context);
    final h = tripBandHeight(context);
    final Widget band;
    if (trip == null) {
      band = _skel ? SkeletonScope(child: ColoredBox(color: c.surface)) : const SizedBox.shrink();
    } else {
      band = KeyedSubtree(
        key: ValueKey('band-$_gen'),
        child: TripBand(key: _band, city: trip.city, play: _play, delay: _playDelay, visible: _bandVisible),
      );
    }
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: h,
      child: ValueListenableBuilder<double>(
        valueListenable: _offset,
        builder: (context, s, child) => Transform.translate(offset: Offset(0, -math.max(0, s) / 2), child: child),
        child: RepaintBoundary(child: band),
      ),
    );
  }

  Widget _topBar(BuildContext context, Trip? trip, {required bool solidAlways}) {
    final top = MediaQuery.paddingOf(context).top;
    final solid = solidAlways || _solid;
    // 그림 위(투명 바)에서는 raised 원 36으로 대비, 불투명 바에서는 바탕 없는 44
    final tone = solid ? TIconTone.plain : TIconTone.raised;
    final size = solid ? 44.0 : 36.0;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _bar,
            builder: (context, _) => TopBar(
              leading: TopLeading.none,
              title: trip?.title,
              showTitle: solidAlways || _titleShown,
              backgroundOpacity: solidAlways ? 1 : _bar.value,
              actions: [
                TIconButton(
                  TI.more,
                  label: '여행 메뉴',
                  tone: tone,
                  size: size,
                  iconSize: 22,
                  onPressed: () => showTripMenu(context, _id),
                ),
              ],
            ),
          ),
          Positioned(
            left: 6,
            top: top + (T.topBar - T.tap) / 2,
            child: TIconButton(TI.back, label: '뒤로', tone: tone, size: size, iconSize: 22, onPressed: () => Navigator.maybePop(context)),
          ),
        ],
      ),
    );
  }

  Widget _statusBody(BuildContext context, bool notFound, ApiError? error) {
    final top = TopBar.heightOf(context) + OfflineBand.inset(context);
    return Positioned.fill(
      top: top,
      bottom: T.contentBottom(context) - T.s4,
      child: notFound
          ? const StatusPreset(StatusKind.tripNotFound, mode: StatusMode.section)
          : ErrorView(error ?? const ApiError(0, ApiCode.server, kServerText), retry: () => ref.read(tripProvider(_id).notifier).refresh(), mode: StatusMode.section),
    );
  }

  Widget _scrollBody(BuildContext context, {required TripDetail? detail, required Trip? trip, required User? me}) {
    final c = TripinColors.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final inset = OfflineBand.inset(context);
    final viewTop = top + T.topBar + inset;
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = math.max(T.contentBottom(context), kb + T.s4);
    final ready = detail != null && me != null;
    final fromTicket = widget.open?.fromTicket ?? false;
    final chrome = _chromeFade;

    Widget fade(Widget w) => chrome == null ? w : FadeTransition(opacity: chrome, child: w);

    final slivers = <Widget>[
      const SliverToBoxAdapter(child: SizedBox(height: kTripSolidAt)),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: trip == null
              ? (_skel ? const SkeletonScope(child: SkTicket(TicketVariant.header)) : const SizedBox(height: T.ticketHeader))
              : KeyedSubtree(
                  key: ValueKey('ticket-$_gen'),
                  child: TripHeaderTicket(
                    trip: trip,
                    members: detail?.members.map((m) => m.nickname).toList(),
                    onMembers: () => showMembersSheet(context, _id),
                    hero: fromTicket,
                    playTicket: _play && !fromTicket && !_underDone,
                    playCrew: _play,
                    crewDelay: _playDelay + _kCrewAt,
                    today: tripToday(),
                  ),
                ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: T.s3)),
      SliverToBoxAdapter(
        child: ready
            ? fade(TodoRow(detail: detail, me: me, onPress: _onTodo))
            : SizedBox(height: kTodoRowHeight, child: _skel ? const _TodoSkeleton() : null),
      ),
      SliverToBoxAdapter(child: SizedBox(key: _tabsMark, height: T.s3)),
      SliverPersistentHeader(
        pinned: true,
        delegate: TripTabsHeader(
          bg: c.bg,
          child: ready || trip != null
              ? fade(TripTabsBar(detail: detail, tab: _tab, onChanged: _switch))
              : (_skel ? const SkeletonScope(child: Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: SkBox(h: kTripTabsHeight))) : const SizedBox.shrink()),
        ),
      ),
      if (ready) ..._tabSlivers(detail, me, viewTop) else if (_skel) SliverToBoxAdapter(child: _TabSkeleton(tab: _tab)),
      // 끝 여백: 알약 자리(또는 키보드 + 16) 이상, 그리고 탭 본문이 짧아도 탭 줄이 바 아랫변까지 올라갈 수 있게
      // (탭을 바꿔도 스크롤이 줄어 머리가 튀어 내려오지 않음 — 높이 출렁임 금지)
      SliverLayoutBuilder(
        builder: (context, sc) {
          final stick = _tabsStickOffset();
          var tail = bottom;
          if (stick != null) {
            final need = stick + sc.viewportMainAxisExtent - sc.precedingScrollExtent;
            if (need > tail) tail = need;
          }
          return SliverToBoxAdapter(child: SizedBox(height: tail));
        },
      ),
    ];

    return Positioned(
      top: viewTop,
      left: 0,
      right: 0,
      bottom: 0,
      child: ClipRect(
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: PinRefresh(
            enabled: detail != null,
            onRefresh: _refresh,
            child: CustomScrollView(
              primary: true,
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              slivers: slivers,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _tabSlivers(TripDetail detail, User me, double stickyTop) {
    final out = <Widget>[];
    for (final t in TripTabId.values) {
      if (!_visited.contains(t)) continue;
      final active = t == _tab;
      final ctx = TripTabCtx(
        tripId: _id,
        me: me,
        active: active,
        firstPlay: _play && _firstTab == t,
        focus: t == TripTabId.check ? _focus : null,
        initialDay: widget.day,
        openPickSaves: ({Rect? from}) => showPickSaves(context, _id, from: from),
        openTripInfo: () => showTripInfo(context, _id),
        switchTab: _switch,
        addItemRequests: _addItem,
        stickyTop: stickyTop,
      );
      final Widget tab = switch (t) {
        TripTabId.places => PlacesTab(key: const ValueKey('tab-places'), ctx: ctx),
        TripTabId.plan => PlanTab(key: const ValueKey('tab-plan'), ctx: ctx),
        TripTabId.check => CheckTab(key: const ValueKey('tab-check'), ctx: ctx),
      };
      // 한 번 연 탭은 숨긴 채 남겨 둔다(상태·지도 유지 — 웹과 같음). 보이는 탭만 틱이 돈다.
      out.add(
        SliverOffstage(
          key: ValueKey('off-${t.name}'),
          offstage: !active,
          sliver: TickerMode(
            enabled: active,
            child: active ? SliverFadeTransition(opacity: _tabFade, sliver: tab) : tab,
          ),
        ),
      );
    }
    return out;
  }
}

/// 할 일 줄 자리(칩 둘)
class _TodoSkeleton extends StatelessWidget {
  const _TodoSkeleton();

  @override
  Widget build(BuildContext context) => const SkeletonScope(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: T.gutter, vertical: 4),
          child: Row(children: [SkBox(w: 120, h: 36, r: 18), SizedBox(width: T.s2), SkBox(w: 104, h: 36, r: 18)]),
        ),
      );
}

/// 탭별 본문 자리 — 탭 주인(W4)의 스켈레톤을 그대로 쓴다(탭의 실제 배치와 같은 칸, I 통합에서 겹친 두 벌을 하나로)
class _TabSkeleton extends StatelessWidget {
  const _TabSkeleton({required this.tab});
  final TripTabId tab;

  @override
  Widget build(BuildContext context) => switch (tab) {
        TripTabId.places => const PlacesTabSkeleton(),
        TripTabId.plan => const PlanSkeleton(),
        TripTabId.check => const CheckSkeleton(),
      };
}
