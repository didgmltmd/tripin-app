// T4 여행 상세 머리(명세 §7 T4, 웹 screens/trip/header.tsx) + 티켓 Hero(SM17, T3와 함께 씀).
// - TripBand: 화면 맨 위부터 CityArt band(높이 = 위 안전 영역 + 129, 390×844에서 176) + 띠를 가로지르는 루트 점선.
//   첫 진입이면 레이어 시차(CityArt play) → 300ms 뒤 루트가 왼쪽 → 오른쪽으로 그려짐(700ms Ease.inOut).
//   배경 루프(해·구름 — 이 화면 루프 1)는 '한 바퀴(24초) 돌고 쉰다': 화면에 들어올 때·덮임이 풀릴 때·띠가 다시 보일 때 한 바퀴.
//   띠가 위 바 뒤로 완전히 숨으면(불투명 바) 멈춘다 — 보이지 않는 곳에서 돌지 않음(아트 디렉션 §6-4).
// - TripHeaderTicket: BoardingTicket header 110 + 그루터기 아래 함께하는 사람(아바타 24 + 초대 원 24 → R5).
//   그루터기 전체(88×110)가 R5 누름 자리(44 이상). TicketAnchors에 자리를 등록하고 hold 중이면 그리지 않는다(SM14).
// - TicketHero: 'ticket:<id>' Hero. 비행 중에는 출발·도착 티켓을 각자 제 크기로 겹쳐(출발 1−t, 도착 t) 비행 사각으로 자른다
//   (글자가 늘어나 보이지 않게, §5.3). 아래쪽을 맞춰 겹치므로 목록 티켓의 띠가 위로 잘려 사라지며 머리 티켓이 된다.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../app/hero_tags.dart';
import '../../data/models/models.dart';
import '../../ui/graphics/city/city_art.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/graphics/ticket/ticket_shape.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/routes/covered_scope.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/pressable.dart';
import '../../util/format.dart';

// ---------------------------------------------------------------------------
// 띠(배너)
// ---------------------------------------------------------------------------

/// 띠 높이: 390×844(위 안전 영역 47)에서 176. 머리 티켓(위 안전 영역 + 103)이 띠 아래 26을 덮는다.
double tripBandHeight(BuildContext context) => MediaQuery.paddingOf(context).top + 129;

/// 머리 티켓 윗변(화면 기준) = 위 안전 영역 + 103
double tripTicketTop(BuildContext context) => MediaQuery.paddingOf(context).top + 103;

/// 루트 한 바퀴(CityArt loop 한 주기 = 해 8초 × 3 = 구름 12초 × 2)
const Duration kBandLoopRound = Duration(seconds: 24);

class TripBand extends StatefulWidget {
  const TripBand({
    super.key,
    required this.city,
    required this.play,
    this.delay = Duration.zero,
    required this.visible,
  });

  final String city;

  /// 첫 진입 연출(레이어 시차 + 루트 그리기)
  final bool play;

  /// 연출 시작 지연(티켓 Hero가 끝난 뒤 — 450ms)
  final Duration delay;

  /// 띠가 지금 보이는지(위 바 뒤로 숨으면 false — 루프를 멈춤, 다시 보이면 한 바퀴)
  final ValueListenable<bool> visible;

  @override
  State<TripBand> createState() => TripBandState();
}

class TripBandState extends State<TripBand> with SingleTickerProviderStateMixin {
  late final AnimationController _route;
  Timer? _loopTimer;
  bool _loop = false;
  bool _wasAllowed = false;

  /// (시험용) 지금 루프가 도는 중인지
  @visibleForTesting
  bool get looping => _loop;

  @override
  void initState() {
    super.initState();
    final play = widget.play;
    _route = AnimationController(
      vsync: this,
      duration: widget.delay + Beat.title + Dur.draw,
      value: play ? 0 : 1,
    );
    if (play) _route.forward();
    widget.visible.addListener(_onVisible);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 탭이 다시 보이거나 덮임이 풀리면 한 바퀴
    final allowed = TickerMode.valuesOf(context).enabled && !CoveredScope.isCovered(context) && !reduceMotion(context);
    if (allowed && !_wasAllowed) _startRound(after: widget.play ? widget.delay + Beat.end : Duration.zero);
    if (!allowed) _stopRound();
    _wasAllowed = allowed;
  }

