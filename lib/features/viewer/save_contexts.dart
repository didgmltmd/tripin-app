// 몰입 보기 저장 맥락 3종(명세 §7 V1 맥락 표 — W2): save(장소 탭·T3 안 담은 곳) · notPlace(장소 없는 릴스) · readonly(F3 임시 보관함).
// 화면(넘기기·덮개·레일·Hero)은 viewer_screen.dart, 여행 맥락 3종은 W4(trip_contexts.dart).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/hero_tags.dart';
import '../../copy/soon.dart' show SoonId;
import '../../data/models/models.dart';
import '../../data/poll/poll_scope.dart' show PollEvery;
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/count_roll.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/toast.dart';
import '../place/open_link.dart';
import '../place/open_place_face.dart';
import '../place/place_bottom_bar.dart';
import '../place/place_sheets.dart';
import '../places/filters.dart';
import '../places/places_bridge.dart';
import 'player_sheet.dart';
import 'viewer_context.dart';
import 'viewer_end_card.dart';

/// 열 때 정한 순서를 지키며 최신 데이터로 채운다(캐시에서 사라진 것은 마지막 값을 그대로).
List<ViewerItem> _orderedSaves(WidgetRef ref, List<int> order, Map<int, Save> last) {
  final saves = ref.watch(cachedSavesProvider) ?? const <Save>[];
  final byId = {for (final s in saves) s.id: s};
  final out = <ViewerItem>[];
  for (final id in order) {
    final s = byId[id] ?? last[id];
    if (s == null) continue;
    last[id] = s;
    out.add(ViewerItem(save: s));
  }
  return out;
}

String _label(String name, int index, int total) {
  final i = total == 0 ? 0 : (index + 1).clamp(1, total);
  return '$name · $i / $total';
}

/// 원본 릴스(플레이어 시트) 레일 칸 — 주소가 둘 다 없으면 흐림 + 토스트
RailAction originalRail(BuildContext c, ViewerItem item) {
  final s = item.save;
  final has = (s.embedUrl ?? '').isNotEmpty || (s.reelUrl ?? '').isNotEmpty;
  return RailAction(
    icon: TI.play,
    label: '원본',
    semanticsLabel: '원본 릴스 재생',
    dimmed: !has,
    onTap: () {
      if (!has) {
        toast('원본 릴스 주소가 없어요');
        return;
      }
      showPlayerSheet(c, s);
    },
  );
}

/// 장소 정보 레일 칸 → V2
RailAction infoRail(BuildContext c, ViewerContext ctx, ViewerItem item) => RailAction(
      icon: TI.info,
      label: '정보',
      semanticsLabel: '장소 정보',
      onTap: () => openPlaceFace(c, ctx, item),
    );

/// ⋯ 레일 칸 → PillMenu
RailAction moreRail(BuildContext c, ViewerContext ctx, ViewerItem item) => RailAction(
      icon: TI.more,
      label: '더보기',
      semanticsLabel: '더보기',
      onTap: () => showPlaceMenu(c, ctx, item),
    );

/// 저장 맥락 M1·⋯ 줄(명세 §7 M1): 여행에 담기 · 지도에서 보기 · 이름 고치기 · 되돌리기 · 인스타에서 열기 · 준비 중(삭제)
List<MenuEntry> saveMenuEntries(BuildContext c, ViewerContext ctx, ViewerItem item, {Rect? cardRect, bool addToTrip = true}) {
  final s = item.save;
  final place = isPlace(s);
  return [
    if (addToTrip && place) MenuAction(TI.tabTrips, '여행에 담기', () => showPickTrip(c, s, pinFrom: cardRect?.center)),
    if (place && hasCoords(s)) MenuAction(TI.map, '지도에서 보기', () => ctx.openMap(c, item, cardRect ?? Rect.zero)),
    MenuAction(TI.edit, '이름 고치기', () => renamePlace(c, s)),
    if (s.placeConfirmed != null && s.placeConfirmed!.isNotEmpty)
      MenuAction(TI.edit, '캡션에서 찾은 이름으로 되돌리기', () => revertPlaceName(c, s)),
    if ((s.reelUrl ?? '').isNotEmpty) MenuAction(TI.externalIcon, '인스타에서 열기', () => openExternal(s.reelUrl!)),
    const MenuSoon(SoonId.saveDelete),
  ];
}

// ---------------------------------------------------------------------------
// save — 장소 탭(지금 거르기 순)·T3 안 담은 곳
// ---------------------------------------------------------------------------

class SaveViewerContext extends ViewerContext {
  SaveViewerContext({required this.filter, required this.orderSaveIds, String? heroScope}) : _scope = heroScope;

  /// 열 때의 ?filter 값(위 가운데 이름 — '전체'면 '장소')
  final String? filter;
  final List<int> orderSaveIds;
  final String? _scope;
  final Map<int, Save> _last = {};
  final Map<int, GlobalKey> _addKeys = {};

  PlacesFilter get _f => PlacesFilter.parse(filter) ?? PlacesFilter.all;

  @override
  ViewerKind get kind => ViewerKind.save;

  @override
  String get heroScope => _scope ?? (filter == 'unassigned' ? HeroScope.tripsUnassigned : HeroScope.places);

  @override
  ResKey get pollKey => ResKey.saves;

  @override
  Duration get pollEvery => PollEvery.saves;

  @override
  bool get doubleTapToAdd => true;

