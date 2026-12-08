// 보딩 티켓(명세 §6.2-6, 웹 ui/ticket.tsx). 구조: [위 CityArt 띠] / 몸통 | 진짜 잘린 절취선(반원 홈 + 점선) | 그루터기.
//  변형  높이  띠             몸통                                                    그루터기(폭)
//  list  222   strip 64      코드 줄 → '인천 / 東京 · 도쿄' → 제목 body1 700(2줄) → 날짜 → 메타    96: '출발까지' + D-day + 바코드
//  header 110  없음          코드 줄(작게) + 곳 → 제목 title2 → 날짜(요일 포함)           88: D-day + stubFoot(AvatarStack 28 → R5)
//  invite 274  wide 96       코드 줄 → 곳 → 제목 title2 → 날짜 → 발: AvatarStack 28 + 이름     96: D-day
//  preview 222 strip 64      list와 같음(메타 = '속도 · 숙소')                              96: D-day + 도장(PassportStamp 64) 자리
// play: 아래 56에서 미끄러져 올라옴(Springs.soft) → 띠 시차(80ms) → 루트 그려짐(250ms) → D-day 넘김(350ms) → 아바타(420ms) → 도장(600ms).
// TicketAnchors: 여행 상세 머리 티켓의 자리(SM14 완료 → 머리 비행이 씀).
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../util/format.dart';
import '../../../util/seeded.dart';
import '../../motion/motion.dart';
import '../../theme/tripin_colors.dart';
import '../../theme/tripin_text.dart';
import '../../widgets/avatar.dart';
import '../../widgets/badge.dart';
import '../../widgets/pressable.dart';
import '../city/city_art.dart';
import '../passport_stamp.dart';
import '../pattern.dart';
import '../route_line.dart';
import '../split_flap.dart';
import 'ticket_kind.dart';
import 'ticket_shape.dart';

export 'ticket_kind.dart';

/// 그루터기 위 도장(만들기·참여 완료)
class TicketStamp {
  const TicketStamp({this.text = '탑승 확정', this.date});
  final String text;

  /// 'YYYY.MM.DD'(없으면 가는 날)
  final String? date;
}

/// 'YYYY-MM-DD' → 'YYYY.MM.DD'
String? stampDateOf(String? iso) {
  final m = iso == null ? null : RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  return m == null ? null : '${m[1]}.${m[2]}.${m[3]}';
}

/// 티켓 안 글자 배율 상한(고정 높이 종이)
const double kTicketTextScaleCap = 1.3;

class BoardingTicket extends StatefulWidget {
  const BoardingTicket({
    super.key,
    required this.variant,
    required this.city,
    required this.title,
    this.startDate,
    this.endDate,
    this.foot,
    this.people = const [],
    this.band,
    this.stubFoot,
    this.stamp,
    this.play = false,
    this.delay = Duration.zero,
    this.onTap,
    this.onStamp,
    this.today,
    this.bandLoop = false,
  });

  final TicketVariant variant;
  final String city;
  final String title;
  final String? startDate, endDate;

  /// 발 줄(list '장소 9곳 · 3명', preview '적당히 · 하루 4곳 · 숙소 OO'). invite는 people
  final String? foot;

  /// invite 발: 함께하는 사람 이름
  final List<String> people;

  /// 위 CityArt 띠(기본: header만 끔)
  final bool? band;

  /// 그루터기 아래 칸(바코드 자리) — 여행 머리는 AvatarStack 버튼
  final Widget? stubFoot;

  /// 그루터기 위 도장(만들기·참여 완료)
  final TicketStamp? stamp;
  final bool play;
  final Duration delay;

  /// 티켓 전체 누름(/trips 카드)
  final VoidCallback? onTap;

  /// 도장이 닿는 순간(햅틱은 부른 쪽 — heavy)
  final VoidCallback? onStamp;

  /// D-day 기준 날(시험·골든용 — 없으면 오늘)
  final DateTime? today;

  /// 위 CityArt 띠의 잔잔한 루프(해·구름 — AmbientLoop, 덮이면 멈춤). F2 초대장처럼 오래 머무는 화면만 켠다(I 통합, W1 요청).
  final bool bandLoop;

  @override
  State<BoardingTicket> createState() => _BoardingTicketState();
}