  @override
  void didUpdateWidget(TripBand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) {
      oldWidget.visible.removeListener(_onVisible);
      widget.visible.addListener(_onVisible);
    }
  }

  void _onVisible() {
    if (widget.visible.value) {
      if (_wasAllowed) _startRound();
    } else {
      _stopRound();
    }
  }

  /// 루프 한 바퀴(띠가 보이고 덮이지 않았을 때만). 당겨서 새로 고침 뒤에도 부른다.
  void startRound() => _startRound();

  void _startRound({Duration after = Duration.zero}) {
    if (!mounted || !widget.visible.value) return;
    _loopTimer?.cancel();
    if (after > Duration.zero && !_loop) {
      _loopTimer = Timer(after, () => _startRound());
      return;
    }
    if (!_loop) setState(() => _loop = true);
    _loopTimer = Timer(kBandLoopRound, _stopRound);
  }

  void _stopRound() {
    _loopTimer?.cancel();
    _loopTimer = null;
    if (_loop && mounted) setState(() => _loop = false);
  }

  @override
  void dispose() {
    widget.visible.removeListener(_onVisible);
    _loopTimer?.cancel();
    _route.dispose();
    super.dispose();
  }

  double _routeProgress() {
    final total = _route.duration!.inMicroseconds;
    final start = (widget.delay + Beat.title).inMicroseconds;
    if (_route.value >= 1) return 1;
    final p = ((_route.value * total - start) / Dur.draw.inMicroseconds).clamp(0.0, 1.0);
    return Ease.inOut.transform(p);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CityArt(city: widget.city, variant: CityVariant.band, play: widget.play, delay: widget.delay, loop: _loop),
          // 띠를 가로지르는 루트: 보이는 띠 바닥(티켓 윗변) − 24 근처에서 오른쪽 위로 휘어 오름(집 → 여행지)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _route,
              builder: (context, _) => CustomPaint(
                painter: _BandRoutePainter(
                  color: c.accent,
                  fill: c.raised,
                  progress: _routeProgress(),
                  y: top + 103 - 24,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BandRoutePainter extends CustomPainter {
  _BandRoutePainter({required this.color, required this.fill, required this.progress, required this.y});
  final Color color, fill;
  final double progress, y;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || size.width < 80) return;
    final w = size.width;
    final yy = math.min(y, size.height - 8);
    RoutePainter(
      points: [Offset(w * 0.07, yy), Offset(w * 0.62, yy - 30)],
      color: color,
      curve: 0.32,
      progress: progress,
      width: 2.5,
      ends: true,
      endFill: fill,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_BandRoutePainter old) => old.progress != progress || old.color != color || old.y != y;
}

// ---------------------------------------------------------------------------
// 머리 티켓
// ---------------------------------------------------------------------------

/// 티켓 글자 배율 상한(§8.9 그래픽 글자 1.3 — 고정 높이 티켓 안의 도시 코드·D-day가 넘치지 않게)
const double kTicketTextScaleMax = 1.3;

/// 그루터기 안쪽 폭(88 − 양옆 8)
const double _kStubInner = 72;

/// 함께하는 사람 아바타 크기 — 그루터기 안쪽 72에 아바타 셋 + 초대 원이 겹침 8로 딱 들어가는 크기(웹 header.tsx와 같은 24)
const double kCrewAvatar = 24;

/// 함께하는 사람 접근 이름(웹 Crew)
String crewLabel(List<String> names) =>
    names.length <= 1 ? '아직 나 혼자예요, 친구 초대하기' : '함께하는 사람 ${names.length}명: ${names.join(', ')}, 초대하기';

class TripHeaderTicket extends StatefulWidget {
  const TripHeaderTicket({
    super.key,
    required this.trip,
    required this.members,
    required this.onMembers,
    this.hero = false,
    this.playTicket = false,
    this.playCrew = false,
    this.crewDelay = Duration.zero,
    this.today,
  });

  final Trip trip;

  /// 멤버 이름(모르면 null — seed만 있을 때는 초대 원만)
  final List<String>? members;
  final VoidCallback onMembers;

  /// 티켓에서 열었으면 Hero(태그 `ticket:{id}`)
  final bool hero;

  /// 티켓 자체의 첫 진입 연출(올라옴 + D-day 넘김) — 티켓 밖에서 열었을 때만
  final bool playTicket;

  /// 아바타 60ms 간격 톡
  final bool playCrew;
  final Duration crewDelay;
  final DateTime? today;

  @override
  State<TripHeaderTicket> createState() => _TripHeaderTicketState();
}

class _TripHeaderTicketState extends State<TripHeaderTicket> {
  final GlobalKey _anchor = GlobalKey(debugLabel: 'tripHeaderTicket');
  final ValueNotifier<bool> _pressed = ValueNotifier(false);
  late int _registered;

  @override
  void initState() {
    super.initState();
    _registered = widget.trip.id;
    TicketAnchors.register(_registered, _anchor);
  }

  @override
  void didUpdateWidget(TripHeaderTicket old) {
    super.didUpdateWidget(old);
    if (old.trip.id != widget.trip.id) {
      TicketAnchors.unregister(_registered, _anchor);
      _registered = widget.trip.id;
      TicketAnchors.register(_registered, _anchor);
    }
  }

  @override
  void dispose() {
    TicketAnchors.unregister(_registered, _anchor);
    _pressed.dispose();
    super.dispose();
  }

  Widget _ticket({required bool play, required bool playCrew, bool interactive = true}) {
    final t = widget.trip;
    final ticket = BoardingTicket(
      variant: TicketVariant.header,
      city: t.city,
      title: t.title,
      startDate: t.startDate,
      endDate: t.endDate,
      play: play,
      today: widget.today,
      stubFoot: _Crew(
        names: widget.members,
        play: playCrew,
        delay: widget.crewDelay,
        pressed: interactive ? _pressed : null,
      ),
    );
    return MediaQuery.withClampedTextScaling(maxScaleFactor: kTicketTextScaleMax, child: ticket);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.trip.id;
    final names = widget.members ?? const <String>[];
    Widget ticket = Stack(
      children: [
        // 화면 제목(여행 이름)은 티켓이 말한다 — 함께하는 사람 버튼은 따로 떨어진 노드(container)
        Semantics(header: true, child: _ticket(play: widget.playTicket, playCrew: widget.playCrew)),
        // 그루터기 전체 = R5 누름 자리(보이는 반응은 아바타 줄이 0.92배)
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: ticketStubWidth(TicketVariant.header),
          child: Semantics(
            container: true,
            child: Listener(
            onPointerDown: (_) => _pressed.value = true,
            onPointerUp: (_) => _pressed.value = false,
            onPointerCancel: (_) => _pressed.value = false,
            child: Pressable(
              scale: 1,
              onTap: widget.onMembers,
              semanticsLabel: crewLabel(names),
              child: const SizedBox.expand(),
            ),
          ),
          ),
        ),
      ],
    );
    if (widget.hero) {
      ticket = TicketHero(
        tripId: id,
        variant: TicketVariant.header,
        face: (context) => _ticket(play: false, playCrew: false, interactive: false),
        child: ticket,
      );
    }
    return ValueListenableBuilder<Set<int>>(
      valueListenable: TicketAnchors.held,
      builder: (context, held, child) => Visibility(
        visible: !held.contains(id),
        maintainSize: true,
        maintainState: true,
        maintainAnimation: true,
        child: child!,
      ),
      child: RepaintBoundary(key: _anchor, child: ticket),
    );
  }
}

/// 그루터기 아래 칸: 겹친 아바타 24(셋까지, 넘으면 둘 + '+n') + 점선 원 '+'(초대). 폭 = 그루터기 안쪽 72 이하.
class _Crew extends StatelessWidget {
  const _Crew({required this.names, required this.play, required this.delay, this.pressed});
  final List<String>? names;
  final bool play;
  final Duration delay;
  final ValueListenable<bool>? pressed;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final list = names ?? const <String>[];
    final max = list.length > 3 ? 2 : 3;
    final stackW = AvatarStack.widthOf(list.length, size: kCrewAvatar, max: max);
    final w = math.min(_kStubInner, stackW == 0 ? kCrewAvatar : stackW + kCrewAvatar - 8);
    Widget row = SizedBox(
      width: w,
      height: kCrewAvatar,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (list.isNotEmpty) Positioned(left: 0, top: 0, child: AvatarStack(list, size: kCrewAvatar, max: max, play: play, delay: delay)),
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: kCrewAvatar,
              height: kCrewAvatar,
              decoration: BoxDecoration(color: c.raised, shape: BoxShape.circle),
              child: CustomPaint(
                painter: _DashedRing(c.lineStrong),
                child: Center(child: TripinIcon(TI.plus, size: 14, color: c.text1)),
              ),
            ),
          ),
        ],
      ),
    );
    final p = pressed;
    if (p != null) {
      row = ValueListenableBuilder<bool>(
        valueListenable: p,
        builder: (context, down, child) => AnimatedScale(
          scale: down ? 0.92 : 1,
          duration: const Duration(milliseconds: 80),
          curve: Ease.out,
          child: child,
        ),
        child: row,
      );
    }
    return ExcludeSemantics(child: row);
  }
}