  @override
  List<ViewerItem> items(WidgetRef ref) => _orderedSaves(ref, orderSaveIds, _last);

  @override
  String topLabel(int index, int total) => _label(_f.label, index, total);

  @override
  bool canEdit(WidgetRef ref, ViewerItem item) => true;

  /// 레일 [담기] 버튼 키(핀이 이 버튼에서 튀어나옴)
  GlobalKey addKeyFor(ViewerItem item) => _addKeys.putIfAbsent(item.save.id, () => GlobalKey(debugLabel: 'add:${item.save.id}'));

  @override
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) {
    final s = item.save;
    final n = s.tripIds?.length ?? 0;
    final key = addKeyFor(item);
    final colors = TripinColors.of(c);
    final t = TripinText.of(c);
    return [
      RailAction(
        key: key,
        icon: TI.tabTrips,
        label: n > 0 ? '담김 $n' : '담기',
        semanticsLabel: n > 0 ? '여행 $n곳에 담김, 여행에 담기' : '여행에 담기',
        labelOverride: n > 0
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('담김 ', style: t.micro.copyWith(color: colors.onScrim)),
                  CountRoll(value: n, style: t.micro.copyWith(color: colors.onScrim)),
                ],
              )
            : null,
        onTap: () => startAddToTrip(c, s, fromKey: key),
      ),
      RailAction(
        icon: TI.map,
        label: '지도',
        semanticsLabel: '지도에서 보기',
        dimmed: !hasCoords(s),
        onTap: () {
          if (!hasCoords(s)) {
            Haptics.warning();
            toast('아직 지도에 없는 곳이에요');
            return;
          }
          openMap(c, item, Offset.zero & MediaQuery.sizeOf(c));
        },
      ),
      infoRail(c, this, item),
      originalRail(c, item),
      moreRail(c, this, item),
    ];
  }

  @override
  List<MenuEntry> menu(BuildContext c, WidgetRef ref, ViewerItem item) => saveMenuEntries(c, this, item);

  @override
  Widget faceBottom(BuildContext c, WidgetRef ref, ViewerItem item) => SaveBottomBar(save: item.save);

  @override
  Widget? endCard(BuildContext c, WidgetRef ref, ViewerControls ctl) => SaveEndCard(count: items(ref).length);

  /// SM2: 몰입 보기(와 그 위 장소 면)를 닫고 장소 탭 지도 보기로, 그 핀에 맞춤
  @override
  Future<void> openMap(BuildContext c, ViewerItem item, Rect photoRect) => PlacesBridge.flyToMap(c, item.save, from: photoRect);
}

// ---------------------------------------------------------------------------
// notPlace — 장소 없는 릴스(최신 순)
// ---------------------------------------------------------------------------

/// 장소 없는 릴스 Hero 범위(T1 '장소 없는 릴스' 줄의 썸네일)
const String kNoPlaceHeroScope = 'noplace';

class NotPlaceViewerContext extends ViewerContext {
  NotPlaceViewerContext({required this.orderSaveIds});

  final List<int> orderSaveIds;
  final Map<int, Save> _last = {};

  @override
  ViewerKind get kind => ViewerKind.notPlace;

  @override
  String get heroScope => kNoPlaceHeroScope;

  @override
  ResKey get pollKey => ResKey.saves;

  @override
  Duration get pollEvery => PollEvery.saves;

  @override
  List<ViewerItem> items(WidgetRef ref) => _orderedSaves(ref, orderSaveIds, _last);

  @override
  String topLabel(int index, int total) => _label('장소 없는 릴스', index, total);

  @override
  bool canEdit(WidgetRef ref, ViewerItem item) => true;

  @override
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) =>
      [infoRail(c, this, item), originalRail(c, item), moreRail(c, this, item)];

  @override
  List<MenuEntry> menu(BuildContext c, WidgetRef ref, ViewerItem item) => saveMenuEntries(c, this, item, addToTrip: false);

  @override
  Widget faceBottom(BuildContext c, WidgetRef ref, ViewerItem item) => SaveBottomBar(save: item.save);

  @override
  Future<void> openMap(BuildContext c, ViewerItem item, Rect photoRect) => PlacesBridge.flyToMap(c, item.save, from: photoRect);
}

// ---------------------------------------------------------------------------
// readonly — 임시 보관함(F3이 엶, 읽기만)
// ---------------------------------------------------------------------------

/// 임시 보관함 Hero 범위
const String kLinkHeroScope = 'link';

class ReadonlyViewerContext extends ViewerContext {
  ReadonlyViewerContext({required this.saves});

  final List<Save> saves;

  @override
  ViewerKind get kind => ViewerKind.readonly;

  @override
  String get heroScope => kLinkHeroScope;

  /// 읽기 전용은 폴링하지 않는다(화면이 PollScope를 끔 — 로그아웃 상태에서 /saves를 부르지 않게)
  @override
  ResKey get pollKey => ResKey.saves;

  @override
  Duration get pollEvery => PollEvery.saves;

  @override
  List<ViewerItem> items(WidgetRef ref) => [for (final s in saves) ViewerItem(save: s)];

  @override
  String topLabel(int index, int total) => _label('임시 보관함', index, total);

  @override
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => [infoRail(c, this, item), originalRail(c, item)];

  @override
  Widget faceBottom(BuildContext c, WidgetRef ref, ViewerItem item) => const ReadonlyBottomBar();
}
