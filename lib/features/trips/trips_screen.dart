// T3 여행 목록(명세 §7 T3, 웹 screens/trips.tsx). 탭 루트(LargeTitleScaffold) — 머리 줄 오른쪽 내 아바타 36(→ 계정 시트),
// 큰 제목 '여행 {n}개' → (다가오는·지난 여행이 둘 다 있으면 섹션 이름) 보딩 티켓 list 222(옆 20, 사이 16)
// → 여행 2개 이하면 '다음 여행' 빈 티켓(TicketSlot 112, 아래 24) → '아직 여행에 안 담은 장소 {n}곳' + '모두 보기 ›' + 릴스 s 가로 줄(최대 10).
// - 티켓 누름(1.02배) → push('/trips/<id>', extra: TripOpen(fromTicket, seed)) — SM17 티켓 Hero, 다른 티켓은 아래로 24 밀리며 150ms 페이드.
// - 티켓 꾹: 누르기 시작할 때 상세(방장 여부)를 미리 받고 → medium → 티켓 미리보기 + R6 줄(PreviewMenu, SM4).
// - 슬롯·빈 상태 버튼 → F1(그 사각에서 자람). 알약 + 는 라우터가 등록한 '새 여행 만들기'(알약에서 자람).
// - 첫 진입(목록 캐시가 없을 때만, PlayOnce): 티켓이 아래 56에서 60ms 간격으로 올라옴(Springs.soft) + D-day 넘김. 폴링·돌아오기·탭 전환엔 없음.
// - 폴링 없음. 앱이 앞으로 올 때·탭에 들어올 때 뒤에서 한 번 받음. 당겨서 새로 고침 = trips + saves(SM8).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/hero_tags.dart';
import '../../copy/copy.dart' show kTripsLoadFailText;
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/scenes/empty_scene.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/graphics/ticket/ticket_slot.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/motion/play_once.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/large_title.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../auth/account_sheet.dart';
import '../place/place_sheets.dart';
import '../trip/trip_header.dart';
import '../trip/trip_sheets.dart';
import '../trip/trip_tab_ctx.dart';
import '../trip_new/open_new_trip.dart';
import '../viewer/open_viewer.dart';
import '../viewer/viewer_item.dart';
import 'trips_logic.dart';

/// 안 담은 장소 가로 줄 최대 카드 수
const int kUnassignedMax = 10;

class TripsScreen extends ConsumerStatefulWidget {
  const TripsScreen({super.key});

