// D1~D4 완료 — `/done` 화면(DoneScreen) + showDone. 몸통(SM13 안무·SM14 티켓 비행·버튼)은 W1이 채운다(§7 D).
// 서명은 바꾸지 않는다. showDone(이음새)은 F가 정한 동작 그대로 쓴다:
// - 같은 동기 호출 안에서 router.go(base) → router.push('/done', extra: state)(그 사이 await 없음, §5.2) — 흐름 페이지는 완료 밑에서 빠진다.
// - /done이 첫 프레임을 그린 뒤 셸 위에 남은 이름 없는 루트 라우트(F1 PillGrowRoute·P5 등 시트)를 모두 뺀다(§5.2 안전망).
//   그래서 F1(W3)은 스스로 removeRoute하지 않는다.
// - 완료의 바탕은 첫 프레임부터 불투명 종이색(아래 결과 화면은 CoveredScope로 그리기만 꺼짐 — SM14가 그 자리를 잼).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/route_watch.dart';
import '../../app/router.dart' show AppNav;
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/kinetic_title.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/skeleton.dart';
import '../../util/format.dart' show igName, clipName, JosaPair;
import '../entry/timeline.dart';
import '../trip/trip_sheets.dart' show showMembersSheet;
import '../trip/trip_viewer.dart' show openVoteViewer;
import 'done_scene.dart';

/// 완료 종류(웹 DoneState)
sealed class DoneState {
  const DoneState();

  /// D1 만들기: ticketRect = F1 SM13이 끝난 티켓 자리(전역, 390×844에서 y 220 부근)
  const factory DoneState.created({required int tripId, required Trip trip, String? addedName, bool? addFailed, required Rect ticketRect}) =
      DoneCreated;

  /// D2 참여
  const factory DoneState.joined({required int tripId, required Trip trip, required List<Member> members}) = DoneJoined;

  /// D3 옮기기
  const factory DoneState.linked({String? username, required int moved, required List<int> saveIds}) = DoneLinked;

  /// D4 연결
  const factory DoneState.connected({String? username}) = DoneConnected;
}

class DoneCreated extends DoneState {
  const DoneCreated({required this.tripId, required this.trip, this.addedName, this.addFailed, required this.ticketRect});
  final int tripId;
  final Trip trip;
  final String? addedName;
  final bool? addFailed;
  final Rect ticketRect;
}

class DoneJoined extends DoneState {
  const DoneJoined({required this.tripId, required this.trip, required this.members});
  final int tripId;
  final Trip trip;
  final List<Member> members;
}

class DoneLinked extends DoneState {
  const DoneLinked({this.username, required this.moved, required this.saveIds});
  final String? username;
  final int moved;
  final List<int> saveIds;
}

class DoneConnected extends DoneState {
  const DoneConnected({this.username});
  final String? username;
}

/// 완료 제목(웹 screens/done.tsx doneTitle)
String doneTitle(DoneState s) => switch (s) {
  DoneCreated() => '여행을 만들었어요',
  DoneJoined() => '여행에 참여했어요',
  DoneLinked(:final username) ||
  DoneConnected(:final username) => username != null && username.isNotEmpty ? '${igName(username)} 계정을 연결했어요' : '인스타 계정을 연결했어요',
};

/// 흐름이 끝나면 부른다: go(base) → push('/done', extra: state)를 같은 동기 호출 안에서.
/// 완료를 걷으면(pop) 결과 화면(base)이 그 자리에 있다.
Future<void> showDone(BuildContext context, DoneState state, {required String base}) {
  final router = GoRouter.of(context);
  final root = RouteWatch.root;
  // 셸 위의 이름 없는 루트 라우트(F1·시트) — 완료 첫 프레임 뒤에 뺀다
  final strays = [
    for (final r in root.stack)
      if (r.settings is! Page) r,
  ];
  router.go(base);
  final f = router.push<void>('/done', extra: state);
  if (strays.isNotEmpty) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final nav = root.navigator;
        if (nav == null) return;
        RouteWatch.keepFlights(); // 완료 안무(SM13)를 끊지 않게
        for (final r in strays.reversed) {
          if (r.isActive) nav.removeRoute(r);
        }
      });
    });
  }
  return f;
}

