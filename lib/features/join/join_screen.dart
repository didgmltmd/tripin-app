// F2 초대장(명세 §7 F2 — 웹 screens/join.tsx 문구·규칙). FlowPage, 탭바 없음.
//  47  (×) TopBar(close, 바탕 투명) — 탭 위에 덮였으면 닫기, 처음 연 화면이면 /places(로그아웃이면 온보딩). 오프라인 띠는 이 줄 아래.
//  103 '{owner}님의 여행이에요' body2 600 text2(owner 없으면 생략 — 보낸 사람을 단정하지 않음)
//  139 초대 티켓 invite 274(띠 wide 96 도시 그림 루프 — 이 화면 루프 1, 첫 진입에 아바타 60ms 간격 톡)
//  437 '여행에 함께할까요?' title1 · 479 보조 body2 text2 · 바닥 CtaBar [참여하기]
// 데이터: getJoin(t)(직접, 읽기). 불러오는 중 = 같은 자리 SkTicket(invite) + 줄 2(200ms 뒤). 잘못된·지난 링크 = X inviteInvalid
// (로그인 여부로 버튼). 오프라인·서버 오류 = X offline·server + [다시 시도].
// [참여하기] → (로그아웃이면 requireLogin(join) → 다시 받아 멤버인지 확인) → SM15 그루터기 찢기(요청 동안 매달려 떪, 버튼 loading)
//   → joinTrip → 성공: 그루터기 떨어짐(heavy) + 내 아바타가 버튼 가운데에서 티켓 발 칸 끝으로 호 비행(450ms, FlightHost)
//   → showDone(joined, base: '/trips/<id>'). 실패: 그루터기 다시 붙음 + 토스트 + error.
// 이미 멤버: 제목 '이미 참여 중인 여행이에요' + 보조 + 그루터기에 '탑승' 도장(이미 찍힘) + [여행 보기](loading) → joinTrip → go('/trips/<id>').
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../copy/status_copy.dart';
import '../../data/api/api_error.dart';
import '../../data/api/endpoints.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/kinetic_title.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/top_bar.dart';
import '../../util/format.dart';
import '../auth/require_login.dart';
import '../done/done_route.dart';
import '../entry/timeline.dart';
import '../status/status_screen.dart';
import 'ticket_tear.dart';

const String kJoinTitle = '여행에 함께할까요?';
const String kJoinSub = '참여하면 장소에 투표하고 준비물을 나눠 챙길 수 있어요.';
const String kJoinedTitle = '이미 참여 중인 여행이에요';
const String kJoinedSub = '여행에서 이어서 투표하고 준비물을 챙길 수 있어요.';
const String kJoinAction = '참여하기';
const String kJoinedAction = '여행 보기';

/// 이미 멤버일 때 그루터기 도장 글자
const String kBoardedStamp = '탑승';

/// 닫기 줄(흐름 화면 공통): 탭 위에 덮였으면 pop, 처음 연 화면이면 /places(로그아웃이면 온보딩)
void closeFlow(BuildContext context, {required bool loggedIn}) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.pop();
    return;
  }
  GoRouter.of(context).go(loggedIn ? '/places' : '/onboarding');
}