class _BoardingTicketState extends State<BoardingTicket> with SingleTickerProviderStateMixin {
  AnimationController? _rise;
  static final _soft = SpringCurve(Springs.soft);
  bool _go = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rise != null) return;
    _go = widget.play && !reduceMotion(context);
    if (_go) {
      _rise = AnimationController(vsync: this, duration: widget.delay + _soft.duration)..forward();
    }
  }

  @override
  void dispose() {
    _rise?.dispose();
    super.dispose();
  }

  Duration _at(int ms) => widget.delay + (_go ? Duration(milliseconds: ms) : Duration.zero);

  @override
  // 높이가 고정된 종이라 글자 배율은 1.3에서 멈춘다(배율 2.0에서 코드 줄이 넘치던 것 — I 통합, W1·W3 보고. 화면마다 따로 걸던 상한을 여기 하나로).
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: kTicketTextScaleCap,
        child: LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth)),
      );

  Widget _build(BuildContext context, double outerWidth) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final v = widget.variant;
    final header = v == TicketVariant.header;
    final withBand = widget.band ?? !header;
    final stubW = ticketStubWidth(v);
    final h = ticketHeight(v);
    final bandH = v == TicketVariant.invite ? 96.0 : 64.0;
    final hanja = cityHanja(widget.city);
    final code = cityCode(widget.city);
    final cityName = widget.city.trim().isEmpty ? '여행지' : widget.city;
    final dateText = dateRange(widget.startDate, widget.endDate, weekday: header);
    final dd = dday(widget.startDate, widget.endDate, today: widget.today);
    final peopleTextWidth = (outerWidth.isFinite ? outerWidth : 350) - stubW - 36 - AvatarStack.widthOf(widget.people.length) - 4 - 8;

    final codeStyle = header
        ? t.captionStrong.copyWith(fontWeight: FontWeight.w800, letterSpacing: 13 * 0.06, color: c.text1)
        : t.code.copyWith(color: c.text1);
    final place = Text.rich(
      TextSpan(children: [
        if (hanja != null) ...[
          TextSpan(text: hanja, style: TripinText.ja(t.caption.copyWith(color: c.text2))),
          const TextSpan(text: ' · '),
        ],
        TextSpan(text: cityName),
      ]),
      style: t.caption.copyWith(color: c.text2),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final route = Row(
      children: [
        Text(kHomeCode, style: TripinText.tabular(codeStyle)),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: header ? 12 : 16,
            child: _TicketRoute(play: _go, delay: _at(250), width: header ? 2 : 2.5),
          ),
        ),
        const SizedBox(width: 8),
        Text(code, style: TripinText.tabular(codeStyle)),
        if (header) ...[const SizedBox(width: 4), Flexible(child: place)],
      ],
    );
    final titleStyle = switch (v) {
      TicketVariant.header || TicketVariant.invite => t.title2.copyWith(color: c.text1),
      _ => t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1),
    };
    final body = Padding(
      padding: EdgeInsets.fromLTRB(20, header ? 15 : 12, 16, header ? 15 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          route,
          if (!header)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Text(kHomeCity, style: t.caption.copyWith(color: c.text2)),
                  const SizedBox(width: 12),
                  Expanded(child: Align(alignment: Alignment.centerRight, child: place)),
                ],
              ),
            ),
          SizedBox(height: header ? 4 : 8),
          Text(TripinText.keepAll(widget.title), style: titleStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
          SizedBox(height: header ? 4 : 0),
          Text(dateText, style: TripinText.tabular(t.caption.copyWith(color: c.text1)), maxLines: 1, overflow: TextOverflow.ellipsis),
          const Spacer(),
          if (v == TicketVariant.invite && widget.people.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _People(names: widget.people, play: _go, delay: _at(420), maxTextWidth: peopleTextWidth),
            )
          else if (widget.foot != null && widget.foot!.isNotEmpty && !header)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(widget.foot!, style: TripinText.tabular(t.caption.copyWith(color: c.text2)), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );
    final stamp = widget.stamp;
    final stub = Container(
      width: stubW,
      color: c.surface,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _StubMain(dd: dd, play: _go, delay: _at(350), note: !(stamp != null && v == TicketVariant.preview)),
          if (stamp == null && widget.stubFoot != null) ...[const SizedBox(height: 8), widget.stubFoot!],
          if (stamp == null && widget.stubFoot == null) ...[
            const SizedBox(height: 8),
            Barcode(
              seedText: '${widget.city}|${widget.title}|${widget.startDate ?? ''}',
              width: header ? 56 : 64,
              height: header ? 14 : 20,
              color: c.text1.withValues(alpha: 0.7),
            ),
          ],
          if (stamp != null) ...[
            const SizedBox(height: 4),
            PassportStamp(
              text: stamp.text,
              date: stamp.date ?? stampDateOf(widget.startDate),
              mark: StampMark.check,
              size: 64,
              play: widget.play,
              delay: _at(600),
              seed: hashSeed(widget.title),
              onStamp: widget.onStamp,
            ),
          ],
        ],
      ),
    );
    final shape = TicketShape(stubWidth: stubW, side: c.isDark ? BorderSide(color: c.line) : BorderSide.none);
    Widget ticket = ConstrainedBox(
      constraints: BoxConstraints(minHeight: h),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: c.raised, shape: shape, shadows: c.shadow1),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: TicketShape(stubWidth: stubW)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (withBand)
                Container(
                  height: bandH,
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                  child: CityArt(
                    city: widget.city,
                    variant: v == TicketVariant.invite ? CityVariant.wide : CityVariant.strip,
                    play: _go,
                    delay: _at(80),
                    loop: widget.bandLoop,
                  ),
                ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: h - (withBand ? bandH + 1 : 0)),
                child: IntrinsicHeight(
                  child: Stack(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [Expanded(child: body), stub],
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(painter: TicketPerforation(stubWidth: stubW, color: c.lineStrong)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final rise = _rise;
    if (rise != null) {
      ticket = AnimatedBuilder(
        animation: rise,
        builder: (context, child) {
          final total = rise.duration!.inMicroseconds;
          final p = ((rise.value * total - widget.delay.inMicroseconds) / _soft.duration.inMicroseconds).clamp(0.0, 1.0);
          final y = 56 * (1 - _soft.transform(p));
          final o = (p * 2).clamp(0.0, 1.0);
          return Opacity(opacity: o, child: Transform.translate(offset: Offset(0, y), child: child));
        },
        child: ticket,
      );
    }
    final label = [widget.title, dateText, if (widget.foot != null) widget.foot!, _ddayLabel(dd)].join(', ');
    if (widget.onTap == null) {
      return Semantics(label: label, container: true, child: ExcludeSemantics(child: RepaintBoundary(child: ticket)));
    }
    return Pressable(
      onTap: widget.onTap,
      scale: 0.98,
      semanticsLabel: label,
      child: ExcludeSemantics(child: RepaintBoundary(child: ticket)),
    );
  }
}

String _ddayLabel(DDay d) => switch (d.kind) {
      DDayKind.before => '출발까지 D-${d.n}',
      DDayKind.during => '여행 중',
      DDayKind.after => '다녀옴',
      DDayKind.none => '날짜 미정',
    };

class _StubMain extends StatelessWidget {
  const _StubMain({required this.dd, required this.play, required this.delay, this.note = true});
  final DDay dd;
  final bool play;
  final Duration delay;
  final bool note;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    switch (dd.kind) {
      case DDayKind.before:
        final style = TripinText.tabular(t.title1.copyWith(color: c.accentText, fontWeight: FontWeight.w800, letterSpacing: 0));
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (note) Text('출발까지', style: t.caption.copyWith(color: c.text2)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('D-', style: style),
                  SplitFlap(value: '${dd.n}', play: play, delay: delay, tone: SplitFlapTone.plain, style: style, semanticsLabel: 'D-${dd.n}'),
                ],
              ),
            ),
          ],
        );
      case DDayKind.during:
        return const TBadge('여행 중', tone: BadgeTone.accent);
      case DDayKind.after:
        return const TBadge('다녀옴');
      case DDayKind.none:
        return Text('날짜 미정', style: t.caption.copyWith(color: c.text2));
    }
  }
}