class DoneScreen extends ConsumerStatefulWidget {
  const DoneScreen({super.key, required this.state});
  final DoneState state;

  @override
  ConsumerState<DoneScreen> createState() => _DoneScreenState();
}

/// 보조 문구(웹 doneSub). joined의 unvoted: 받는 동안 -1(스켈레톤 자리), 받지 못하면 null(n 없는 문구).
String? doneSub(DoneState s, {int? unvoted = 0}) => switch (s) {
  DoneCreated(:final addedName, :final addFailed) =>
    addFailed == true
        ? '여행은 만들었어요. 장소는 여행에서 다시 담아 주세요.'
        : (addedName != null && addedName.trim().isNotEmpty)
        ? () {
            final n = clipName(addedName, 20, JosaPair.eulReul);
            return '${n.name}${n.particle} 담아 뒀어요. 친구를 초대해 같이 골라요.';
          }()
        : '친구를 초대해 장소에 투표하고 동선을 함께 짜요.',
  DoneJoined() =>
    unvoted == -1
        ? null
        : unvoted == null
        ? '여행에서 같이 투표하고 준비물을 챙겨요'
        : unvoted > 0
        ? '아직 투표 안 한 곳이 $unvoted곳 있어요'
        : '장소가 담기면 같이 투표해요',
  DoneLinked(:final moved) => moved > 0 ? '릴스 $moved개를 내 장소로 옮겼어요' : '이제 릴스를 DM으로 보내면 바로 저장돼요',
  DoneConnected() => '이제 릴스를 DM으로 보내면 바로 저장돼요',
};

/// 완료 버튼(웹 doneActions)
enum DoneAction { toTrip, invite, vote, places }

String doneActionLabel(DoneAction a) => switch (a) {
  DoneAction.toTrip => '여행 보러 가기',
  DoneAction.invite => '친구 초대하기',
  DoneAction.vote => '투표하러 가기',
  DoneAction.places => '내 장소 보기',
};

({DoneAction primary, DoneAction? secondary}) doneActions(DoneState s, {int? unvoted = 0}) => switch (s) {
  DoneCreated() => (primary: DoneAction.toTrip, secondary: DoneAction.invite),
  DoneJoined() => (primary: (unvoted ?? 0) > 0 ? DoneAction.vote : DoneAction.toTrip, secondary: null),
  _ => (primary: DoneAction.places, secondary: null),
};

/// SM14 박자(ms): 비행 450 · 나머지 페이드 150 · /done pop 200
abstract final class Sm14 {
  static const fly = Duration(milliseconds: 450), fadeRest = Duration(milliseconds: 150), pop = Duration(milliseconds: 200);
}

class _DoneScreenState extends ConsumerState<DoneScreen> with TickerProviderStateMixin {
  final _ticketKey = GlobalKey();
  bool _play = false;
  bool _init = false;
  bool _leaving = false;
  bool _flying = false;
  Timer? _haptic;
  Rect? _handoff;

