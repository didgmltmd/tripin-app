// 라우트 표(명세 §5.2). GoRouter 17.5.0. 리디렉트는 `/done`에 extra가 없을 때(`/places`로) 하나뿐(로그인 판단은 S1과 requireLogin).
// 모든 페이지는 F의 도우미가 만들어 CoveredScope·ChromeScope로 감싼다(§5.3) — 화면 작업자는 CupertinoPageRoute를 직접 쓰지 않는다.
//
// | 경로            | 화면   | Navigator | 페이지 |
// | /               | S1     | 루트      | NoTransitionPage |
// | /onboarding     | O1     | 루트      | FlowPage |
// | /places         | T1·T2  | 가지 0    | NoTransitionPage(view=list|map, filter=…) — 행동 '장소 더하기' |
// | /trips          | T3     | 가지 1    | NoTransitionPage — 행동 '새 여행 만들기' |
// | /trips/:id      | T4     | 가지 1    | extra TripOpen.fromTicket이면 HeroFadePage, 아니면 coveredCupertinoPage(tab·focus·day·invite) |
// | /connect        | F4     | 루트      | coveredCupertinoPage(from=start·recover) |
// | /join · /link   | F2·F3  | 루트      | FlowPage(t) |
// | /status/:kind   | X      | 루트      | FlowPage |
// | /done           | D1~D4  | 루트      | DonePage(extra DoneState — 없으면 /places) |
// | /settings       | 설정   | 루트      | coveredCupertinoPage — 머리 줄 아바타가 연다(openSettings) |
// | /routes/:slug   | 공유 동선 | 루트   | coveredCupertinoPage(rec) — 공유 링크 tripin://r/<slug> · 일정 탭 다른 여행자 동선 |
// | /dev/gallery    | 갤러리 | 루트      | coveredCupertinoPage(디버그 빌드만) |
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../copy/status_copy.dart';
import '../data/providers.dart';
import '../dev/gallery_screen.dart';
import '../features/connect/connect_screen.dart';
import '../features/done/done_route.dart';
import '../features/entry/onboarding_screen.dart';
import '../features/entry/splash_screen.dart';
import '../features/join/join_screen.dart';
import '../features/link/link_screen.dart';
import '../features/places/howto_sheet.dart';
import '../features/places/places_screen.dart';
import '../features/route/route_screen.dart';
import '../features/save_share/save_share_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/status/status_screen.dart';
import '../features/trip/trip_screen.dart';
import '../features/trip_new/open_new_trip.dart';
import '../features/trips/trips_screen.dart';
import '../ui/routes/covered_scope.dart';
import '../ui/routes/flow_page.dart';
import '../ui/routes/hero_fade_page.dart';
import '../ui/theme/tokens.dart';
import '../util/todo.dart' show TodoId;
import 'route_watch.dart';
import 'shell.dart';

/// 지금 라우터·Navigator 키(앱에 하나 — buildRouter가 새로 만든다)
abstract final class AppNav {
  static GoRouter? router;
  static GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  static List<GlobalKey<NavigatorState>> branchKeys = [
    GlobalKey<NavigatorState>(debugLabel: 'places'),
    GlobalKey<NavigatorState>(debugLabel: 'trips'),
  ];

  /// 시트를 띄울 context(루트 Navigator의 Overlay 안 — 401 다시 로그인·딥링크 로그인 시트)
  static BuildContext? sheetContext() {
    final o = rootKey.currentState?.overlay;
    if (o == null || !o.mounted) return null;
    return o.context;
  }
}

/// 라우트 표에 있는 경로 틀(상태 프리셋 이동 주소 시험이 씀 — 라우터를 만들지 않고 잴 수 있게)
const List<String> kRoutePatterns = [
  '/',
  '/onboarding',
  '/places',
  '/trips',
  '/trips/:id',
  '/connect',
  '/join',
  '/link',
  '/status/:kind',
  '/done',
  kSettingsPath,
  '/routes/:slug',
  '/save',
];