/// invite 발: 아바타 28 + '지우 · 민준 · 서연'(한 줄에 안 들어가면 '{n}명이 함께해요')
class _People extends StatelessWidget {
  const _People({required this.names, required this.play, required this.delay, required this.maxTextWidth});
  final List<String> names;
  final bool play;
  final Duration delay;

  /// 이름 글자가 쓸 수 있는 폭(티켓 바깥에서 잰 값 — IntrinsicHeight 안이라 LayoutBuilder를 쓰지 않음)
  final double maxTextWidth;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final style = t.body2.copyWith(color: c.text1);
    final joined = names.join(' · ');
    final tp = TextPainter(
      text: TextSpan(text: joined, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = tp.width <= maxTextWidth + 0.5;
    tp.dispose();
    return Row(
      children: [
        AvatarStack(names, size: 28, play: play, delay: delay),
        const SizedBox(width: 8),
        Expanded(child: Text(fits ? joined : '${names.length}명이 함께해요', style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// 'ICN ┈┈ TYO' 사이 루트 점선(양 끝 원) — 그려지기 연출. 상자 폭에 맞춰 painter가 점을 정한다(LayoutBuilder 없음).
class _TicketRoute extends StatefulWidget {
  const _TicketRoute({required this.play, required this.delay, required this.width});
  final bool play;
  final Duration delay;
  final double width;

  @override
  State<_TicketRoute> createState() => _TicketRouteState();
}

class _TicketRouteState extends State<_TicketRoute> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.delay + Dur.draw, value: widget.play ? 0 : 1);
    if (widget.play) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final total = _c.duration!.inMicroseconds;
          final p = _c.value >= 1
              ? 1.0
              : Ease.inOut.transform(((_c.value * total - widget.delay.inMicroseconds) / Dur.draw.inMicroseconds).clamp(0.0, 1.0));
          return CustomPaint(painter: _TicketRoutePainter(c.accent, c.raised, p, widget.width), size: Size.infinite);
        },
      ),
    );
  }
}

class _TicketRoutePainter extends CustomPainter {
  _TicketRoutePainter(this.color, this.fill, this.progress, this.width);
  final Color color, fill;
  final double progress, width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 24) return;
    final y = size.height / 2;
    RoutePainter(
      points: [Offset(5, y), Offset(size.width - 5, y)],
      color: color,
      curve: 0,
      progress: progress,
      width: width,
      ends: true,
      endFill: fill,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_TicketRoutePainter old) => old.progress != progress || old.color != color;
}

