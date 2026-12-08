// R3 여행 지도(명세 §7 R3, W4): 지금 가지에 coveredCupertinoRoute(알약 숨김)로 쌓이는 전체 화면 상호작용 지도.
// - 위 바 56(불투명): ← + 제목('{여행 이름} 지도' 또는 '{d}일차 동선') + 부제 caption(날짜). 오프라인 띠는 바 아래.
// - 전체 모드 = 릴스 핀(들어올 때 차례로 떨어짐) / 그날 모드 = 숙소 + 번호 핀 + 경로(들어올 때 playRoute).
// - 핀 누름 → 바닥 위 미리보기 카드(raised 반경 20, 높이 96, 옆 16, 아래 끝 = 아래 안전 영역 + 80) → 누르면 그 장소부터 몰입 보기.
//   지도 아래 조작 요소가 [닫기] 줄 위로 올라간 기기(SE 375 등)에서는 카드 아래 끝 = 조작 요소 위 + 8(가려지지 않게, 기기마다 고정).
// - 빈 지도 한 번 누름 → 고른 핀을 풀고 미리보기 카드를 닫음.
// - 바닥 가운데 [닫기] 알약(120×48, raised + shadow2, 아래 안전 영역 + 16) — 엄지 자리 닫기(G20).
//   같은 줄 왼쪽에 '© OpenStreetMap', 오른쪽에 [전체 보기](PaperMap 조작 요소, chromeInsets로 닫기 알약 줄에 맞춤).
//   [닫기] 사각을 chromeAvoid로 넘겨 두 요소가 [닫기]와 겹치지 않게 한다: 옆 남는 폭(틈 8)에 맞춰 글자만 줄이고(12pt까지),
//   그래도 안 들어가면 [닫기] 줄 위로 올린다(map_chrome.dart). 390 폭은 저작권 글자가 조금 줄고, SE 375 폭은 저작권 표기가 [닫기] 위로 올라감.
// - 왼쪽 가장자리 20은 iOS 뒤로 가기(CupertinoPageRoute 띠 — 그 띠에서 시작한 가로 끌기만 뒤로 가기가 먼저 받음, iOS 표준).
//   띠 밖에서 시작한 끌기와 띠 안에서 시작한 세로 끌기·핀치는 지도가 받는다(test/widget/map_r3_test.dart 'R3 가장자리'가 잰다).
// - 상태(불러오는 중·실패·핀 0개·오프라인)는 PaperMap 부품 안(§6.3).
// openTripMapFrom: 몰입 보기 [지도]의 SM2(사진이 원으로 접혀 핀이 되어 지도 그 자리로 날아가 꽂힘).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/route_watch.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/fly_pin.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/map/paper_map.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart' show ReelFlight;
import '../../ui/reel/reel_thumb.dart';
import '../../ui/routes/covered_scope.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/icon_btn.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/pressable.dart';
import '../../util/clock.dart';
import '../../util/format.dart';
import 'tabs/common_parts.dart';
import 'trip_contexts.dart' show sortTripPlaceIds;
import 'trip_viewer.dart';

/// T2와 같은 문구(웹 map.tsx)
const kTripMapEmptyLabel = '장소를 찾으면 여기에 핀이 꽂혀요';

/// 바닥 [닫기] 알약 크기
const _kCloseSize = Size(120, 48);

/// 미리보기 카드 아래 끝(아래 안전 영역에서)
const double _kCardBottom = 80;

/// R3를 지금 가지 Navigator에 쌓는다. controller를 주면 화면이 그 컨트롤러로 지도를 그린다(SM2가 pinPoint를 잼).
Future<void> pushTripMap(BuildContext context, int tripId, {int? dayIndex, int? focusTpId, PaperMapController? controller, bool dropFocus = false}) =>
    Navigator.of(context).push<void>(
      coveredCupertinoRoute<void>(
        (_) => TripMapScreen(tripId: tripId, dayIndex: dayIndex, focusTpId: focusTpId, controller: controller, dropFocus: dropFocus),
        hidesChrome: true,
      ),
    );