  /// 완료의 나머지(장면·글자·버튼·도장) 페이드(SM14)
  late final AnimationController _rest = timelineController(this, Sm14.fadeRest, value: 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    // 사용자가 한 일의 결과 — 처음 그릴 때 한 번(움직임 줄이기면 끝 모습)
    _play = !reduceMotion(context);
    if (widget.state is DoneConnected) {
      _handoff = DoneHandoff.stampRect;
    }
    // 움직임 줄이기: 도장은 끝 모습이지만 햅틱(결과 신호)은 그대로 — 첫 프레임 뒤 한 쌍
    final s = widget.state;
    final stamps = s is DoneJoined || s is DoneLinked || (s is DoneConnected && _handoff == null);
    if (!_play && stamps) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onStamp();
      });
    }
  }

  @override
  void dispose() {
    _haptic?.cancel();
    _rest.dispose();
    super.dispose();
  }

  int? _unvoted(WidgetRef ref) {
    final s = widget.state;
    if (s is! DoneJoined) return 0;
    final r = ref.watch(tripProvider(s.tripId));
    final d = r.data;
    if (d != null) return d.places.where((p) => p.myVote == null).length;
    if (r.error != null) return null;
    return -1;
  }

  void _close() {
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  Future<void> _press(DoneAction a) async {
    if (_leaving) return;
    final s = widget.state;
    switch (a) {
      case DoneAction.places:
        _leaving = true;
        _close();
      case DoneAction.invite:
        _leaving = true;
        final nav = Navigator.of(context);
        final tripId = (s as DoneCreated).tripId;
        _close();
        final ctx = nav.overlay?.context;
        if (ctx != null && ctx.mounted) unawaited(showMembersSheet(ctx, tripId));
      case DoneAction.vote:
        _leaving = true;
        final tripId = (s as DoneJoined).tripId;
        _close();
        await WidgetsBinding.instance.endOfFrame;
        final ctx = AppNav.branchKeys[1].currentState?.overlay?.context;
        if (ctx != null && ctx.mounted) unawaited(openVoteViewer(ctx, tripId));
      case DoneAction.toTrip:
        await _toTrip();
    }
  }

  /// SM14: 완료 티켓이 여행 상세 머리 티켓 자리로 날아가 놓인다(못 재면 완료만 페이드)
  Future<void> _toTrip() async {
    final s = widget.state;
    final tripId = switch (s) {
      DoneCreated(:final tripId) => tripId,
      DoneJoined(:final tripId) => tripId,
      _ => null,
    };
    if (tripId == null) return;
    _leaving = true;
    final from = _rectOf(_ticketKey);
    final reduce = reduceMotion(context);
    final to = (from == null || reduce) ? null : await TicketAnchors.rectOf(tripId);
    if (!mounted) return;
    if (from == null || to == null) {
      _close();
      return;
    }
    TicketAnchors.hold(tripId);
    // 비행 티켓이 이어받으므로 완료의 티켓은 그 자리에서 바로 숨김(두 장이 겹쳐 보이지 않게)
    setState(() => _flying = true);
    final band = s is DoneJoined ? 96.0 : 64.0;
    final ticket = DoneTicket(state: s, play: false);
    final header = _headerTicket(s);
    unawaited(_rest.forward());
    final flight = flyDoneTicket(
      context,
      ticket: ticket,
      header: header,
      from: from,
      to: to,
      band: band,
      onDone: () => TicketAnchors.release(tripId),
    );
    await Future<void>.delayed(Sm14.pop);
    if (!mounted) {
      TicketAnchors.release(tripId);
      return;
    }
    RouteWatch.keepFlights();
    _close();
    await flight;
  }

  Widget _headerTicket(DoneState s) {
    final trip = switch (s) {
      DoneCreated(:final trip) => trip,
      DoneJoined(:final trip) => trip,
      _ => null,
    };
    if (trip == null) return const SizedBox.shrink();
    final header = BoardingTicket(
      variant: TicketVariant.header,
      city: trip.city,
      title: trip.title,
      startDate: trip.startDate,
      endDate: trip.endDate,
    );
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: header);
  }

  Rect? _rectOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _onStamp() {
    _haptic?.cancel();
    _haptic = stampHaptics();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final s = widget.state;
    final unvoted = _unvoted(ref);
    final sub = doneSub(s, unvoted: unvoted);
    final acts = doneActions(s, unvoted: unvoted);
    final title = Semantics(
      header: true,
      child: KineticTitle(
        doneTitle(s),
        style: t.title1.copyWith(color: c.text1),
        play: _play,
        delay: DoneBeat.title,
        textAlign: TextAlign.center,
      ),
    );
    final subLine = ConstrainedBox(
      constraints: BoxConstraints(minHeight: (t.body2.fontSize ?? 15) * (t.body2.height ?? 1.4) * MediaQuery.textScalerOf(context).scale(1)),
      child: sub == null
          ? const Center(child: FractionallySizedBox(widthFactor: 0.72, child: SkLineBox()))
          : RiseIn(
              play: _play,
              delay: DoneBeat.sub,
              child: Text(
                TripinText.keepAll(sub),
                style: t.body2.copyWith(color: c.text2),
                textAlign: TextAlign.center,
              ),
            ),
    );
    final cta = CtaBar(
      topLine: false,
      children: [
        ctaRow(
          primary: TButton(doneActionLabel(acts.primary), full: true, onPressed: () => _press(acts.primary)),
          secondary: acts.secondary == null
              ? null
              : TButton(doneActionLabel(acts.secondary!), tone: TButtonTone.secondary, onPressed: () => _press(acts.secondary!)),
        ),
      ],
    );
    final hero = _hero(s);
    final created = s is DoneCreated && s.ticketRect.width > 0 ? s : null;
    Widget body;
    if (created != null) {
      // 만들기: 티켓을 F1이 끝난 자리(ticketRect)에 먼저 놓고 글자는 그 아래 24부터(넘기는 순간 티켓이 튀지 않게)
      // 가로 자리와 위 끝은 ticketRect 그대로, 높이는 티켓이 정함(기본 222 — 글자가 커지면 아래로만 늘어남)
      final r = created.ticketRect;
      final w = MediaQuery.sizeOf(context).width;
      body = Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: r.top,
            bottom: 0,
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: T.s6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.only(left: r.left, right: math.max(0, w - r.right)),
                    child: hero,
                  ),
                  const SizedBox(height: T.s6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    child: _FadeRest(
                      rest: _rest,
                      child: Column(
                        children: [
                          title,
                          const SizedBox(height: T.s2),
                          subLine,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      body = LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(T.gutter, MediaQuery.paddingOf(context).top + T.s6, T.gutter, T.s6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    hero,
                    const SizedBox(height: T.s6),
                    _FadeRest(
                      rest: _rest,
                      child: Column(
                        children: [
                          title,
                          const SizedBox(height: T.s2),
                          subLine,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    // 바탕은 첫 프레임부터 불투명 종이색(DonePage는 opaque: false). 아래로 끌기 = 완료만 걷기.
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: c.bg,
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 700) _close();
          },
          child: Column(
            children: [
              Expanded(child: body),
              _FadeRest(rest: _rest, child: cta),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(DoneState s) {
    switch (s) {
      case DoneCreated():
        // F1이 이어 준 같은 티켓(도장 이미 찍힘) — 도장 직후라 터짐만 곧바로
        return DoneBurst(
          play: _play,
          delay: Duration.zero,
          child: Visibility.maintain(
            visible: !_flying,
            child: KeyedSubtree(
              key: _ticketKey,
              child: DoneTicket(state: s, play: false),
            ),
          ),
        );
      case DoneJoined():
        return DoneBurst(
          play: _play,
          child: Visibility.maintain(
            visible: !_flying,
            child: KeyedSubtree(
              key: _ticketKey,
              child: DoneTicket(state: s, play: _play, onStamp: _play ? _onStamp : null),
            ),
          ),
        );
      case DoneLinked(:final saveIds):
        final ids = saveIds.take(3).toList();
        final saves = ref.watch(savesProvider).data;
        final picked = saves == null ? null : [for (final id in ids) ...saves.where((x) => x.id == id).take(1)];
        return _FadeRest(
          rest: _rest,
          child: DoneBurst(
            play: _play,
            child: DonePrint(
              play: _play,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DoneStamp(play: _play, seed: 7),
                  if (ids.isNotEmpty) ...[const SizedBox(height: T.s4), MovedDeck(saves: picked, count: ids.length, play: _play)],
                ],
              ),
            ),
          ),
        );
      case DoneConnected(:final username):
        final handoff = _handoff;
        return _FadeRest(
          rest: _rest,
          child: DoneBurst(
            play: _play,
            delay: handoff != null ? Duration.zero : DoneBeat.burst,
            child: DonePrint(
              play: _play && handoff == null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DoneStamp(play: _play, handoff: handoff, seed: 3),
                  const SizedBox(height: T.s4),
                  DoneProfile(username: username),
                ],
              ),
            ),
          ),
        );
    }
  }
}

/// 스켈레톤 한 줄(body2 높이)
class SkLineBox extends StatelessWidget {
  const SkLineBox({super.key});

  @override
  Widget build(BuildContext context) => SkeletonScope(child: SkLine(TripinText.of(context).body2));
}

/// SM14에서 완료의 나머지를 150ms에 걷는다
class _FadeRest extends StatelessWidget {
  const _FadeRest({required this.rest, required this.child});
  final Animation<double> rest;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: ReverseAnimation(rest), child: child);
}

/// CtaBar 한 줄: 보조(내용 폭, 주 행동과 같은 L 높이) + 주(남은 폭) — 웹 CtaBar 규칙.
/// 글자가 크면(배율 1.3 넘음) 한 줄에 들어가지 않으므로 주 → 보조 세로로(높이는 아래로만 늘어남).
Widget ctaRow({required Widget primary, Widget? secondary}) {
  if (secondary == null) return primary;
  return Builder(
    builder: (context) {
      if (MediaQuery.textScalerOf(context).scale(10) > 13) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            primary,
            const SizedBox(height: T.s2),
            secondary,
          ],
        );
      }
      return Row(
        children: [
          secondary,
          const SizedBox(width: T.s2),
          Expanded(child: primary),
        ],
      );
    },
  );
}