// ---------- 머리 티켓 자리(SM14) ----------

/// 여행 상세 머리 티켓의 자리. T4 머리 티켓이 register/unregister, 완료 → 머리 비행이 rectOf·hold·release.
abstract final class TicketAnchors {
  static final Map<int, List<GlobalKey>> _keys = {};
  static final ValueNotifier<Set<int>> _held = ValueNotifier(const {});

  /// 지금 그리지 않을(비행 중인) 여행 id — 머리 티켓이 듣는다
  static ValueListenable<Set<int>> get held => _held;

  static void register(int tripId, GlobalKey key) => (_keys[tripId] ??= []).add(key);

  static void unregister(int tripId, GlobalKey key) {
    final l = _keys[tripId];
    l?.remove(key);
    if (l != null && l.isEmpty) _keys.remove(tripId);
  }

  static void hold(int tripId) => _held.value = {..._held.value, tripId};

  static void release(int tripId) {
    if (!_held.value.contains(tripId)) return;
    _held.value = {..._held.value}..remove(tripId);
  }

  static Rect? _measure(int tripId) {
    final keys = (_keys[tripId] ?? const <GlobalKey>[]).reversed.toList();
    Rect? rectOfKey(GlobalKey k) {
      final box = k.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) return box.localToGlobal(Offset.zero) & box.size;
      return null;
    }

    // 1) 보이는 쪽(TickerMode 켜짐)을 고른다 — 같은 여행 상세가 두 가지에 있을 때
    for (final k in keys) {
      final ctx = k.currentContext;
      if (ctx == null || !TickerMode.valuesOf(ctx).enabled) continue;
      final r = rectOfKey(k);
      if (r != null) return r;
    }
    // 2) 완료(/done) 밑에서 덮인 채 기다리는 여행 상세(CoveredScope: 틱·그리기만 끄고 배치는 남김)도 자리로 쓴다(I 통합, SM14).
    //    다만 쉬는 탭 가지(go_router Offstage) 안의 것은 화면에 없으므로 건너뛴다.
    for (final k in keys) {
      final ctx = k.currentContext;
      if (ctx == null) continue;
      var hidden = false;
      ctx.visitAncestorElements((e) {
        final w = e.widget;
        if (w is Offstage && w.offstage) hidden = true;
        return !hidden;
      });
      if (hidden) continue;
      final r = rectOfKey(k);
      if (r != null) return r;
    }
    return null;
  }

  /// 루트 좌표 사각. 아직 배치 전이면 한 프레임 기다렸다 다시 잰다(그래도 없으면 null).
  static Future<Rect?> rectOf(int tripId) async {
    final r = _measure(tripId);
    if (r != null) return r;
    await WidgetsBinding.instance.endOfFrame;
    return _measure(tripId);
  }
}

/// (시험용) 등록 수
@visibleForTesting
int debugTicketAnchorCount(int tripId) => TicketAnchors._keys[tripId]?.length ?? 0;

/// 스켈레톤·자리 잡기용 높이
double boardingTicketHeight(TicketVariant v) => ticketHeight(v);