/// SM2(trip·route 맥락의 [지도]): 사진 사각이 가운데로 접혀 지름 56 원(250ms Ease.inOut) → 그 순간 R3 push(그 핀은 비행이 끝날 때까지 숨김)
/// → 핀이 호를 그리며 지도의 그 좌표로(매 프레임 pinPoint로 다시 잼) → 닿으면 drop(찌그러짐 + 물결).
/// 중단(뒤로·다른 비행·좌표를 못 잡음)되면 그 핀 drop으로 점프. 줄이기·비행 호스트 없음 → 지도로 바로, 그 핀에 물결만.
Future<void> openTripMapFrom(
  BuildContext context,
  int tripId, {
  int? dayIndex,
  required int focusTpId,
  Rect? photoRect,
  Save? save,
}) async {
  final ctl = PaperMapController();
  final host = FlightHost.current;
  if (photoRect == null || save == null || host == null || reduceMotion(context)) {
    return pushTripMap(context, tripId, dayIndex: dayIndex, focusTpId: focusTpId, controller: ctl, dropFocus: true);
  }
  final nav = Navigator.of(context);
  final circle = Rect.fromCenter(center: photoRect.center, width: 56, height: 56);
  final hostBox = host.context.findRenderObject();
  Rect toHost(Rect r) {
    if (hostBox is! RenderBox || !hostBox.attached) return r;
    return hostBox.globalToLocal(r.topLeft) & r.size;
  }

  final from = toHost(photoRect), to = toHost(circle);
  var jumped = false;
  // 1) 접힘 250ms(첫 프레임 사진·포스터 유지)
  await host.launch(
    Flight(
      kind: 'card',
      duration: Dur.base,
      onJump: () => jumped = true,
      builder: (context, t) {
        final q = Ease.inOut.transform(t);
        final r = Rect.lerp(from, to, q)!;
        final radius = T.rReel + (28 - T.rReel) * q;
        return Positioned.fromRect(rect: r, child: ReelFlight(save: save, radius: radius));
      },
    ),
  );
  if (jumped || !nav.mounted) return;
  // 2) 같은 때 화면이 지도로(그 핀 hold) — 라우트가 바뀌어도 이 비행은 이어 간다
  RouteWatch.keepFlights();
  final pushed = nav.push<void>(
    coveredCupertinoRoute<void>(
      (_) => TripMapScreen(tripId: tripId, dayIndex: dayIndex, focusTpId: focusTpId, controller: ctl),
      hidesChrome: true,
    ),
  );
  final started = AppClock.now();
  final cat = save.place.category;
  unawaited(
    flyPin(
      context.mounted ? context : nav.context,
      from: circle,
      // 지도가 그려지기 전 잠깐은 원 자리에 머문다(400ms 안에 못 잡으면 점프)
      to: () => ctl.pinPoint(focusTpId) ?? (AppClock.within(started, const Duration(milliseconds: 400)) ? circle.center : null),
      pin: PinGlyph(kind: PinKind.category, category: cat, tone: PinTone.category, size: 40),
      pinSize: pinBoxSize(PinKind.category, 40),
      pinTip: pinAnchor(PinKind.category, 40),
      holdPinId: focusTpId,
      onLand: () => ctl.drop(focusTpId),
    ),
  );
  return pushed;
}

class TripMapScreen extends ConsumerStatefulWidget {
  const TripMapScreen({super.key, required this.tripId, this.dayIndex, this.focusTpId, this.controller, this.dropFocus = false});

  final int tripId;

  /// 그날 모드(없으면 전체 모드)
  final int? dayIndex;

  /// 들어올 때 이 장소(tripPlaceId)에 맞춤(확대 15)
  final int? focusTpId;
  final PaperMapController? controller;

  /// 맞춘 뒤 그 핀에 물결(SM2 줄이기)
  final bool dropFocus;