/// 라우터를 만든다(앱 시작 때 한 번, 시험마다 새로). initialLink = 차가운 시작 딥링크(S1이 받음).
GoRouter buildRouter({Uri? initialLink, String initialLocation = '/', List<NavigatorObserver> extraObservers = const []}) {
  RouteWatch.reset();
  AppNav.rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  AppNav.branchKeys = [
    GlobalKey<NavigatorState>(debugLabel: 'places'),
    GlobalKey<NavigatorState>(debugLabel: 'trips'),
  ];
  final router = GoRouter(
    initialLocation: initialLocation,
    navigatorKey: AppNav.rootKey,
    debugLogDiagnostics: kDebugMode,
    observers: [RouteWatch.root, ...extraObservers],
    redirect: (context, state) => state.matchedLocation == '/done' && state.extra is! DoneState ? '/places' : null,
    errorPageBuilder: (context, state) => FlowPage<void>(key: state.pageKey, child: const StatusScreen(kind: StatusKind.unknownRoute)),
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: CoveredScope(child: SplashScreen(initialLink: initialLink)),
        ),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (context, state) => FlowPage<void>(key: state.pageKey, name: state.matchedLocation, child: const OnboardingScreen()),
      ),
      StatefulShellRoute.indexedStack(
        // 가지 Navigator의 바뀜은 가지 관찰자(RouteWatch.branch)만 받는다(루트 목록에 섞이지 않게)
        notifyRootObserver: false,
        pageBuilder: (context, state, shell) => NoTransitionPage<void>(
          key: state.pageKey,
          child: CoveredScope(child: TabShell(shell: shell, branchKeys: AppNav.branchKeys)),
        ),
        branches: [
          StatefulShellBranch(
            navigatorKey: AppNav.branchKeys[0],
            observers: [RouteWatch.branch(0)],
            routes: [
              GoRoute(
                path: '/places',
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: CoveredScope(
                    child: _TabRoot(
                      kind: _Root.places,
                      child: PlacesScreen(
                        view: PlacesView.parse(state.uri.queryParameters['view']) ??
                            PlacesView.parse(ProviderScope.containerOf(context, listen: false).read(prefsProvider).placesView) ??
                            PlacesView.list,
                        filter: state.uri.queryParameters['filter'],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: AppNav.branchKeys[1],
            observers: [RouteWatch.branch(1)],
            routes: [
              GoRoute(
                path: '/trips',
                pageBuilder: (context, state) => NoTransitionPage<void>(
                  key: state.pageKey,
                  child: const CoveredScope(child: _TabRoot(kind: _Root.trips, child: TripsScreen())),
                ),
                routes: [
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) {
                      final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
                      final q = state.uri.queryParameters;
                      final open = state.extra is TripOpen ? state.extra! as TripOpen : null;
                      final screen = TripScreen(
                        tripId: id,
                        tab: TripTabId.parse(q['tab']),
                        focus: TodoId.parse(q['focus']),
                        day: int.tryParse(q['day'] ?? ''),
                        invite: q['invite'] == '1',
                        open: open,
                      );
                      if (open?.fromTicket ?? false) {
                        return HeroFadePage<void>(key: state.pageKey, name: state.matchedLocation, child: screen);
                      }
                      return coveredCupertinoPage<void>(screen, key: state.pageKey, name: state.matchedLocation);
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/connect',
        pageBuilder: (context, state) => coveredCupertinoPage<void>(
          ConnectScreen(
            fromStart: const {'start', 'recover'}.contains(state.uri.queryParameters['from']),
            recover: state.uri.queryParameters['from'] == 'recover',
          ),
          key: state.pageKey,
          name: state.matchedLocation,
        ),
      ),
      GoRoute(
        path: '/join',
        pageBuilder: (context, state) =>
            FlowPage<void>(key: state.pageKey, name: state.matchedLocation, child: JoinScreen(token: state.uri.queryParameters['t'] ?? '')),
      ),
      GoRoute(
        path: '/link',
        pageBuilder: (context, state) =>
            FlowPage<void>(key: state.pageKey, name: state.matchedLocation, child: LinkScreen(token: state.uri.queryParameters['t'] ?? '')),
      ),
      GoRoute(
        path: '/status/:kind',
        pageBuilder: (context, state) => FlowPage<void>(
          key: state.pageKey,
          name: state.matchedLocation,
          child: StatusScreen(kind: statusKindOf(state.pathParameters['kind'])),
        ),
      ),
      GoRoute(
        path: '/done',
        pageBuilder: (context, state) =>
            DonePage<void>(key: state.pageKey, name: state.matchedLocation, child: DoneScreen(state: state.extra! as DoneState)),
      ),
      GoRoute(
        path: '/routes/:slug',
        pageBuilder: (context, state) => coveredCupertinoPage<void>(
          RouteScreen(slug: state.pathParameters['slug'] ?? '', recId: int.tryParse(state.uri.queryParameters['rec'] ?? '')),
          key: state.pageKey,
          name: state.matchedLocation,
        ),
      ),
      GoRoute(
        path: '/save',
        pageBuilder: (context, state) => coveredCupertinoPage<void>(
          // 같은 화면 위에 또 공유하면(글이 다르면) 새로 저장한다
          SaveShareScreen(key: ValueKey(state.uri.queryParameters['url'] ?? ''), text: state.uri.queryParameters['url'] ?? ''),
          key: state.pageKey,
          name: state.matchedLocation,
        ),
      ),
      GoRoute(
        path: kSettingsPath,
        pageBuilder: (context, state) => coveredCupertinoPage<void>(const SettingsScreen(), key: state.pageKey, name: state.matchedLocation),
      ),
      if (kDebugMode)
        GoRoute(
          path: '/dev/gallery',
          pageBuilder: (context, state) => coveredCupertinoPage<void>(const GalleryScreen(), key: state.pageKey, name: state.matchedLocation),
        ),
    ],
  );
  AppNav.router = router;
  return router;
}

enum _Root { places, trips }

/// 탭 루트의 행동 버튼(§5.1 표): 장소 = '장소 더하기' → showHowtoSheet(알약에서), 여행 = '새 여행 만들기' → openNewTrip(알약 사각에서)
class _TabRoot extends StatefulWidget {
  const _TabRoot({required this.kind, required this.child});
  final _Root kind;
  final Widget child;

  @override
  State<_TabRoot> createState() => _TabRootState();
}

class _TabRootState extends State<_TabRoot> {
  late final FixedAction _action = FixedAction(
    widget.kind == _Root.places
        ? PillAction(semanticsLabel: '장소 더하기', onTap: (_) => showHowtoSheet(context))
        : PillAction(semanticsLabel: '새 여행 만들기', onTap: (_) => openNewTrip(context, from: T.pillRect(context))),
  );

  @override
  Widget build(BuildContext context) => ChromeScope(action: _action, child: widget.child);
}
