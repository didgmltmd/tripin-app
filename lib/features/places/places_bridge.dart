// 장소 탭 다리(W2 내부): 몰입 보기·장소 면·미리보기 메뉴가 장소 탭 지도 보기를 부를 때(SM2), 인스타에서 돌아옴 표시(P6 → T1).
// 장소 탭 화면(PlacesScreen)이 PlacesHost로 자기를 등록한다. 장소 탭이 아직 그려진 적 없으면 go 뒤 그려질 때 pending을 받아 처리한다.
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../app/route_watch.dart';
import '../../app/router.dart' show AppNav;
import '../../data/models/models.dart';
import '../../ui/graphics/fly_pin.dart' show PinHolds;
import '../../ui/graphics/flight_host.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_state.dart' show posterAlt, peekMySaves;
import '../../ui/routes/hero_fade_page.dart';
import 'filters.dart';
import 'list_map_transition.dart';

/// 장소 탭 화면이 주는 것
abstract class PlacesHost {
  /// 지금 거르기
  PlacesFilter get filter;

  /// 지도 보기로 바로(SM6 없이) 바꾸고 그 핀으로 맞춤(확대 15). 그 핀은 비행 동안 숨김.
  void showOnMap(int saveId);

  /// 그 핀 끝점(화면 전역). 지도가 없거나 화면 밖이면 null
  Offset? pinPoint(int saveId);

  /// 그 핀이 떨어짐(찌그러짐 + 물결)
  void dropPin(int saveId);
}

abstract final class PlacesBridge {
  static PlacesHost? host;

  /// SM2 접히는 중인 저장 id(몰입 보기·장소 면이 그 사진을 감춰 접히는 모습만 보이게)
  static final ValueNotifier<int?> folding = ValueNotifier(null);

  /// 장소 탭이 그려지면 처리할 '지도에서 보기'(SM2) 저장 id
  static int? pendingMapFocus;

  static DateTime? _instaOutAt;

  /// P6에서 인스타(DM)를 열었다
  static void instaOut() => _instaOutAt = DateTime.now();

  /// 인스타에서 돌아오기를 기다리는 중(30분 안)
  static bool get instaPending => _instaOutAt != null && DateTime.now().difference(_instaOutAt!) < const Duration(minutes: 30);

  /// 돌아옴을 한 번 소비(장소 탭이 앞으로 올 때 즉시 받기 + 첫 새 저장 light)
  static bool consumeInsta() {
    final p = instaPending;
    _instaOutAt = null;
    return p;
  }

  /// SM2: 사진 사각(V1 화면 전체 · V2 위치 블록 · M1 카드)이 원 56으로 접혀 핀이 되고, 250ms에 화면이 장소 탭 지도 보기로 바뀐 뒤
  /// 핀이 호를 그려 그 좌표에 꽂힌다(전체 800ms). 중단·좌표 못 잡음 = 그 핀 drop. 움직임 줄이기 = 지도로 바로, 물결만.
  static Future<void> flyToMap(BuildContext context, Save save, {required Rect from}) async {
    final reduce = reduceMotion(context);
    final routes = _viewerRoutes(context);
    final alt = posterAlt(save.id, peekMySaves(context));
    final id = save.id;
    var switched = false;
    void switchNow() {
      if (switched) return;
      switched = true;
      folding.value = null;
      RouteWatch.keepFlights();
      for (final r in routes.reversed) {
        if (r.isActive) r.navigator?.removeRoute(r);
      }
      final f = host?.filter ?? PlacesFilter.all;
      final keep = f.kind != PlacesFilterKind.offmap && f.matches(save) ? f.value : null;
      pendingMapFocus = id;
      AppNav.router?.go(keep == null ? '/places?view=map' : '/places?view=map&filter=${Uri.encodeQueryComponent(keep)}');
      final h = host;
      if (h != null) {
        pendingMapFocus = null;
        h.showOnMap(id);
      }
    }

    if (reduce || FlightHost.current == null) {
      switchNow();
      SchedulerBinding.instance.addPostFrameCallback((_) => host?.dropPin(id));
      return;
    }
    PinHolds.instance.hold(id);
    folding.value = id;
    void land() {
      PinHolds.instance.release(id);
      switchNow();
      host?.dropPin(id);
    }

    final full = from.isEmpty ? Offset.zero & MediaQuery.sizeOf(context) : from;
    final timer = Timer(const Duration(milliseconds: 250), switchNow);
    await foldReelToPin(
      save: save,
      alt: alt,
      from: full,
      tip: () => host?.pinPoint(id),
      kind: 'sm2',
      fromRadius: from.isEmpty || from.width >= MediaQuery.sizeOf(context).width - 1 ? 0 : 18,
      circle: 56,
      endCircle: 40,
      fold: const Duration(milliseconds: 250),
      tail: const Duration(milliseconds: 100),
      arc: const Duration(milliseconds: 550),
      nullGrace: const Duration(milliseconds: 250),
      onLand: land,
    );
    timer.cancel();
  }

  /// context가 속한 Navigator의 몰입 보기·장소 면(HeroFadeRoute) — 위에서부터 연속된 것
  static List<Route<Object?>> _viewerRoutes(BuildContext context) {
    final nav = Navigator.maybeOf(context);
    if (nav == null) return const [];
    RouteWatch? watch;
    for (var i = 0; i < AppNav.branchKeys.length; i++) {
      if (identical(AppNav.branchKeys[i].currentState, nav)) watch = RouteWatch.branch(i);
    }
    final out = <Route<Object?>>[];
    final stack = watch?.stack ?? const <Route<Object?>>[];
    for (final r in stack.reversed) {
      if (r is HeroFadeRoute) {
        out.insert(0, r);
      } else {
        break;
      }
    }
    if (out.isEmpty) {
      final own = ModalRoute.of(context);
      if (own is HeroFadeRoute) out.add(own);
    }
    return out;
  }
}