  @override
  ConsumerState<TripMapScreen> createState() => _TripMapScreenState();
}

class _TripMapScreenState extends ConsumerState<TripMapScreen> {
  late final PaperMapController _map = widget.controller ?? PaperMapController();
  int? _sel;
  bool _played = false;

  /// 지도 아래 조작 요소(저작권 표기·[전체 보기])가 지도 아래 끝에서 차지하는 높이(PaperMap.onChromeExtent)
  double _chrome = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterFirst());
  }

  Future<void> _afterFirst() async {
    if (!mounted) return;
    final focus = widget.focusTpId;
    if (focus != null) {
      // 지도가 준비될 때까지(첫 배치) 한두 프레임
      for (var i = 0; i < 6 && _map.zoom == null && mounted; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted) return;
      _map.focus(focus, zoom: 15);
      if (widget.dropFocus) _map.drop(focus);
    } else if (widget.dayIndex != null && !_played) {
      _played = true;
      for (var i = 0; i < 6 && _map.zoom == null && mounted; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      if (mounted) unawaited(_map.playRoute());
    }
  }

  void _select(int id) {
    if (id < 0) return; // 숙소 핀
    setState(() => _sel = _sel == id ? null : id);
    _map.select(_sel);
  }

  /// 빈 지도 누름: 고른 핀·미리보기 카드를 닫는다
  void _clear() {
    if (_sel == null) return;
    setState(() => _sel = null);
    _map.select(null);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final d = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final plan = widget.dayIndex == null ? null : ref.watch(cachedProvider(ResKey.plan(widget.tripId))).data as Plan?;
    final day = plan != null && widget.dayIndex! >= 0 && widget.dayIndex! < plan.days.length ? plan.days[widget.dayIndex!] : null;
    final places = d?.places ?? const <TripPlace>[];

    final String title;
    final String? sub;
    final List<MapPoint> points;
    List<LatLngLite>? route;
    if (widget.dayIndex == null) {
      title = d == null ? '' : '${d.trip.title} 지도';
      final range = d == null ? '' : dateRange(d.trip.startDate, d.trip.endDate);
      sub = range.isEmpty ? null : range;
      points = [for (final p in places) ?tripPoint(p)];
    } else {
      title = '${widget.dayIndex! + 1}일차 동선';
      sub = day?.date == null ? null : fmtDate(day!.date);
      points = day == null || plan == null ? const [] : dayPoints(plan, day, d?.trip.lodging);
      route = day == null || plan == null ? null : dayRoute(plan, day);
    }

    TripPlace? selected;
    for (final p in places) {
      if (p.tripPlaceId == _sel) selected = p;
    }
    final top = mq.padding.top + T.topBar + OfflineBand.inset(context);

    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: top,
            bottom: 0,
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.biggest;
                // [닫기] 알약 사각(지도 상자 좌표 — 지도 아래 끝 = 화면 아래 끝)
                final close = Rect.fromLTWH(
                  (size.width - _kCloseSize.width) / 2,
                  size.height - mq.padding.bottom - T.s4 - _kCloseSize.height,
                  _kCloseSize.width,
                  _kCloseSize.height,
                );
                return PaperMap(
                  key: ValueKey('trip-map-${widget.dayIndex}'),
                  points: points,
                  route: route,
                  controller: _map,
                  onPinTap: _select,
                  onMapTap: _clear,
                  dropOnFirstShow: widget.dayIndex == null && widget.focusTpId == null,
                  emptyLabel: kTripMapEmptyLabel,
                  padding: EdgeInsets.fromLTRB(48, 48, 48, 48 + mq.padding.bottom + 64),
                  // 조작 요소(저작권 표기·[전체 보기] 36)를 바닥 [닫기] 알약 줄(아래 안전 영역 + 16, 높이 48)의 가운데에 맞춘다:
                  // 요소 아래 끝 = 여백 + 8 = 안전 영역 + 22 → [전체 보기] 가운데 = 안전 영역 + 40 = [닫기] 가운데
                  chromeInsets: EdgeInsets.fromLTRB(T.s2, 0, T.s2, mq.padding.bottom + 14),
                  chromeAvoid: [close],
                  onChromeExtent: (v) {
                    if (mounted && v != _chrome) setState(() => _chrome = v);
                  },
                );
              },
            ),
          ),
          // 미리보기 카드(지도 아래 조작 요소가 [닫기] 위로 올라간 기기에서는 그 위 8)
          if (selected != null)
            Positioned(
              left: T.s4,
              right: T.s4,
              bottom: math.max(mq.padding.bottom + _kCardBottom, _chrome + T.s2),
              child: _PreviewCard(
                place: selected,
                onTap: () {
                  final order = sortTripPlaceIds(places);
                  unawaited(openTripViewer(context, widget.tripId, orderTpIds: order, initialIndex: order.indexOf(selected!.tripPlaceId)));
                },
              ),
            ),
          // 바닥 [닫기]
          Positioned(
            left: 0,
            right: 0,
            bottom: mq.padding.bottom + T.s4,
            child: Center(
              child: Pressable(
                onTap: () => unawaited(Navigator.of(context).maybePop()),
                semanticsLabel: '닫기',
                child: Container(
                  width: _kCloseSize.width,
                  height: _kCloseSize.height,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(_kCloseSize.height / 2), boxShadow: c.shadow2, border: c.outline),
                  child: ExcludeSemantics(child: Text('닫기', style: t.body2Strong.copyWith(color: c.text1))),
                ),
              ),
            ),
          ),
          // 위 바(불투명) + 오프라인 띠
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _MapTopBar(title: title, sub: sub),
          ),
        ],
      ),
    );
  }
}

