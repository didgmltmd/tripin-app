// T2 장소 · 지도 보기(명세 §7 T2, W2). 지도가 상태 표시줄 밑까지, 그 위에 떠 있는 것:
//  칩 줄 52(머리 줄 바로 아래, 칩마다 raised + shadow1 — '지도에 없는 곳' 칩은 없음) · 상태 알약 줄 40(있을 때만, 지도가 밀리지 않음)
//  · 캐러셀(ReelCard s 104×185, 왼쪽 20 맞춤 스냅, 사이 10, 아래 끝 = 알약 위 − 12).
// - 핀 누름: 캐러셀이 그 카드로 굴러옴 + 그 핀 고름(selection). 고른 핀 다시 누름: 몰입 보기(핀 원 사각에서 화면 가득).
// - 캐러셀 넘기기: 멈춘 맨 왼쪽 카드의 핀을 고름 + 그 핀이 가려졌거나 화면 밖이면 지도가 그 핀으로 옮김(확대는 사용자가 둔 그대로 — panTo).
// - 빈 지도 한 번 누름: 고른 핀을 풂(캐러셀 테두리도).
// - 지도 위에 뜬 줄(칩·상태 알약·캐러셀)은 MapFloat로 감싼다: 칩·알약·카드 위만 줄이 받고, 사이 틈·옆 여백은 지도가 받는다.
// - 지도 조작 요소(저작권 표기·[전체 보기]·일부 실패 알약)는 칩·알약 줄 아래, 캐러셀 위 띠에 둔다(chromeInsets).
// - 카드 누름 = 몰입 보기(Hero, SM1) · 꾹 = M1 · '지도에 없는 곳 n ›' = 목록 보기 + 그 거르기(SM6 거꾸로).
// - 찾는 중 → 찾음(SM7): 캐러셀에 보이는 카드면 카드에서 핀이 날아와 지도 제자리에 꽂힘, 아니면 그 핀이 떨어짐.
// - 토스트 기준선 = 캐러셀 위 − 8.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/hero_tags.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/fly_pin.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/map/map_float.dart';
import '../../ui/map/paper_map.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/large_title.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';
import 'filters.dart';
import 'places_grid.dart' show PlacesData, PlacesEmpty;

/// 캐러셀 카드 한 칸 폭(104 + 사이 10)
const double kCarouselStep = 104 + 10;

/// 캐러셀 위 끝(화면 전역 y) — 알약 위 − 12 − 185
double carouselTop(BuildContext context) {
  final mq = MediaQuery.of(context);
  return mq.size.height - mq.padding.bottom - T.pillGap - T.tabBar - T.s3 - T.reelS.height;
}

/// 칩 줄 위 끝(머리 줄 아래 + 오프라인 띠)
double mapChipsTop(BuildContext context) => MediaQuery.paddingOf(context).top + LargeTitleScaffold.headerHeight + OfflineBand.inset(context);

/// 왼쪽 맞춤 스냅(한 칸 114) — Springs.page
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics({super.parent});

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) => _SnapPhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => Springs.page;

  double _target(ScrollMetrics p, double v) {
    final tol = toleranceFor(p);
    var page = p.pixels / kCarouselStep;
    if (v < -tol.velocity) {
      page -= 0.5;
    } else if (v > tol.velocity) {
      page += 0.5;
    }
    return (page.roundToDouble() * kCarouselStep).clamp(p.minScrollExtent, p.maxScrollExtent);
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) || (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tol = toleranceFor(position);
    final target = _target(position, velocity);
    if ((target - position.pixels).abs() < tol.distance) return null;
    return ScrollSpringSimulation(spring, position.pixels, target, velocity, tolerance: tol);
  }

  @override
  bool get allowImplicitScrolling => false;
}

class PlacesMapView extends ConsumerStatefulWidget {
  const PlacesMapView({
    super.key,
    required this.data,
    required this.controller,
    required this.chips,
    required this.dropOnFirstShow,
    required this.carouselKeys,
    required this.onOpen,
    required this.onLongPress,
    required this.onListView,
    required this.onOffmap,
    required this.onClearFilter,
    required this.onConnect,
    required this.onRefresh,
  });

  final PlacesData data;
  final PaperMapController controller;

  /// 칩 줄(SM6 중에는 같은 높이 빈 자리)
  final Widget chips;
  final bool dropOnFirstShow;
  final Map<int, GlobalKey> carouselKeys;
  final void Function(Save save, List<Save> order, {Rect? sourceRect}) onOpen;
  final void Function(Save save, Rect rect, List<Save> order) onLongPress;
  final VoidCallback onListView;
  final VoidCallback onOffmap;
  final VoidCallback onClearFilter;
  final VoidCallback onConnect;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<PlacesMapView> createState() => PlacesMapViewState();
}

class PlacesMapViewState extends ConsumerState<PlacesMapView> {
  final ScrollController _carousel = ScrollController();
  int? _current;
  bool _userScroll = false;

  @override
  void dispose() {
    _carousel.dispose();
    super.dispose();
  }

  List<Save> get _located => widget.data.visible.where(hasCoords).toList();

