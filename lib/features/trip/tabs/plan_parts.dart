// T4b 일정 탭 부품(W4): 머리 줄 44 · 일차 칩 52 · 그날 지도 260(SM12) · 이동 줄 · 정류장 줄 · 스켈레톤.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../data/models/models.dart';
import '../../../platform/haptics.dart';
import '../../../ui/graphics/fly_pin.dart' show PinHolds;
import '../../../ui/graphics/pins.dart' show PinKind;
import '../../../ui/graphics/route_line.dart';
import '../../../ui/graphics/route_loader.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/map/paper_map.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/reel/reel_thumb.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/icon_btn.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../util/format.dart';
import '../facts/facts_logic.dart' show dayWindowText;
import 'places_parts.dart' show MapExpandChip;

/// 일정을 처음 계산하는 동안 지도 자리 RouteLoader 이름(웹 plan-tab WAIT_LABEL)
const kPlanWaitLabel = '동선을 짜고 있어요';

// ---------------------------------------------------------------------------
// 머리 줄 44
// ---------------------------------------------------------------------------

/// 한 줄 머리(높이 고정 44): 평소 pace 20 + '{속도} · 하루 {k}곳' 와 알림(info 20 + 문구)을 같은 자리에서 150ms 크로스페이드. 누르면 R4.
class PlanHead extends StatelessWidget {
  const PlanHead({super.key, required this.alert, required this.paceText, required this.onOpen, this.openLabel = '여행 정보 보기'});

  final String? alert;
  final String paceText;
  final VoidCallback onOpen;

