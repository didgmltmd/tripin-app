// F1 2단계 날짜(명세 §7 F1 '달력', W3 steps/date_step.dart): 웹 날짜 입력칸 두 개를 한 달 달력으로 바꾼 앱판.
// - 7열(일~토, 머리 caption text2), 칸 44 높이, 월 이름 body1 700 + 좌우 back·chevron-right 44. 월 넘김은 가로 PageView
//   (달력 상자 안에서만 — 상자가 옆 여백 20 안이라 시작 x ≥ kBackEdge).
// - 첫 누름 = 가는 날(ink 원 36 + 흰 글자 + 그 위 브랜드 핀 16이 떨어짐), 둘째 누름(같거나 뒤) = 오는 날(같은 모양) → 두 날 사이 칸들에
//   accentSoft 띠 + 가는 날 칸 가운데에서 오는 날 칸 가운데로 루트 점선이 그려짐(줄이 바뀌면 칸 가운데를 차례로 잇는 꺾은 경로, 700ms
//   Ease.inOut) + selection. 가는 날보다 앞을 누르면 그 날이 새 가는 날(오는 날 비움). 오늘 이전은 흐림(누를 수 있음 — 웹도 막지 않음).
// - 요약 줄 18 고정('3박 4일' / '가는 날을 골라 주세요' / '오는 날을 골라 주세요') + [아직 몰라요](tertiary).
import 'package:flutter/widgets.dart';

import '../../../platform/haptics.dart';
import '../../../ui/graphics/pins.dart';
import '../../../ui/graphics/route_line.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart' show TripinColors, kClear;
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/icon_btn.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../util/clock.dart';
import '../draft.dart';

/// 칸 높이
const double kDayCellH = 44;

/// 달력 줄 수(높이 고정 — 6줄)
const int kCalendarRows = 6;

const List<String> _week = ['일', '월', '화', '수', '목', '금', '토'];

/// 앞뒤로 넘길 수 있는 달 수(오늘 달 기준 앞 12 · 뒤 24)
const int _kBack = 12, _kAhead = 24;

DateTime? parseDay(String? iso) {
  final m = iso == null ? null : RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  return m == null ? null : DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// 그 달 1일이 놓이는 칸(일요일 0)
int firstWeekdayOf(int year, int month) => DateTime(year, month).weekday % 7;

/// 그 달 날 수
int daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

/// 날짜 d가 그 달 격자에서 놓이는 (줄, 칸)
(int row, int col) cellOf(DateTime d) {
  final i = firstWeekdayOf(d.year, d.month) + d.day - 1;
  return (i ~/ 7, i % 7);
}

class DateStep extends StatefulWidget {
  const DateStep({super.key, required this.start, required this.end, required this.onChanged, required this.onSkip, this.today});

  final String? start;
  final String? end;
  final void Function(String? start, String? end) onChanged;
  final VoidCallback onSkip;
  final DateTime? today;

  @override
  State<DateStep> createState() => _DateStepState();
}

class _DateStepState extends State<DateStep> {
  late final DateTime _today = _midnight(widget.today ?? AppClock.now());
  late final DateTime _base = DateTime(_today.year, _today.month - _kBack);
  late int _page = _pageOf(parseDay(widget.start) ?? _today);
  late final PageController _pages = PageController(initialPage: _page);

  /// 방금 고른 날(그 칸에서 핀이 떨어짐) · 방금 오는 날을 골랐는지(루트 그리기)
  String? _justPicked;
  bool _drawRoute = false;

  static DateTime _midnight(DateTime d) => DateTime(d.year, d.month, d.day);

  int _pageOf(DateTime d) => ((d.year - _base.year) * 12 + d.month - _base.month).clamp(0, _kBack + _kAhead);

  DateTime _monthOf(int page) => DateTime(_base.year, _base.month + page);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _pick(DateTime d) {
    final iso = isoDay(d);
    final r = pickDay(widget.start, widget.end, iso);
    Haptics.selection();
    setState(() {
      _justPicked = iso;
      _drawRoute = r.end != null;
    });
    widget.onChanged(r.start, r.end);
  }

  void _go(int delta) {
    final next = (_page + delta).clamp(0, _kBack + _kAhead);
    if (next == _page) return;
    if (reduceMotion(context)) {
      _pages.jumpToPage(next);
    } else {
      _pages.animateToPage(next, duration: Dur.base, curve: Ease.out);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final month = _monthOf(_page);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: T.tap,
          child: Row(
            children: [
              TIconButton(TI.back, label: '이전 달', onPressed: _page > 0 ? () => _go(-1) : null),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text('${month.year}년 ${month.month}월', textAlign: TextAlign.center, style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1)),
                ),
              ),
              TIconButton(TI.chevronRight, label: '다음 달', onPressed: _page < _kBack + _kAhead ? () => _go(1) : null),
            ],
          ),
        ),
        const SizedBox(height: T.s1),
        ExcludeSemantics(
          child: SizedBox(
            height: 20,
            child: Row(
              children: [
                for (final w in _week) Expanded(child: Text(w, textAlign: TextAlign.center, style: t.caption.copyWith(color: c.text2))),
              ],
            ),
          ),
        ),
        SizedBox(
          height: kDayCellH * kCalendarRows,
          child: PageView.builder(
            controller: _pages,
            itemCount: _kBack + _kAhead + 1,
            onPageChanged: (p) => setState(() => _page = p),
            itemBuilder: (context, p) {
              final m = _monthOf(p);
              return MonthGrid(
                year: m.year,
                month: m.month,
                start: parseDay(widget.start),
                end: parseDay(widget.end),
                today: _today,
                justPicked: _justPicked,
                drawRoute: _drawRoute,
                onPick: _pick,
              );
            },
          ),
        ),
        const SizedBox(height: T.s2),
        SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    datesSummary(widget.start, widget.end),
                    style: TripinText.tabular(t.body2Strong.copyWith(color: widget.end != null ? c.text1 : c.text2)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              TButton('아직 몰라요', size: TButtonSize.s, tone: TButtonTone.tertiary, onPressed: widget.onSkip),
            ],
          ),
        ),
      ],
    );
  }
}