  @override
  ConsumerState<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends ConsumerState<TripsScreen> {
  final PlayOnce _play = PlayOnce();
  late final bool _enter;
  final GlobalKey _slotKey = GlobalKey(debugLabel: 'tripSlot');
  final GlobalKey _emptyKey = GlobalKey(debugLabel: 'tripEmptyNew');
  final ScrollController _rowCtl = ScrollController();
  AppLifecycleListener? _life;
  bool _active = true;
  int? _opening;
  Animation<double>? _secondary;

  Timer? _skelTimer;
  bool _skel = false;

  @override
  void initState() {
    super.initState();
    // 목록 캐시가 없을 때만 첫 진입 연출(웹 useScreen keys) — 들어올 때 한 번 정한다
    _enter = ref.read(cacheProvider).peek<List<Trip>>(ResKey.trips) == null;
    _life = AppLifecycleListener(onResume: _refreshQuiet);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 탭에 들어올 때 뒤에서 한 번(가지가 숨겨져 있으면 TickerMode가 꺼져 있음)
    final active = TickerMode.valuesOf(context).enabled;
    if (active && !_active) _refreshQuiet();
    _active = active;
    final sec = ModalRoute.of(context)?.secondaryAnimation;
    if (sec != _secondary) {
      _secondary?.removeStatusListener(_onSecondary);
      _secondary = sec;
      sec?.addStatusListener(_onSecondary);
    }
  }

  void _onSecondary(AnimationStatus s) {
    if (s == AnimationStatus.dismissed && _opening != null && mounted) setState(() => _opening = null);
  }

  @override
  void dispose() {
    _secondary?.removeStatusListener(_onSecondary);
    _life?.dispose();
    _skelTimer?.cancel();
    _rowCtl.dispose();
    super.dispose();
  }

  /// 뒤에서 한 번 받기(그리는 중에 캐시를 바꾸지 않게 다음 마이크로태스크로)
  void _refreshQuiet() {
    scheduleMicrotask(() {
      if (!mounted) return;
      final cache = ref.read(cacheProvider);
      unawaited(cache.load<List<Trip>>(ResKey.trips, force: true).then<void>((_) {}, onError: (Object _) {}));
    });
  }

  Future<void> _refresh() async {
    try {
      await Future.wait([
        ref.read(tripsProvider.notifier).refresh(),
        ref.read(savesProvider.notifier).refresh(),
      ]);
    } on ApiError catch (e) {
      reportActionError(e);
    }
  }

  void _armSkeleton(bool loading) {
    if (!loading) {
      _skelTimer?.cancel();
      _skelTimer = null;
      return;
    }
    if (_skel || _skelTimer != null) return;
    _skelTimer = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      _play.markSkeleton();
      setState(() => _skel = true);
    });
  }

  Rect? _rectOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _open(Trip t) {
    setState(() => _opening = t.id);
    unawaited(context.push<void>('/trips/${t.id}', extra: TripOpen(fromTicket: true, seed: t)));
  }

  void _newTrip(GlobalKey from) => openNewTrip(context, from: _rectOf(from));

  void _openSave(List<Save> list, int i) {
    final ids = [for (final s in list) s.id];
    final ctx = saveViewerContext(filter: 'unassigned', orderSaveIds: ids);
    unawaited(openViewer(context, ctx, initialIndex: i, onClosingTo: (saveId) => _keepCardVisible(ids.indexOf(saveId))));
  }

  /// SM1: 몰입 보기에서 지금 보는 릴스의 칸이 가로 줄 밖이면 미리 그 칸으로(닫힐 때 Hero가 제 칸을 찾게)
  void _keepCardVisible(int i) {
    if (i < 0 || i >= kUnassignedMax || !_rowCtl.hasClients) return;
    const step = 104.0 + 10;
    final p = _rowCtl.position;
    final left = i * step;
    final right = left + 104 + T.gutter * 2;
    if (left < p.pixels) {
      p.jumpTo(left.clamp(p.minScrollExtent, p.maxScrollExtent));
    } else if (right > p.pixels + p.viewportDimension) {
      p.jumpTo((right - p.viewportDimension).clamp(p.minScrollExtent, p.maxScrollExtent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(tripsProvider);
    final saves = ref.watch(savesProvider);
    final user = ref.watch(sessionProvider).user;
    final list = trips.data;
    final ready = list != null;
    _armSkeleton(!ready && !trips.failed);
    final play = _play.decide(context, enter: _enter, ready: ready);
    final today = tripToday();
    final sorted = ready ? sortTrips(list, today: today) : const <Trip>[];
    final n = sorted.length;
    final unassigned = unassignedOf(saves.data);

    final List<Widget> slivers;
    if (!ready) {
      slivers = [
        if (trips.failed)
          SliverToBoxAdapter(
            child: ErrorView(trips.error!, retry: () => ref.read(tripsProvider.notifier).refresh(), inlineTitle: kTripsLoadFailText, minHeight: 276),
          )
        else if (_skel)
          const SliverToBoxAdapter(
            child: SkeletonScope(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: T.gutter),
                child: Column(children: [SkTicket(TicketVariant.list), SizedBox(height: T.s4), SkTicket(TicketVariant.list)]),
              ),
            ),
          ),
      ];
    } else if (n == 0) {
      slivers = [
        SliverToBoxAdapter(child: _Empty(buttonKey: _emptyKey, play: play, onNew: () => _newTrip(_emptyKey))),
        if (unassigned.isNotEmpty) ..._unassignedSlivers(unassigned, play: play, order: 1),
      ];
    } else {
      final upcoming = sorted.where((t) => !isPastTrip(t, today: today)).toList();
      final past = sorted.where((t) => isPastTrip(t, today: today)).toList();
      final split = upcoming.isNotEmpty && past.isNotEmpty;
      final few = fewTrips(n);
      slivers = [
        if (split) ...[
          const SliverToBoxAdapter(child: SectionHeader('다가오는 여행')),
          _ticketList(upcoming, play: play, from: 0, slot: few),
          const SliverToBoxAdapter(child: SizedBox(height: T.s2)),
          const SliverToBoxAdapter(child: SectionHeader('지난 여행')),
          _ticketList(past, play: play, from: upcoming.length, slot: false),
        ] else
          _ticketList(sorted, play: play, from: 0, slot: few),
        if (few && unassigned.isNotEmpty) ..._unassignedSlivers(unassigned, play: play, order: n + 1),
      ];
    }

    return LargeTitleScaffold(
      title: Text(tripsTitle(ready ? n : null)),
      trailing: _MeButton(name: user?.nickname),
      onRefresh: _refresh,
      slivers: slivers,
    );
  }

  Widget _ticketList(List<Trip> trips, {required bool play, required int from, required bool slot}) {
    final count = trips.length + (slot ? 1 : 0);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      sliver: SliverList.builder(
        itemCount: count,
        itemBuilder: (context, i) {
          if (i == trips.length) {
            return Padding(
              padding: const EdgeInsets.only(bottom: T.s6),
              child: _Others(
                opening: _opening,
                child: _Rise(
                  play: play,
                  delay: Stagger.of(from + i) + Stagger.scene,
                  child: KeyedSubtree(
                    key: _slotKey,
                    child: TicketSlot(sub: '다음 여행은 어디로 갈까요?', onTap: () => _newTrip(_slotKey)),
                  ),
                ),
              ),
            );
          }
          final t = trips[i];
          return Padding(
            padding: EdgeInsets.only(bottom: i == count - 1 ? T.s6 : T.s4),
            child: _Others(
              opening: _opening == t.id ? null : _opening,
              child: TripTicketTile(
                key: ValueKey('trip-${t.id}'),
                trip: t,
                play: play,
                delay: Stagger.of(from + i),
                onOpen: () => _open(t),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _unassignedSlivers(List<Save> list, {required bool play, required int order}) {
    final shown = list.take(kUnassignedMax).toList();
    return [
      SliverToBoxAdapter(
        child: _Others(
          opening: _opening,
          child: _Rise(
            play: play,
            delay: Stagger.of(order) + Stagger.scene,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  '아직 여행에 안 담은 장소 ${list.length}곳',
                  trailing: _SeeAll(onTap: () => context.go('/places?filter=unassigned&view=list')),
                ),
                SizedBox(
                  height: T.reelS.height,
                  child: ListView.separated(
                    controller: _rowCtl,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final s = shown[i];
                      return ReelCard(
                        key: ValueKey('unassigned-${s.id}'),
                        save: s,
                        size: ReelSize.s,
                        heroTag: reelHeroTag(HeroScope.tripsUnassigned, s.id),
                        onTap: () => _openSave(list, i),
                        onLongPress: (rect) {
                          Haptics.medium();
                          final ctx = saveViewerContext(filter: 'unassigned', orderSaveIds: [for (final x in list) x.id]);
                          unawaited(showPlaceMenu(context, ctx, ViewerItem(save: s), previewFrom: rect));
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: T.s6)),
    ];
  }
}

/// 목록 티켓 한 장: 누름 1.02배 → 여행 상세 · 꾹 → 미리보기 + R6 줄. 누르기 시작할 때 상세를 미리 받는다.
class TripTicketTile extends StatelessWidget {
  const TripTicketTile({super.key, required this.trip, required this.onOpen, this.play = false, this.delay = Duration.zero, this.today});

  final Trip trip;
  final VoidCallback onOpen;
  final bool play;
  final Duration delay;
  final DateTime? today;

  /// 티켓은 그래픽 글자(도시 코드)를 품은 고정 높이 그림이라 글자 배율을 1.3에서 멈춘다(§8.9 — 이름은 접근 이름으로)
  Widget _ticket({required bool play}) => MediaQuery.withClampedTextScaling(maxScaleFactor: kTicketTextScaleMax, child: BoardingTicket(
        variant: TicketVariant.list,
        city: trip.city,
        title: trip.title,
        startDate: trip.startDate,
        endDate: trip.endDate,
        foot: tripFoot(trip),
        play: play,
        delay: delay,
        today: today ?? tripToday(),
      ));

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => prefetchTripMenu(context, trip.id),
      child: Pressable(
        scale: 1.02,
        semanticsLabel: ticketLabel(trip, today: today ?? tripToday()),
        onTap: onOpen,
        onLongPress: () {
          Haptics.medium();
          final box = context.findRenderObject() as RenderBox?;
          final rect = box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
          unawaited(showTripMenu(context, trip.id, previewFrom: rect));
        },
        child: ExcludeSemantics(
          child: TicketHero(
            tripId: trip.id,
            variant: TicketVariant.list,
            face: (_) => _ticket(play: false),
            child: _ticket(play: play),
          ),
        ),
      ),
    );
  }
}

/// SM17: 다른 티켓을 연 동안(아래 라우트 secondaryAnimation) 아래로 24 밀리며 150ms 페이드 아웃
class _Others extends StatelessWidget {
  const _Others({required this.opening, required this.child});

  /// 지금 열리는 다른 티켓 id(없으면 그대로)
  final int? opening;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sec = ModalRoute.of(context)?.secondaryAnimation;
    if (opening == null || sec == null || reduceMotion(context)) return child;
    final p = CurvedAnimation(parent: sec, curve: const Interval(0, 150 / 450, curve: Ease.out));
    return AnimatedBuilder(
      animation: p,
      builder: (context, ch) => Transform.translate(offset: Offset(0, 24 * p.value), child: ch),
      child: FadeTransition(opacity: ReverseAnimation(p), child: child),
    );
  }
}

/// 첫 진입: 아래 24에서 올라옴(Springs.enter) + 투명도 200ms
class _Rise extends StatefulWidget {
  const _Rise({required this.play, required this.delay, required this.child});
  final bool play;
  final Duration delay;
  final Widget child;

  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  static final _enter = SpringCurve(Springs.enter);
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || !widget.play || reduceMotion(context)) return;
    _c = AnimationController(vsync: this, duration: widget.delay + _enter.duration)..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    final total = c.duration!.inMicroseconds;
    final d = widget.delay.inMicroseconds / total;
    final fade = CurvedAnimation(parent: c, curve: Interval(d, (d + 200000 / total).clamp(0.0, 1.0)));
    return AnimatedBuilder(
      animation: c,
      builder: (context, child) {
        final now = c.value * total - widget.delay.inMicroseconds;
        final p = now <= 0 ? 0.0 : _enter.transform((now / _enter.duration.inMicroseconds).clamp(0.0, 1.0));
        return Transform.translate(offset: Offset(0, Move.rise * (1 - p)), child: child);
      },
      child: FadeTransition(opacity: fade, child: widget.child),
    );
  }
}

/// '모두 보기 ›'(글자 버튼 + chevron)
class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: onTap,
      semanticsLabel: '모두 보기',
      child: SizedBox(
        height: T.tap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('모두 보기', style: t.body2Strong.copyWith(color: c.text2)),
            TripinIcon(TI.chevronRight, size: 16, color: c.text2),
          ],
        ),
      ),
    );
  }
}

