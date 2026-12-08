// 여행 상세 탭 3개·여행 시트(W4)가 함께 쓰는 작은 부품·도우미.
// - 번쩍임(바뀐 곳 accentSoft 600ms 한 번), 행 펼침(250ms)·접힘(150ms), 외부 앱 열기(길찾기·지도 앱), 문구 도우미(웹 plan-tab·check-tab 그대로).
// 공용(F) 부품으로 올릴 후보는 보고서에 적는다 — 여기서는 W4 화면만 쓴다.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../platform/launcher.dart';
import '../../../data/models/models.dart';
import '../../../ui/graphics/pins.dart' show PinKind;
import '../../../ui/map/map_point.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';

// ---------------------------------------------------------------------------
// 외부 앱
// ---------------------------------------------------------------------------

/// 지도 앱·길찾기 주소를 밖에서 연다(웹 lib/share.ts openExternal). 못 열면 토스트 '지도를 열지 못했어요'(§1.5) — 공용 launcher(I 통합).
Future<void> openMapUrl(String url) => openDirections(url);

// ---------------------------------------------------------------------------
// 문구(웹 그대로)
// ---------------------------------------------------------------------------

int _toMin(String hhmm) {
  final p = hhmm.split(':');
  final h = p.isNotEmpty ? int.tryParse(p[0]) ?? 0 : 0;
  final m = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  return h * 60 + m;
}

String _km(double v) {
  // 웹 `${s.distanceKm}km` — JS 숫자 글자(정수면 소수점 없음)
  if (v == v.roundToDouble()) return '${v.round()}';
  return '$v';
}

/// '걸어서 3분 · 0.2km' | '대중교통 17분 · 2.1km'(거리 0이면 거리 생략) — 웹 plan-tab travelText
String travelText(PlanStop s) {
  final mode = s.mode == 'transit' ? '대중교통' : '걸어서';
  final km = s.distanceKm > 0 ? ' · ${_km(s.distanceKm)}km' : '';
  return '$mode ${s.travelMin}분$km';
}

/// 앞 정류장을 떠나 다음 정류장에 닿기까지 45분 이상 비면 '자유 시간 4시간 45분' — 웹 plan-tab freeTimeText
String? freeTimeText(PlanStop? prev, PlanStop s) {
  if (prev == null) return null;
  final gap = _toMin(s.arrive) - _toMin(prev.leave) - s.travelMin;
  if (gap < 45) return null;
  final h = gap ~/ 60;
  final m = gap % 60;
  return '자유 시간 ${[if (h > 0) '$h시간', if (m > 0) '$m분'].join(' ')}';
}

/// 이동 줄 글자(첫 정류장 앞은 출발점이 있을 때만) — 웹 DayStops leg
String? legText(Plan plan, int index, PlanStop s) {
  final start = plan.start;
  final startText = index == 0 && start != null ? (start.exact ? '숙소에서 출발' : '시내 중심에서 출발') : null;
  final show = index > 0 || start != null;
  if (!show) return null;
  return [?startText, travelText(s)].join(' · ');
}

/// 이동 약 km 글자(웹 plan-total `이동 약 ${day.totalKm}km`)
String totalKmText(PlanDay d) => d.stops.isEmpty ? '' : '이동 약 ${_km(d.totalKm)}km';

/// 도장 아래 날짜: 출발 날짜 '2027.01.15'(날짜 미정이면 없음) — 웹 check-tab stampDate
String? checkStampDate(String? iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso ?? '');
  return m == null ? null : '${m[1]}.${m[2]}.${m[3]}';
}

/// 여행 장소 → 릴스 지도 점(id = tripPlaceId, 좌표 없으면 null)
MapPoint? tripPoint(TripPlace p) {
  final pl = p.save.place;
  if (pl.lat == null || pl.lng == null) return null;
  return MapPoint(
    id: p.tripPlaceId,
    lat: pl.lat!,
    lng: pl.lng!,
    kind: PinKind.reel,
    category: pl.category,
    photo: p.save.frames.isEmpty ? null : p.save.frames.first,
    title: p.save.title,
  );
}

/// 숙소 핀 id(정류장 id = tripPlaceId는 언제나 양수라 겹치지 않음 — 웹 STAY_PIN_ID)
const int kStayPinId = -1;