/// SM14 비행: 완료 티켓(preview·invite)이 머리 티켓(header 110) 사각으로. 몸통은 머리 사각으로 줄고, 띠는 위로 늘어나며 투명해짐.
/// 머리 모양(header)은 진행에 따라 겹쳐 나타남. FlightHost 위(누름 통과, 중단이면 사라짐 → onDone).
Future<void> flyDoneTicket(
  BuildContext context, {
  required Widget ticket,
  required Widget header,
  required Rect from,
  required Rect to,
  required double band,
  VoidCallback? onDone,
}) {
  final host = FlightHost.current;
  if (host == null || reduceMotion(context)) {
    onDone?.call();
    return Future.value();
  }
  final hostBox = host.context.findRenderObject();
  Rect local(Rect r) {
    if (hostBox is! RenderBox || !hostBox.attached) return r;
    final tl = hostBox.globalToLocal(r.topLeft);
    return tl & r.size;
  }

  final a = local(from), b = local(to);
  final bodyFrom = Rect.fromLTRB(a.left, a.top + band + 1, a.right, a.bottom);
  final soft = SpringCurve(Springs.soft);
  return host.launch(
    Flight(
      kind: 'ticket',
      duration: Sm14.fly,
      onDone: onDone,
      onJump: onDone,
      builder: (context, t) {
        final e = soft.transform(t).clamp(0.0, 1.2);
        final body = Rect.lerp(bodyFrom, b, e)!;
        final sy = body.height / bodyFrom.height;
        // 띠: 위로 늘어나며(1 → 1.6배) 투명해짐
        final bandH = (band + 1) * sy * (1 + 0.6 * e.clamp(0.0, 1.0));
        final whole = Rect.fromLTRB(body.left, body.top - bandH, body.right, body.bottom);
        final fade = (1 - e).clamp(0.0, 1.0);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: whole,
              child: Opacity(
                opacity: fade,
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox(width: a.width, height: a.height, child: ticket),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: body,
              child: Opacity(
                opacity: e.clamp(0.0, 1.0),
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox(width: b.width, height: b.height, child: header),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