  void _onPin(int id) {
    final located = _located;
    final i = located.indexWhere((s) => s.id == id);
    if (i < 0) return;
    if (_current == id) {
      // 고른 핀 다시 누름 → 몰입 보기(핀 원 사각에서)
      final tip = widget.controller.pinPoint(id);
      final rect = tip == null ? null : Rect.fromCenter(center: tip - const Offset(0, 33), width: 40, height: 40);
      widget.onOpen(located[i], located, sourceRect: rect);
      return;
    }
    Haptics.selection();
    setState(() => _current = id);
    widget.controller.select(id);
    _scrollToIndex(i);
  }

  void _scrollToIndex(int i) {
    if (!_carousel.hasClients) return;
    final to = (i * kCarouselStep).clamp(_carousel.position.minScrollExtent, _carousel.position.maxScrollExtent);
    if (reduceMotion(context)) {
      _carousel.jumpTo(to);
    } else {
      unawaited(_carousel.animateTo(to, duration: const Duration(milliseconds: 320), curve: SpringCurve(Springs.page)));
    }
  }

  /// SM2 뒤: 그 핀을 고른 상태로 캐러셀을 그 카드로(바로)
  void focusCard(int saveId) {
    final i = _located.indexWhere((s) => s.id == saveId);
    if (i < 0) return;
    setState(() => _current = saveId);
    widget.controller.select(saveId);
    if (_carousel.hasClients) _carousel.jumpTo((i * kCarouselStep).clamp(_carousel.position.minScrollExtent, _carousel.position.maxScrollExtent));
  }