/// 그날 지도의 점: 숙소 핀(정확할 때) + 번호 핀 — 웹 dayPoints
List<MapPoint> dayPoints(Plan plan, PlanDay day, String? lodging) {
  if (day.stops.isEmpty) return const [];
  final start = plan.start;
  return [
    if (start != null && start.exact)
      MapPoint(id: kStayPinId, lat: start.lat, lng: start.lng, kind: PinKind.stay, title: (lodging ?? '').isEmpty ? '숙소' : lodging!),
    for (var i = 0; i < day.stops.length; i++)
      MapPoint(
        id: day.stops[i].id,
        lat: day.stops[i].lat,
        lng: day.stops[i].lng,
        kind: PinKind.number,
        num: i + 1,
        title: day.stops[i].name,
      ),
  ];
}

/// 그날 경로(출발점 포함). 정류장이 없으면 null — 웹 dayRoute
List<LatLngLite>? dayRoute(Plan plan, PlanDay day) {
  if (day.stops.isEmpty) return null;
  final start = plan.start;
  return [
    if (start != null) LatLngLite(start.lat, start.lng),
    for (final s in day.stops) LatLngLite(s.lat, s.lng),
  ];
}

// ---------------------------------------------------------------------------
// 번쩍임 · 펼침 · 접힘
// ---------------------------------------------------------------------------

/// 바뀐 곳 번쩍(accentSoft 600ms 한 번). seq가 바뀔 때마다(0 제외) 한 번. 색 알파만 움직인다(움직임 줄이기에서도 색 바뀜은 그대로).
class FlashBox extends StatefulWidget {
  const FlashBox({super.key, required this.seq, required this.child, this.radius = 0});

  final int seq;
  final Widget child;
  final double radius;

  @override
  State<FlashBox> createState() => _FlashBoxState();
}

class _FlashBoxState extends State<FlashBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Dur.flash, value: 1);

  @override
  void initState() {
    super.initState();
    if (widget.seq > 0) _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(FlashBox old) {
    super.didUpdateWidget(old);
    if (widget.seq != old.seq && widget.seq > 0) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final v = _c.value >= 1 ? 0.0 : (1 - Ease.out.transform(_c.value));
                if (v <= 0) return const SizedBox.shrink();
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.accentSoft.withValues(alpha: c.accentSoft.a * v),
                    borderRadius: BorderRadius.circular(widget.radius),
                  ),
                );
              },
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// 행의 들고 남: grow면 0 → 제 높이(250ms) 뒤 번쩍(onGrown), leaving이면 제 높이 → 0(150ms). 움직임 줄이기면 바로.
class RowPresence extends StatefulWidget {
  const RowPresence({super.key, required this.child, this.grow = false, this.leaving = false, this.onGrown});

  final Widget child;
  final bool grow;
  final bool leaving;
  final VoidCallback? onGrown;

  @override
  State<RowPresence> createState() => _RowPresenceState();
}

class _RowPresenceState extends State<RowPresence> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: widget.grow ? 0 : 1);
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = reduceMotion(context);
  }

  @override
  void initState() {
    super.initState();
    if (widget.grow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_reduce) {
          _c.value = 1;
          widget.onGrown?.call();
          return;
        }
        _c.animateTo(1, duration: Dur.base, curve: Ease.out).whenCompleteOrCancel(() {
          if (mounted) widget.onGrown?.call();
        });
      });
    }
    if (widget.leaving) _leave();
  }

  @override
  void didUpdateWidget(RowPresence old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) _leave();
    if (!widget.leaving && old.leaving) _c.value = 1;
  }

  void _leave() {
    if (_reduce) {
      _c.value = 0;
      return;
    }
    unawaited(_c.animateTo(0, duration: Dur.fast, curve: Ease.out));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
        sizeFactor: _c,
        axisAlignment: -1,
        child: FadeTransition(opacity: _c, child: IgnorePointer(ignoring: widget.leaving, child: widget.child)),
      );
}

/// 행 사이 1pt 선(옆 20)
class RowLine extends StatelessWidget {
  const RowLine({super.key, this.inset = T.gutter});
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: SizedBox(height: 1, child: ColoredBox(color: TripinColors.of(context).line)),
      );
}

/// 위젯의 화면 전역 사각(없으면 null)
Rect? globalRectOf(BuildContext? context) {
  final box = context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
