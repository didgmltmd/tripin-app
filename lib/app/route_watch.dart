// 루트·가지 Navigator 관찰자(명세 §2.3 route_watch.dart).
// - 라우트 쌓임 목록(stack): ChromeController가 행동 버튼·알약 숨김을 계산할 때 씀(루트: 셸 위 전체 화면 라우트, 가지: 맨 위 라우트).
// - FlightHost 중단 신호(§6.0-2): didPush·didPop·didRemove·didReplace마다 진행 중 비행을 끝 모습으로 점프.
//   비행과 함께 일부러 화면을 바꾸는 서명 동작(SM2 릴스 → 지도, SM14 완료 → 여행 머리)은 바꾸기 직전에
//   `RouteWatch.keepFlights()`를 불러 그 한 번(이 프레임과 다음 프레임)만 점프를 막는다.
// - 루트 PopupRoute 목록(popups): 로그아웃·딥링크·F1 완료가 열린 시트·메뉴를 모두 닫을 때 씀.
// - 키보드(platform/keyboard.dart): 바뀔 때마다 글 입력 포커스를 푼다(라우트가 바뀌면 키보드가 따라가지 않게 — 앱의 모든 Navigator가 이 관찰자를 씀).
//   시험 빌드는 바뀌는 순간(풀기 전)의 주소·포커스·키보드를 진단 기록에 남긴다(platform/keyboard_diag.dart).
// 라우터를 만들 때(buildRouter) RouteWatch.reset()으로 새 관찰자를 만든다(시험마다 앱을 새로 띄워도 목록이 섞이지 않게).
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../platform/keyboard.dart';
import '../platform/keyboard_diag.dart';
import '../ui/graphics/flight_host.dart';

class RouteWatch extends NavigatorObserver {
  RouteWatch._(this.name);

  /// 'root' 또는 'branch0'·'branch1'
  final String name;

  static RouteWatch _root = RouteWatch._('root');
  static List<RouteWatch> _branches = [RouteWatch._('branch0'), RouteWatch._('branch1')];

  /// 루트 Navigator 관찰자(GoRouter observers)
  static RouteWatch get root => _root;

  /// 가지 i의 관찰자(StatefulShellBranch observers)
  static RouteWatch branch(int i) {
    while (_branches.length <= i) {
      _branches.add(RouteWatch._('branch${_branches.length}'));
    }
    return _branches[i];
  }

  /// 새 관찰자 묶음(라우터를 새로 만들 때)
  static void reset() {
    _root = RouteWatch._('root');
    _branches = [RouteWatch._('branch0'), RouteWatch._('branch1')];
    _keep = false;
  }

  static bool _keep = false;

  /// 다음 라우트 바뀜(이 프레임과 다음 프레임)에서 비행을 점프시키지 않는다(SM2·SM14처럼 비행이 화면 바뀜을 건너가는 경우).
  static void keepFlights() {
    _keep = true;
    final b = SchedulerBinding.instance;
    b.addPostFrameCallback((_) => b.addPostFrameCallback((_) => _keep = false));
    b.scheduleFrame();
  }

  /// 이 Navigator의 라우트(아래 → 위)
  final List<Route<Object?>> stack = [];

  /// 목록이 바뀔 때마다 1씩 오름(구독용, 마이크로태스크로 알림 — 빌드 중 알림을 피함)
  final ValueNotifier<int> changes = ValueNotifier(0);

  bool _scheduled = false;

  void _changed() {
    // 라우트가 바뀌면(시트·메뉴가 열리거나 닫힘 포함) 글 입력 포커스를 풀어 키보드를 닫는다(platform/keyboard.dart).
    // 새 라우트의 자동 포커스 입력(PromptSheet 등)은 그 라우트가 그려진 뒤에 포커스를 잡으므로 막히지 않는다.
    releaseTextFocus();
    if (!_keep) FlightHost.jumpAll();
    // 애니메이션 없이 버려진 라우트는 '닫히는 중' 목록에서 뺀다
    leaving.removeWhere((r) => r.navigator == null);
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      changes.value++;
    });
  }

  /// 루트에 떠 있는 시트·메뉴(PopupRoute, 아래 → 위)
  List<PopupRoute<Object?>> get popups => stack.whereType<PopupRoute<Object?>>().toList();

  /// 맨 위 라우트
  Route<Object?>? get top => stack.isEmpty ? null : stack.last;

  /// 열린 시트·메뉴를 모두 닫는다(애니메이션 없이 removeRoute — 로그아웃·딥링크·F1 완료의 안전망)
  void removePopups({Route<Object?>? below}) {
    final nav = navigator;
    if (nav == null) return;
    final list = popups;
    for (final r in list.reversed) {
      if (below != null) {
        final i = stack.indexOf(r);
        final j = stack.indexOf(below);
        if (j >= 0 && i > j) continue;
      }
      if (r.isActive) nav.removeRoute(r);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final i = previousRoute == null ? -1 : stack.indexOf(previousRoute);
    stack.remove(route);
    if (i >= 0) {
      stack.insert(i + 1, route);
    } else {
      stack.add(route);
    }
    KeyboardDiag.route(name, 'push', route);
    _changed();
  }

  /// pop된 뒤 닫히는 애니메이션이 아직 도는 라우트(알약이 그 진행을 따라 올라오게 — SM14)
  final List<Route<Object?>> leaving = [];

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.remove(route);
    KeyboardDiag.route(name, 'pop', route);
    if (route is TransitionRoute && route.animation != null && !route.animation!.isDismissed) {
      final a = route.animation!;
      leaving.add(route);
      late AnimationStatusListener cb;
      cb = (s) {
        if (!s.isDismissed) return;
        a.removeStatusListener(cb);
        leaving.remove(route);
        _changedQuiet();
      };
      a.addStatusListener(cb);
    }
    _changed();
  }

  void _changedQuiet() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      changes.value++;
    });
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.remove(route);
    KeyboardDiag.route(name, 'remove', route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : stack.indexOf(oldRoute);
    if (oldRoute != null) stack.remove(oldRoute);
    if (newRoute != null) {
      stack.remove(newRoute);
      if (i >= 0 && i <= stack.length) {
        stack.insert(i, newRoute);
      } else {
        stack.add(newRoute);
      }
    }
    KeyboardDiag.route(name, 'replace', newRoute);
    _changed();
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {}

  @override
  String toString() => 'RouteWatch($name, ${stack.length})';
}