class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, required this.token});

  /// 초대 토큰(`/join?t=`)
  final String token;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  JoinResponse? _data;
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  bool _skeleton = false;
  bool? _play;

  /// 날아든 내 아바타까지 들어간 발 이름(성공 연출 중)
  List<String>? _people;
  final _tear = GlobalKey<TearTicketState>();
  final _ticketKey = GlobalKey();
  final _buttonKey = GlobalKey();
  final _teethHaptics = HapticRun();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (widget.token.isEmpty) {
      setState(() {
        _data = const JoinInvalid();
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiProvider).getJoin(widget.token);
      if (!mounted) return;
      setState(() {
        _data = r;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted || isQuietError(e)) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  bool get _loggedIn => ref.read(sessionProvider).user != null;

  Future<void> _join() async {
    final info = _data;
    if (info is! JoinInfo || _busy) return;
    var cur = info;
    if (!_loggedIn) {
      final u = await requireLogin(context, LoginReason.join, from: _rectOf(_buttonKey)); // 시트가 [참여하기]에서 자람
      if (u == null || !mounted) return;
      try {
        final again = await ref.read(apiProvider).getJoin(widget.token);
        if (!mounted) return;
        if (again is JoinInfo) {
          cur = again;
          setState(() => _data = again);
        }
      } on ApiError {
        // 처음 받은 내용으로 이어 감
      }
    }
    if (!mounted) return;
    final actions = ref.read(actionsProvider);
    final router = GoRouter.of(context);
    if (cur.alreadyMember) {
      int? id;
      setState(() => _busy = true);
      final ok = await runAction(context, () async => id = await actions.joinTrip(widget.token), successHaptic: null);
      if (!mounted) return;
      setState(() => _busy = false);
      if (ok && id != null) router.go('/trips/$id');
      return;
    }
    // SM15: 그루터기가 저절로 찢어지기 시작하고, 요청 동안 마지막 이빨에 매달려 떪
    setState(() => _busy = true);
    final tear = _tear.currentState;
    unawaited(tear?.tear());
    int tripId;
    try {
      tripId = await actions.joinTrip(widget.token);
    } on ApiError catch (e) {
      if (!mounted) return;
      await tear?.reattach();
      if (!mounted) return;
      setState(() => _busy = false);
      reportActionError(e);
      return;
    }
    if (!mounted) return;
    // 그루터기가 떨어지는 순간 heavy(이빨이 다 떨어지고 한 박자 매달린 뒤)
    if (tear != null) {
      await tear.drop(onFall: Haptics.heavy);
    } else {
      Haptics.heavy();
    }
    if (!mounted) return;
    final me = ref.read(sessionProvider).user?.nickname;
    final names = me != null && !cur.members.contains(me) ? [...cur.members, me] : cur.members;
    if (me != null && names.length > cur.members.length) {
      await _flyAvatar(me, cur.members.length);
      if (!mounted) return;
      setState(() => _people = names);
    }
    final members = [for (var i = 0; i < names.length; i++) Member(id: -(i + 1), nickname: names[i], role: i == 0 ? 'owner' : 'member')];
    unawaited(
      showDone(
        context,
        DoneState.joined(tripId: tripId, trip: cur.trip, members: members),
        base: '/trips/$tripId',
      ),
    );
  }

  /// 내 아바타: [참여하기] 가운데 → 티켓 발 칸 끝(아바타 28이 20씩 겹친 다음 자리), 450ms 호
  Future<void> _flyAvatar(String name, int count) async {
    final host = FlightHost.current;
    final from = _rectOf(_buttonKey)?.center;
    final ticket = _rectOf(_ticketKey);
    if (host == null || from == null || ticket == null || reduceMotion(context)) return;
    final hostBox = host.context.findRenderObject();
    Offset local(Offset g) => hostBox is RenderBox && hostBox.attached ? hostBox.globalToLocal(g) : g;
    final a = local(from);
    final b = local(Offset(ticket.left + 20 + math.min(count, 4) * 20 + 14, ticket.bottom - 30));
    final lift = math.max(60.0, (a.dy - b.dy).abs() * 0.3);
    final ease = Ease.inOut;
    await host.launch(
      Flight(
        kind: 'avatar',
        duration: Dur.slow,
        builder: (context, t) {
          final e = ease.transform(t);
          final cx = (a.dx + b.dx) / 2;
          final cy = math.min(a.dy, b.dy) - lift;
          final u = 1 - e;
          final p = Offset(u * u * a.dx + 2 * u * e * cx + e * e * b.dx, u * u * a.dy + 2 * u * e * cy + e * e * b.dy);
          final s = 1.4 - 0.4 * e;
          return Positioned(
            left: p.dx - 14,
            top: p.dy - 14,
            child: Transform.scale(scale: s, child: Avatar(name, size: 28, ring: true)),
          );
        },
      ),
    );
  }

  Rect? _rectOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final loggedIn = ref.watch(sessionProvider.select((s) => s.user != null));
    final data = _data;
    final err = _error;
    if (err != null && data == null) {
      return StatusScreen(kind: isApiError(err, ApiCode.offline) ? StatusKind.offline : StatusKind.server, onRetry: _load);
    }
    if (data is JoinInvalid) return const StatusScreen(kind: StatusKind.inviteInvalid);
    final info = data is JoinInfo ? data : null;
    // 첫 진입이고 스켈레톤을 보이지 않았을 때만 초대장 연출(한 번 정하면 고정)
    if (info != null && _play == null) _play = !_skeleton && !reduceMotion(context);
    final play = _play ?? false;
    final already = (info?.alreadyMember ?? false) && loggedIn;
    final t = TripinText.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          TopBar(
            leading: TopLeading.close,
            backgroundOpacity: 0,
            onLeading: () => closeFlow(context, loggedIn: loggedIn),
          ),
          Expanded(
            child: DelayedSkeleton(
              loading: _loading && info == null,
              onSkeletonShown: () => _skeleton = true,
              skeleton: const _JoinSkeleton(),
              child: info == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (ownerLine(info.owner) case final owner?)
                            RiseIn(
                              dy: 12,
                              play: play,
                              delay: Duration.zero,
                              child: Text(
                                owner,
                                style: t.body2Strong.copyWith(color: c.text2),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const SizedBox(height: 14),
                          KeyedSubtree(
                            key: _ticketKey,
                            child: TearTicket(
                              key: _tear,
                              trip: info.trip,
                              people: _people ?? info.members,
                              stamp: already ? const TicketStamp(text: kBoardedStamp) : null,
                              play: play && !already,
                              onTooth: (i) {
                                if (Sm15.hapticTeeth.contains(i)) _teethHaptics.fire(Haptic.selection);
                              },
                            ),
                          ),
                          const SizedBox(height: T.s6),
                          KineticTitle(
                            already ? kJoinedTitle : kJoinTitle,
                            style: t.title1.copyWith(color: c.text1),
                            play: play,
                            delay: const Duration(milliseconds: 360),
                          ),
                          const SizedBox(height: T.s2),
                          RiseIn(
                            dy: 12,
                            play: play,
                            delay: const Duration(milliseconds: 480),
                            child: Text(TripinText.keepAll(already ? kJoinedSub : kJoinSub), style: t.body2.copyWith(color: c.text2)),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          CtaBar(
            children: [
              KeyedSubtree(
                key: _buttonKey,
                child: TButton(already ? kJoinedAction : kJoinAction, full: true, loading: _busy, onPressed: info == null ? null : _join),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 불러오는 중: 같은 자리 SkTicket(invite) + 줄 2
class _JoinSkeleton extends StatelessWidget {
  const _JoinSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return SkeletonScope(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: SkLine(t.body2, widthFactor: 0.45)),
            const SizedBox(height: 14),
            const SkTicket(TicketVariant.invite),
            const SizedBox(height: T.s6),
            SkLine(t.title1, widthFactor: 0.7),
            const SizedBox(height: T.s2),
            SkLine(t.body2, widthFactor: 0.9),
          ],
        ),
      ),
    );
  }
}