/// 머리 줄 오른쪽 내 아바타 36 → 계정 시트
class _MeButton extends StatelessWidget {
  const _MeButton({required this.name});
  final String? name;

  @override
  Widget build(BuildContext context) {
    final n = name;
    if (n == null) return const SizedBox(width: T.tap, height: T.tap);
    return Pressable(
      onTap: () => showAccountSheet(context),
      semanticsLabel: '내 계정',
      scale: 0.92,
      child: SizedBox(width: T.tap, height: T.tap, child: Center(child: Avatar(n, size: 36))),
    );
  }
}

/// 여행 0개: 장면(trips) + '첫 여행을 만들어 볼까요?' + 보조 + [새 여행 만들기](이 버튼 사각에서 F1이 자람)
class _Empty extends StatelessWidget {
  const _Empty({required this.buttonKey, required this.play, required this.onNew});
  final GlobalKey buttonKey;
  final bool play;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: T.s8, bottom: T.s8),
        child: StatusView(
          mode: StatusMode.section,
          scene: EmptySceneKind.trips,
          scenePlay: play,
          title: '첫 여행을 만들어 볼까요?',
          sub: '친구를 초대해 장소에 투표하고 동선을 함께 짜요.',
          extra: Padding(
            padding: const EdgeInsets.only(top: T.s2),
            child: KeyedSubtree(key: buttonKey, child: TButton('새 여행 만들기', onPressed: onNew)),
          ),
        ),
      );
}