class _MapTopBar extends StatelessWidget {
  const _MapTopBar({required this.title, this.sub});
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final top = MediaQuery.paddingOf(context).top;
    // 바 높이 56 고정: 글자를 크게(1.3 넘게) 쓰면 부제를 숨기고 제목만(접근 이름에는 남김)
    final big = MediaQuery.textScalerOf(context).scale(10) > 13;
    final showSub = sub != null && !big;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          height: top + T.topBar,
          padding: EdgeInsets.only(top: top, left: 6, right: 6),
          color: c.bg,
          child: NavigationToolbar(
            leading: TIconButton(TI.back, label: '뒤로', onPressed: () => unawaited(Navigator.maybePop(context))),
            middle: Semantics(
              header: true,
              label: sub == null ? title : '$title, $sub',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (showSub)
                    Text(sub!, style: TripinText.tabular(t.caption.copyWith(color: c.text2)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            trailing: const SizedBox(width: T.tap),
            middleSpacing: 8,
          ),
        ),
        Positioned(left: 0, right: 0, top: top + T.topBar, child: const OfflineBand()),
      ],
    );
  }
}

/// 핀을 누르면 바닥 위에 뜨는 카드(raised 반경 20, 높이 96): ReelThumb m + 제목 body1 + 메타 caption
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.place, required this.onTap});
  final TripPlace place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      semanticsLabel: place.save.title,
      child: Container(
        constraints: const BoxConstraints(minHeight: 96),
        padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: 5),
        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rXl), boxShadow: c.shadow2, border: c.outline),
        child: Row(
          children: [
            ReelThumb(save: place.save, size: ThumbSize.m),
            const SizedBox(width: T.s3),
            Expanded(
              child: ExcludeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(place.save.title, style: t.body1.copyWith(fontWeight: FontWeight.w600, color: c.text1), maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(cardMeta(place.save), style: TripinText.ja(t.caption.copyWith(color: c.text2)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ),
            const SizedBox(width: T.s2),
            TripinIcon(TI.chevronRight, size: 20, color: c.text3),
          ],
        ),
      ),
    );
  }
}