  /// 누르면 하는 일(읽어 주는 말)
  final String openLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final on = alert != null;
    Widget line(String icon, String text, Color color, Key key) => Row(
          key: key,
          children: [
            TripinIcon(icon, size: 20, color: color),
            const SizedBox(width: T.s2),
            Expanded(child: Text(text, style: t.body2.copyWith(color: on ? c.text1 : c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        );
    return Pressable(
      onTap: onOpen,
      scale: 0.99,
      semanticsLabel: '${alert ?? paceText}, $openLabel',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: AnimatedSwitcher(
                    duration: reduceMotion(context) ? Duration.zero : Dur.fast,
                    layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
                    child: on
                        ? line(TI.info, alert!, c.accentText, const ValueKey('alert'))
                        : line(TI.pace, paceText, c.text3, const ValueKey('pace')),
                  ),
                ),
              ),
              TripinIcon(TI.chevronRight, size: 20, color: c.text3),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 하루 창 한 줄 28
// ---------------------------------------------------------------------------

/// 그날 일정을 짤 수 있는 시각 한 줄(높이 고정 28): 도착·출발일은 비행기, 숙소를 옮기는 날은 숙소, 보통 날은 시계 아이콘 16 +
/// 서버가 쓴 한 줄('14:30 하네다 도착 뒤 16:30부터') 또는 '10:00부터 22:00까지'. 항공편·숙소를 넣은 여행에서만 보인다(planHasWindows).
class DayWindowLine extends StatelessWidget {
  const DayWindowLine({super.key, required this.day});
  final PlanDay day;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final tags = day.window?.tags ?? const <String>[];
    final special = (day.window?.reason ?? '').isNotEmpty;
    final icon = tags.contains('arrive') || tags.contains('depart') ? TX.plane : (tags.contains('move') ? TI.catStay : TI.hours);
    final text = dayWindowText(day);
    return Semantics(
      container: true,
      label: text,
      child: SizedBox(
        height: 28,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: TripinIcon(icon, size: 16, color: special ? c.accentText : c.text3)),
                const SizedBox(width: T.s2),
                Expanded(
                  child: Text(
                    text,
                    style: TripinText.tabular(t.caption.copyWith(color: special ? c.text1 : c.text2)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 공휴일·혼잡 한 줄 28
// ---------------------------------------------------------------------------

/// 그날 알아 둘 공휴일·혼잡 시기 한 줄(높이 고정 28, 달력 아이콘 16 warning + caption). 글자가 없는 날은 같은 높이의 빈 줄.
class DayCalendarLine extends StatelessWidget {
  const DayCalendarLine({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return SizedBox(
      height: 28,
      child: text.isEmpty
          ? null
          : Semantics(
              container: true,
              label: text,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                child: ExcludeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 1), child: TripinIcon(TI.calendar, size: 16, color: c.warning)),
                      const SizedBox(width: T.s2),
                      Expanded(child: Text(text, style: t.caption.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// 따로 다니는 구간 한 줄
// ---------------------------------------------------------------------------

/// 그날 따로 다니는 구간(최소 높이 40, split 아이콘 16 + caption — 두 줄까지). 다시 만나는 시각에 늦는 묶음이 있으면 경고 색.
class DaySplitLine extends StatelessWidget {
  const DaySplitLine({super.key, required this.text, required this.late, required this.onTap});
  final String text;
  final bool late;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      semanticsLabel: '$text${late ? ', 늦는 묶음이 있어요' : ''}, 따로 다니는 시간 보기',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s1),
          child: ExcludeSemantics(
            child: Row(
              children: [
                TripinIcon(TI.split, size: 16, color: late ? c.warning : c.accentText),
                const SizedBox(width: T.s2),
                Expanded(child: Text(late ? '$text · 늦는 묶음이 있어요' : text, style: t.caption.copyWith(color: c.text1), maxLines: 2, overflow: TextOverflow.ellipsis)),
                TripinIcon(TI.chevronRight, size: 16, color: c.text3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 일차 칩 52
// ---------------------------------------------------------------------------

/// 일차 칩 둘째 줄: 날짜 | '{m}곳'(날짜 없음). 4일 이하는 짧은 꼴 '1/15 (금)', 5일 이상(가로 스크롤)은 '1월 15일 (금)' — 웹 daySub
String daySub(PlanDay d, {required bool short}) => d.date != null ? fmtDate(d.date, short: short) : '${d.stops.length}곳';

/// 일차 칩 줄(52 고정): 4일 이하 = 같은 폭 격자, 5일 이상 = 가로 스크롤(시작 x ≥ kBackEdge). 고르면 selection 한 번.
/// recalc면 줄 위 2pt 흐름 줄(ink).
class DayChips extends StatefulWidget {
  const DayChips({super.key, required this.days, required this.sel, required this.recalc, required this.onSelect});

  final List<PlanDay> days;
  final int sel;
  final bool recalc;
  final ValueChanged<int> onSelect;

  @override
  State<DayChips> createState() => _DayChipsState();
}

class _DayChipsState extends State<DayChips> {
  final ScrollController _sc = ScrollController();
  final List<GlobalKey> _keys = [];

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DayChips old) {
    super.didUpdateWidget(old);
    if (old.sel != widget.sel) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// 넘치는 줄이면 고른 칩이 보이게(세로 스크롤은 건드리지 않음)
  void _reveal() {
    if (!mounted || !_sc.hasClients || widget.sel >= _keys.length) return;
    final ctx = _keys[widget.sel].currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    final list = _sc.position.context.notificationContext?.findRenderObject() as RenderBox?;
    if (box == null || list == null) return;
    final left = box.localToGlobal(Offset.zero, ancestor: list).dx + _sc.offset;
    final target = (left - (list.size.width - box.size.width) / 2).clamp(0.0, _sc.position.maxScrollExtent);
    if (reduceMotion(context)) {
      _sc.jumpTo(target);
    } else {
      unawaited(_sc.animateTo(target, duration: Dur.base, curve: Ease.out));
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final scroll = days.length >= 5;
    while (_keys.length < days.length) {
      _keys.add(GlobalKey());
    }
    Widget chip(int i) => _DayChip(
          key: _keys[i],
          index: i,
          count: days.length,
          name: '${i + 1}일차',
          sub: daySub(days[i], short: !scroll),
          longSub: days[i].date != null ? fmtDate(days[i].date) : '${days[i].stops.length}곳',
          selected: i == widget.sel,
          width: scroll ? 104 : null,
          onTap: () {
            if (i == widget.sel) return;
            Haptics.selection();
            widget.onSelect(i);
          },
        );
    final row = scroll
        ? Padding(
            padding: const EdgeInsets.only(left: kBackEdge),
            child: ListView.separated(
              controller: _sc,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: T.gutter),
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: T.s2),
              itemBuilder: (context, i) => chip(i),
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Row(
              children: [
                for (var i = 0; i < days.length; i++) ...[
                  if (i > 0) const SizedBox(width: T.s2),
                  Expanded(child: chip(i)),
                ],
              ],
            ),
          );
    // 최소 52, 글자가 커지면 아래로만 늘어남(위·아래 6 + 이름 줄 + 날짜 줄)
    final t = TripinText.of(context);
    final ts = MediaQuery.textScalerOf(context);
    double lineH(TextStyle s) => ts.scale(s.fontSize ?? 14) * (s.height ?? 1.4);
    final h = math.max(52.0, 12 + lineH(t.body2Strong) + lineH(t.caption)).ceilToDouble();
    return Semantics(
      role: ui.SemanticsRole.tabBar,
      label: '일차',
      container: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          SizedBox(height: h, child: row),
          if (widget.recalc)
            const Positioned(left: T.gutter, right: T.gutter, top: -6, height: 2, child: FlowBar()),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    super.key,
    required this.index,
    required this.count,
    required this.name,
    required this.sub,
    required this.longSub,
    required this.selected,
    required this.onTap,
    this.width,
  });

  final int index;
  final int count;
  final String name;
  final String sub;
  final String longSub;
  final bool selected;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fg = selected ? c.onInk : c.text1;
    final fg2 = selected ? c.onInk.withValues(alpha: 0.8) : c.text2;
    return Semantics(
      role: ui.SemanticsRole.tab,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      onTap: onTap,
      label: '$name, $longSub, $count개 중 ${index + 1}번째',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.97,
        button: false,
        child: AnimatedContainer(
          duration: reduceMotion(context) ? Duration.zero : Dur.fast,
          width: width,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: T.s2, vertical: 6),
          decoration: BoxDecoration(color: selected ? c.ink : c.surface, borderRadius: BorderRadius.circular(T.rMd)),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, style: TripinText.tabular(t.body2Strong.copyWith(color: fg)), maxLines: 1),
              Text(sub, style: TripinText.tabular(t.caption.copyWith(color: fg2)), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}

/// 다시 계산 중 2pt 흐름 줄(ink 조각이 왼쪽 → 오른쪽으로 1.6초마다). 움직임 줄이기면 멈춘 줄.
class FlowBar extends StatelessWidget {
  const FlowBar({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1),
        child: AmbientLoop(
          period: Dur.scan,
          builder: (context, t, _) => LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              final seg = w * 0.3;
              return Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: c.line)),
                  Positioned(left: -seg + (w + seg) * t, width: seg, top: 0, bottom: 0, child: ColoredBox(color: c.ink)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 그날 지도 260 (SM12)
// ---------------------------------------------------------------------------

/// Web Mercator로 옮긴 점(같은 확대에서 화면 거리에 비례)
Offset _project(LatLngLite p) {
  final x = (p.lng + 180) / 360;
  final s = math.sin(p.lat * math.pi / 180).clamp(-0.9999, 0.9999);
  final y = 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
  return Offset(x, y);
}

/// 각 번호 핀의 '경로상 위치 비율'(그 점까지 누적 길이 ÷ 전체 길이). route[0]이 출발점이면 정류장 i = route[i + 1].
List<double> routeFractions(List<LatLngLite> route, {required bool hasStart, required int stops}) {
  final pts = [for (final r in route) _project(r)];
  final cum = <double>[0];
  for (var i = 1; i < pts.length; i++) {
    cum.add(cum.last + (pts[i] - pts[i - 1]).distance);
  }
  final total = cum.isEmpty ? 0.0 : cum.last;
  return [
    for (var i = 0; i < stops; i++)
      () {
        final v = hasStart ? i + 1 : i;
        if (total <= 0 || v >= cum.length) return 0.0;
        return cum[v] / total;
      }(),
  ];
}

/// 그날 지도(260, 조작 없음 — 누르면 R3, 가로 밀기 없음). drawSeq가 바뀔 때마다 SM12:
/// 경로(출발점 포함)를 700ms Ease.inOut으로 그리고, 그려지는 끝이 각 번호 핀의 비율을 지나는 순간 그 핀을 drop. 숙소 핀은 0ms에.
/// 폴링·다시 계산·탭 다시 보임에는 틀지 않는다(drawSeq가 그대로). 움직임 줄이기면 끝 모습.
class PlanDayMap extends StatefulWidget {
  const PlanDayMap({
    super.key,
    required this.points,
    required this.route,
    required this.hasStart,
    required this.drawSeq,
    required this.onTap,
    required this.label,
    this.emptyCenter,
  });

  final List<MapPoint> points;
  final List<LatLngLite>? route;
  final bool hasStart;
  final int drawSeq;
  final VoidCallback onTap;
  final String label;
  final LatLngLite? emptyCenter;

  @override
  State<PlanDayMap> createState() => PlanDayMapState();
}

class PlanDayMapState extends State<PlanDayMap> with SingleTickerProviderStateMixin {
  final PaperMapController map = PaperMapController();
  late final AnimationController _t = AnimationController(vsync: this, duration: Dur.draw);
  final Set<int> _held = {};
  final Set<int> _dropped = {};
  List<(int, double)> _plan = const [];
  bool _pending = false;
  bool _reduce = false;

  /// 지금 그리는 중인지(시험용)
  bool get drawing => _t.isAnimating;

  @override
  void initState() {
    super.initState();
    _t.addListener(_tick);
    if (widget.drawSeq > 0) _arm();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = reduceMotion(context);
  }

  @override
  void didUpdateWidget(PlanDayMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.drawSeq != oldWidget.drawSeq && widget.drawSeq > 0 && !_reduce) {
      _releaseAll();
      _arm();
    } else if (!_samePoints(oldWidget.points, widget.points)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) map.fit();
      });
    }
  }

  bool _samePoints(List<MapPoint> a, List<MapPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// 그릴 준비: 번호 핀을 지금(첫 그림 전) 숨기고, 이번 프레임은 경로 없이 그린 뒤 다음 프레임에 그리기 시작
  void _arm() {
    if (reduceMotionNow) return;
    final numbered = [for (final p in widget.points) if (p.kind == PinKind.number) p];
    final route = widget.route;
    final fr = route == null || route.length < 2 ? [for (final _ in numbered) 0.0] : routeFractions(route, hasStart: widget.hasStart, stops: numbered.length);
    _plan = [for (var i = 0; i < numbered.length; i++) (numbered[i].id, fr[i])];
    for (final p in widget.points) {
      if (p.kind == PinKind.number || p.kind == PinKind.stay) {
        PinHolds.instance.hold(p.id);
        _held.add(p.id);
      }
    }
    _dropped.clear();
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  bool get reduceMotionNow => _reduce;

  Future<void> _start() async {
    if (!mounted) return;
    map.fit();
    // 숙소 핀은 0ms에
    for (final p in widget.points) {
      if (p.kind == PinKind.stay) _dropOne(p.id);
    }
    unawaited(map.playRoute(pins: false, route: true));
    setState(() => _pending = false);
    unawaited(_t.forward(from: 0));
  }

  void _tick() {
    final v = Ease.inOut.transform(_t.value);
    for (final (id, f) in _plan) {
      if (v >= f - 0.001 && !_dropped.contains(id)) _dropOne(id);
    }
  }

  void _dropOne(int id) {
    _dropped.add(id);
    if (_held.remove(id)) PinHolds.instance.release(id);
    map.drop(id);
  }

  void _releaseAll() {
    _t.stop();
    for (final id in _held) {
      PinHolds.instance.release(id);
    }
    _held.clear();
  }

  @override
  void dispose() {
    _releaseAll();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Pressable(
      onTap: widget.onTap,
      scale: 0.98,
      semanticsLabel: '${widget.label} 크게 보기',
      child: SizedBox(
        height: 260,
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(T.rXl),
                  child: AbsorbPointer(
                    child: PaperMap(
                      points: widget.points,
                      route: _pending ? null : widget.route,
                      controller: map,
                      interactive: false,
                      mini: true,
                      emptyCenter: widget.emptyCenter,
                      padding: const EdgeInsets.fromLTRB(36, 48, 36, 28),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(top: T.s3, right: T.s3, child: ExcludeSemantics(child: MapExpandChip(colors: c, text: t))),
          ],
        ),
      ),
      ),
    );
  }
}

/// 일정을 처음 계산하는 동안 지도 자리(260): surface + RouteLoader(l)
class PlanMapWait extends StatelessWidget {
  const PlanMapWait({super.key});

  @override
  Widget build(BuildContext context) => Container(
        height: 260,
        decoration: BoxDecoration(color: TripinColors.of(context).surface, borderRadius: BorderRadius.circular(T.rXl)),
        alignment: Alignment.center,
        child: const RouteLoader(label: kPlanWaitLabel, size: RouteLoaderSize.l),
      );
}

// ---------------------------------------------------------------------------
// 정류장 목록
// ---------------------------------------------------------------------------

/// 이동 줄(최소 36): 세로 점선(번호 원 가운데) + walk/transit 16 + '걸어서 3분 · 0.2km' (+ ' · ' + free-time 16 + 자유 시간)
class LegRow extends StatelessWidget {
  const LegRow({super.key, required this.text, required this.walk, this.free, this.draw = 1});

  final String text;
  final bool walk;
  final String? free;

  /// 세로 점선 그려짐(0~1)
  final double draw;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final style = t.caption.copyWith(color: c.text2);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              height: 36,
              child: ExcludeSemantics(
                child: RouteLine(
                  points: const [Offset(14, 2), Offset(14, 34)],
                  curve: 0,
                  progress: draw,
                  dash: RouteDash.dot,
                  width: 2,
                  color: c.lineStrong,
                ),
              ),
            ),
            const SizedBox(width: T.s2),
            TripinIcon(walk ? TI.walk : TI.transit, size: 16, color: c.text3),
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: text),
                    if (free != null) ...[
                      const TextSpan(text: ' · '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: TripinIcon(TI.freeTime, size: 16, color: c.text3),
                        ),
                      ),
                      TextSpan(text: free),
                    ],
                  ],
                ),
                style: TripinText.tabular(style),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 정류장 줄(최소 64): 번호 원 28(accent + 흰 caption 700) → 8 → ReelThumb s(Hero) → 12 → 제목 body1 600 + 시간 caption → [길찾기]
class StopRow extends StatelessWidget {
  const StopRow({
    super.key,
    required this.stop,
    required this.num,
    required this.save,
    required this.heroTag,
    required this.onTap,
    required this.onDirections,
    this.numScale = 1,
  });

  final PlanStop stop;
  final int num;
  final Save? save;
  final String? heroTag;
  final VoidCallback onTap;
  final VoidCallback? onDirections;

  /// 번호 원 튐(0~1.x)
  final double numScale;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final cat = c.cat(PlaceCategory.parse(stop.category));
    final s = save;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.only(left: T.gutter, right: T.s2),
        child: Row(
          children: [
            Expanded(
              child: Pressable(
                onTap: onTap,
                scale: 0.98,
                semanticsLabel: '$num번 ${stop.name}, ${stop.arrive} – ${stop.leave}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.5),
                  child: Row(
                    children: [
                      Transform.scale(
                        scale: numScale,
                        child: Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                          child: Text('$num', style: TripinText.tabular(t.caption.copyWith(fontWeight: FontWeight.w700, color: c.onAccent))),
                        ),
                      ),
                      const SizedBox(width: T.s2),
                      if (s != null)
                        ReelThumb(save: s, size: ThumbSize.s, heroTag: heroTag)
                      else
                        Container(width: 32, height: 57, decoration: BoxDecoration(color: cat.bg, borderRadius: BorderRadius.circular(6))),
                      const SizedBox(width: T.s3),
                      Expanded(
                        child: ExcludeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(stop.name, style: t.body1.copyWith(fontWeight: FontWeight.w600, color: c.text1), maxLines: 2, overflow: TextOverflow.ellipsis),
                              Text('${stop.arrive} – ${stop.leave}', style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onDirections != null) TIconButton(TI.directions, label: '길찾기', color: c.text2, onPressed: onDirections),
          ],
        ),
      ),
    );
  }
}

/// 실제 모양 스켈레톤: 머리 줄 44 + 8 + 칩 52 + 12 + 지도 260(RouteLoader) + 12 + 합계 18 + 정류장 3줄(36 + 64). 내용과 같은 간격.
class PlanSkeleton extends StatelessWidget {
  const PlanSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return SkeletonScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: T.s2),
          const Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: SkBox(h: 44, r: T.rMd)),
          const SizedBox(height: T.s2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Row(
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: T.s2),
                  const Expanded(child: SkBox(h: 52, r: T.rMd)),
                ],
              ],
            ),
          ),
          const SizedBox(height: T.s3),
          const Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: PlanMapWait()),
          const SizedBox(height: T.s3),
          Padding(padding: const EdgeInsets.symmetric(horizontal: T.gutter), child: SizedBox(height: 18, child: SkLine(t.caption, widthFactor: 0.34))),
          for (var i = 0; i < 3; i++) ...[
            const SizedBox(height: 36),
            SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                child: Row(
                  children: [
                    const SkBox(w: 28, h: 28, r: T.rFull),
                    const SizedBox(width: T.s2),
                    const SkBox(w: 32, h: 57, r: 6),
                    const SizedBox(width: T.s3),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkLine(t.body1, widthFactor: i.isOdd ? 0.58 : 0.72),
                          const SizedBox(height: 4),
                          SkLine(t.caption, widthFactor: 0.3),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