  /// SM1(캐러셀): 그 카드가 화면 밖이면 jumpTo
  void ensureVisible(int saveId) {
    final i = _located.indexWhere((s) => s.id == saveId);
    if (i < 0 || !_carousel.hasClients) return;
    final pos = _carousel.position;
    final left = i * kCarouselStep;
    if (left >= pos.pixels - 1 && left + T.reelS.width <= pos.pixels + pos.viewportDimension - T.gutter + 1) return;
    _carousel.jumpTo(left.clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  /// 그 카드 사각(그려져 있을 때만)
  Rect? cardRect(int saveId) {
    final box = widget.carouselKeys[saveId]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  bool _onCarousel(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) _userScroll = true;
    if (n is ScrollEndNotification && _userScroll) {
      _userScroll = false;
      final i = (n.metrics.pixels / kCarouselStep).round();
      final located = _located;
      if (i >= 0 && i < located.length) {
        final id = located[i].id;
        setState(() => _current = id);
        widget.controller.panTo(id);
        widget.controller.select(id);
      }
    }
    return false;
  }

  /// 빈 지도 누름: 고른 핀을 푼다
  void _clearSelection() {
    if (_current == null) return;
    setState(() => _current = null);
    widget.controller.select(null);
  }

  /// SM7: 캐러셀 카드에서 핀이 지도 제자리로
  void _found(Save s, Rect chip) {
    final ctl = widget.controller;
    unawaited(flyPin(
      context,
      from: chip,
      to: () => ctl.pinPoint(s.id),
      pin: PinGlyph(kind: PinKind.category, category: s.place.category, tone: PinTone.category, size: 32),
      pinSize: pinBoxSize(PinKind.category, 32),
      pinTip: pinAnchor(PinKind.category, 32),
      holdPinId: s.id,
      onLand: () => ctl.drop(s.id),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final d = widget.data;
    final chipsTop = mapChipsTop(context);
    final cTop = carouselTop(context);
    final located = _located;
    final points = [for (final s in located) reelPoint(s)!];
    final analyzing = d.places.where((s) => s.place.status == PlaceStatus.analyzing).length;
    final offmap = d.places.where(isOffmap).length;
    final none = d.filter.kind != PlacesFilterKind.all && d.visible.isEmpty;

    if (d.loaded && d.empty) {
      return ColoredBox(
        color: c.bg,
        child: Padding(
          padding: EdgeInsets.only(top: chipsTop, bottom: T.contentBottom(context)),
          child: Center(child: PlacesEmpty(saves: d.saves!, onConnect: widget.onConnect)),
        ),
      );
    }

    Widget map;
    if (!d.loaded) {
      map = ColoredBox(
        color: c.surface,
        child: d.error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                  child: ErrorView(d.error!, retry: widget.onRefresh, inlineTitle: '장소를 불러오지 못했어요'),
                ),
              )
            : Center(child: WaitDots(color: c.text3, semanticsLabel: '지도를 불러오는 중')),
      );
    } else {
      map = PaperMap(
        points: points,
        controller: widget.controller,
        padding: EdgeInsets.fromLTRB(48, chipsTop + 52 + 40 + 16, 48, mq.size.height - cTop + 24),
        // 조작 요소: 칩·알약 줄 아래부터 캐러셀 위 4까지, 옆은 거터(20)에 맞춤(요소 안쪽 여백 8)
        chromeInsets: EdgeInsets.fromLTRB(T.gutter - T.s2, chipsTop + 52 + 40, T.gutter - T.s2, mq.size.height - cTop + T.s1),
        onPinTap: _onPin,
        onMapTap: _clearSelection,
        dropOnFirstShow: widget.dropOnFirstShow,
        emptyLabel: d.visible.isNotEmpty && points.isEmpty ? '장소를 찾으면 여기에 핀이 꽂혀요' : null,
        failExtra: Padding(
          padding: const EdgeInsets.only(top: T.s2),
          child: TTextButton('목록으로 보기', onPressed: widget.onListView, strong: false),
        ),
      );
    }

    final pills = <Widget>[
      if (analyzing > 0)
        _MapPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              WaitDots(color: c.text2, size: 5),
              const SizedBox(width: T.s2),
              Text('릴스 $analyzing개에서 장소를 찾고 있어요', style: TripinText.tabular(t.captionStrong.copyWith(color: c.text1))),
            ],
          ),
        ),
      if (offmap > 0)
        _MapPill(
          onTap: widget.onOffmap,
          semanticsLabel: '지도에 없는 곳 $offmap',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('지도에 없는 곳 $offmap', style: TripinText.tabular(t.captionStrong.copyWith(color: c.text1))),
              TripinIcon(TI.chevronRight, size: 16, color: c.text2),
            ],
          ),
        ),
    ];

    final carousel = located.isEmpty
        ? null
        : NotificationListener<ScrollNotification>(
            onNotification: _onCarousel,
            child: ListView.separated(
              controller: _carousel,
              primary: false,
              scrollDirection: Axis.horizontal,
              physics: const _SnapPhysics(),
              // 오른쪽 여백 = 마지막 카드도 왼쪽 20에 맞출 수 있게(어느 카드든 '고른 카드' 자리로 굴러옴)
              padding: EdgeInsets.only(left: T.gutter, right: mq.size.width - T.gutter - T.reelS.width),
              itemCount: located.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final s = located[i];
                final relocating = ref.watch(relocatingProvider).isRelocating(s.id);
                final selected = _current == s.id;
                return KeyedSubtree(
                  key: widget.carouselKeys.putIfAbsent(s.id, () => GlobalKey(debugLabel: 'car:${s.id}')),
                  child: SizedBox(
                    width: T.reelS.width,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ReelCard(
                          key: ValueKey('car:${s.id}'),
                          save: s,
                          size: ReelSize.s,
                          tripCount: s.tripIds?.length ?? 0, // ReelCard s가 칩 아래로 글씨를 내림(I 통합)
                          relocating: relocating,
                          heroTag: reelHeroTag(HeroScope.places, s.id),
                          onTap: () => widget.onOpen(s, located),
                          onLongPress: (r) => widget.onLongPress(s, r, located),
                          onPlaceFound: (chip) => _found(s, chip),
                        ),
                        if (selected)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(T.rReel),
                                  border: Border.all(color: c.ink, width: 2.5),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );

    return ToastAnchor(
      bottom: mq.size.height - cTop + T.s2,
      child: Stack(
        children: [
          Positioned.fill(child: map),
          Positioned(left: 0, right: 0, top: chipsTop, height: 52, child: MapFloat(child: widget.chips)),
          if (pills.isNotEmpty && d.loaded)
            Positioned(
              left: T.gutter,
              right: T.gutter,
              top: chipsTop + 52,
              height: 40,
              child: MapFloat(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    primary: false,
                    child: Row(children: [for (var i = 0; i < pills.length; i++) ...[if (i > 0) const SizedBox(width: T.s2), pills[i]]]),
                  ),
                ),
              ),
            ),
          if (!d.loaded && d.error == null)
            Positioned(
              left: T.gutter,
              top: cTop,
              width: T.reelS.width,
              height: T.reelS.height,
              child: const SkeletonScope(child: SkBox(h: 185, r: T.rReel)),
            ),
          if (none)
            Positioned(
              left: T.gutter,
              right: T.gutter,
              top: cTop,
              height: T.reelS.height,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(T.s5),
                  decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rLg), boxShadow: c.shadow2, border: c.outline),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('조건에 맞는 장소가 없어요', style: t.body2Strong.copyWith(color: c.text1)),
                      const SizedBox(height: T.s3),
                      TButton('전체 보기', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: widget.onClearFilter),
                    ],
                  ),
                ),
              ),
            ),
          if (carousel != null) Positioned(left: 0, right: 0, top: cTop, height: T.reelS.height, child: MapFloat(child: carousel)),
          Positioned(left: 0, right: 0, top: chipsTop - OfflineBand.inset(context), child: const OfflineBand()),
        ],
      ),
    );
  }
}

class _MapPill extends StatelessWidget {
  const _MapPill({required this.child, this.onTap, this.semanticsLabel});
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final body = Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: T.s3),
      decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(16), boxShadow: c.shadow1, border: c.outline),
      child: Center(widthFactor: 1, child: child),
    );
    if (onTap == null) return Semantics(container: true, child: body);
    return Pressable(onTap: onTap, semanticsLabel: semanticsLabel, child: ExcludeSemantics(child: body));
  }
}