/// 한 달 격자(6줄 × 7칸) + 사이 띠 + 루트 점선
class MonthGrid extends StatefulWidget {
  const MonthGrid({
    super.key,
    required this.year,
    required this.month,
    required this.start,
    required this.end,
    required this.today,
    required this.onPick,
    this.justPicked,
    this.drawRoute = false,
  });

  final int year, month;
  final DateTime? start, end, today;
  final ValueChanged<DateTime> onPick;
  final String? justPicked;
  final bool drawRoute;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> with SingleTickerProviderStateMixin {
  late final AnimationController _route;

  @override
  void initState() {
    super.initState();
    _route = AnimationController(vsync: this, duration: Dur.draw, value: 1);
  }

  @override
  void didUpdateWidget(MonthGrid old) {
    super.didUpdateWidget(old);
    final endChanged = old.end != widget.end || old.start != widget.start;
    if (endChanged && widget.drawRoute && widget.end != null) {
      if (reduceMotion(context)) {
        _route.value = 1;
      } else {
        _route.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _route.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final y = widget.year, m = widget.month;
    final first = firstWeekdayOf(y, m);
    final days = daysIn(y, m);
    final s = widget.start, e = widget.end;
    return LayoutBuilder(
      builder: (context, box) {
        final cw = box.maxWidth / 7;
        Offset center(DateTime d) {
          final (r, col) = cellOf(d);
          return Offset(cw * col + cw / 2, kDayCellH * r + kDayCellH / 2);
        }

        // 이 달 안에서 보이는 구간(가는 날 ~ 오는 날)
        final monthStart = DateTime(y, m);
        final monthEnd = DateTime(y, m, days);
        DateTime? a, b;
        if (s != null && e != null && !e.isBefore(s)) {
          a = s.isBefore(monthStart) ? monthStart : s;
          b = e.isAfter(monthEnd) ? monthEnd : e;
          if (b.isBefore(a)) a = b = null;
        }
        final route = <Offset>[];
        if (a != null && b != null && b.isAfter(a)) {
          // 가는 날 → (줄 끝 → 다음 줄 처음) … → 오는 날: 꺾은 경로
          var d = a;
          route.add(center(d));
          while (d.isBefore(b)) {
            final (r0, _) = cellOf(d);
            final rowEnd = DateTime(y, m, d.day + (6 - cellOf(d).$2));
            final stop = rowEnd.isBefore(b) ? rowEnd : b;
            if (stop != d) route.add(center(stop));
            if (!stop.isBefore(b)) break;
            final next = stop.add(const Duration(days: 1));
            final (r1, _) = cellOf(next);
            if (r1 != r0) route.add(center(next));
            d = next;
          }
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // 사이 띠
            if (a != null && b != null)
              Positioned.fill(
                child: CustomPaint(painter: _BandPainter(a: center(a), b: center(b), cw: cw, color: c.accentSoft, startCap: a == s, endCap: b == e)),
              ),
            // 루트 점선(오는 날을 고른 순간 그려짐)
            if (route.length >= 2)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _route,
                    builder: (context, _) => CustomPaint(
                      painter: RoutePainter(points: route, color: c.accent, curve: 0, width: 2.5, progress: Ease.inOut.transform(_route.value)),
                    ),
                  ),
                ),
              ),
            // 날짜 칸
            for (var i = 0; i < days; i++)
              Builder(builder: (context) {
                final d = DateTime(y, m, i + 1);
                final idx = first + i;
                final r = idx ~/ 7, col = idx % 7;
                final isStart = s != null && d == s;
                final isEnd = e != null && d == e;
                final picked = isStart || isEnd;
                final between = s != null && e != null && d.isAfter(s) && d.isBefore(e);
                final past = widget.today != null && d.isBefore(widget.today!);
                final today = widget.today != null && d == widget.today;
                final fg = picked ? c.onInk : (past ? c.text3 : c.text1);
                final iso = isoDay(d);
                return Positioned(
                  left: cw * col,
                  top: kDayCellH * r,
                  width: cw,
                  height: kDayCellH,
                  child: Semantics(
                    button: true,
                    selected: picked,
                    label: '$m월 ${i + 1}일${isStart ? ', 가는 날' : ''}${isEnd ? ', 오는 날' : ''}',
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: () => widget.onPick(d),
                      scale: 0.92,
                      button: false,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          if (picked) Container(width: 36, height: 36, decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle)),
                          // 사이 날짜 글자 뒤에 띠와 같은 색 바탕 — 루트 점선이 숫자를 긋지 않게(숫자 사이로만 보임)
                          DecoratedBox(
                            decoration: BoxDecoration(color: between ? c.accentSoft : kClear, borderRadius: BorderRadius.circular(6)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: Text(
                                '${i + 1}',
                                style: TripinText.tabular((today || picked ? t.body2Strong : t.body2).copyWith(color: fg)),
                              ),
                            ),
                          ),
                          if (picked)
                            Positioned(
                              top: -14,
                              child: PinDrop(
                                key: ValueKey('pin-$iso-${widget.justPicked == iso}'),
                                size: 16,
                                play: widget.justPicked == iso,
                                ripple: false,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}

/// 가는 날 ~ 오는 날 사이 띠(accentSoft, 높이 36): 같은 줄이면 가운데끼리, 줄이 바뀌면 줄 끝까지·줄 처음부터
class _BandPainter extends CustomPainter {
  _BandPainter({required this.a, required this.b, required this.cw, required this.color, required this.startCap, required this.endCap});
  final Offset a, b;
  final double cw;
  final Color color;
  final bool startCap, endCap;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    const h = 36.0;
    final rowA = (a.dy / kDayCellH).floor(), rowB = (b.dy / kDayCellH).floor();
    for (var r = rowA; r <= rowB; r++) {
      final cy = kDayCellH * r + kDayCellH / 2;
      final left = r == rowA ? (startCap ? a.dx : a.dx - cw / 2) : 0.0;
      final right = r == rowB ? (endCap ? b.dx : b.dx + cw / 2) : size.width;
      if (right <= left) continue;
      final rect = Rect.fromLTRB(left, cy - h / 2, right, cy + h / 2);
      canvas.drawRect(rect, p);
    }
  }

  @override
  bool shouldRepaint(_BandPainter old) => old.a != a || old.b != b || old.cw != cw || old.color != color;
}