class _DashedRing extends CustomPainter {
  _DashedRing(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 0.75;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const n = 10;
    const sweep = 2 * math.pi / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: r), i * sweep, sweep * 0.55, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color;
}

// ---------------------------------------------------------------------------
// 티켓 Hero(SM17)
// ---------------------------------------------------------------------------

/// 여행 티켓 Hero(태그 `ticket:{id}`). face = 비행 중 그릴 연출 없는 모습(목록 222 또는 머리 110).
class TicketHero extends StatelessWidget {
  const TicketHero({super.key, required this.tripId, required this.variant, required this.face, required this.child});

  final int tripId;
  final TicketVariant variant;
  final WidgetBuilder face;
  final Widget child;

  @override
  Widget build(BuildContext context) => Hero(
        tag: ticketHeroTag(tripId),
        transitionOnUserGestures: true,
        flightShuttleBuilder: ticketFlightShuttle,
        child: _TicketFace(variant: variant, face: face, child: child),
      );
}

class _TicketFace extends StatelessWidget {
  const _TicketFace({required this.variant, required this.face, required this.child});
  final TicketVariant variant;
  final WidgetBuilder face;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// 티켓 Hero 비행 모양: 두 티켓을 각자 제 크기로 아래를 맞춰 겹치고(머리 티켓 = t, 목록 티켓 = 1 − t) 비행 사각으로 자른다.
Widget ticketFlightShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final from = (fromHeroContext.widget as Hero).child;
  final to = (toHeroContext.widget as Hero).child;
  if (from is! _TicketFace || to is! _TicketFace) return (toHeroContext.widget as Hero).child;
  final fromSize = (fromHeroContext.findRenderObject() as RenderBox?)?.size ?? Size.zero;
  final toSize = (toHeroContext.findRenderObject() as RenderBox?)?.size ?? Size.zero;
  // push: from = 목록(아래 화면), to = 머리 / pop: from = 머리(닫히는 화면), to = 목록. 값은 언제나 '머리 쪽 진행'.
  final headerIsTo = direction == HeroFlightDirection.push;
  final head = headerIsTo ? to : from;
  final list = headerIsTo ? from : to;
  final headSize = headerIsTo ? toSize : fromSize;
  final listSize = headerIsTo ? fromSize : toSize;
  // animation = 여행 상세 라우트의 값(push 0→1, pop 1→0) = 머리 티켓이 보이는 정도.
  // 밑에는 불투명 티켓 판(그루터기 폭 96 → 88)을 깔아 두 모습이 겹치는 동안 띠·배경이 비치지 않게 하고,
  // 목록 모습은 앞 60%에 사라지고 머리 모습은 40%부터 나타난다(두 글자가 오래 겹치지 않게).
  final listOut = CurvedAnimation(parent: ReverseAnimation(animation), curve: const Interval(0.4, 1, curve: Ease.out));
  final headIn = CurvedAnimation(parent: animation, curve: const Interval(0.4, 1, curve: Ease.out));
  final c = TripinColors.of(flightContext);
  final listStub = ticketStubWidth(TicketVariant.list), headStub = ticketStubWidth(TicketVariant.header);
  return Stack(
    clipBehavior: Clip.hardEdge,
    children: [
      Positioned.fill(
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, _) => DecoratedBox(
            decoration: ShapeDecoration(
              color: c.raised,
              shape: TicketShape(stubWidth: listStub + (headStub - listStub) * animation.value.clamp(0.0, 1.0)),
              shadows: c.shadow1,
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: ClipRect(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: 0,
                bottom: 0,
                width: listSize.width,
                height: listSize.height,
                child: FadeTransition(opacity: listOut, child: Builder(builder: list.face)),
              ),
              Positioned(
                left: 0,
                bottom: 0,
                width: headSize.width,
                height: headSize.height,
                child: FadeTransition(opacity: headIn, child: Builder(builder: head.face)),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// 여행 D-day·날짜를 포함한 티켓 접근 이름(목록 티켓 누름 자리)
String ticketLabel(Trip t, {DateTime? today}) {
  final d = dday(t.startDate, t.endDate, today: today);
  final dd = switch (d.kind) {
    DDayKind.before => '출발까지 D-${d.n}',
    DDayKind.during => '여행 중',
    DDayKind.after => '다녀옴',
    DDayKind.none => '날짜 미정',
  };
  return [t.title, dateRange(t.startDate, t.endDate), '장소 ${t.placeCount ?? 0}곳 · ${t.memberCount ?? 1}명', dd].join(', ');
}

/// 가로 여백 안 머리 티켓 자리 높이(티켓 110 — 제목이 두 줄이면 늘어날 수 있음)
const double kHeaderTicketMin = T.ticketHeader;
