// TripinApp(MaterialApp.router): 테마 두 벌·한국어·builder(글자 배율 상한 2.0 · OfflineScope · ToastHost · FlightHost).
// 시작 때 한 번: dataWiringProvider 읽기, 401 다시 로그인 처리기(requireLogin, 닫으면 /onboarding), 사용자 바뀜 → 이미지 캐시 비움,
// 딥링크 구독, 앱 앞/뒤 → 폴러·세션, 오프라인이 꺼지는 순간 토스트 '다시 연결됐어요'(햅틱 없음).
// 키보드 규칙은 platform/keyboard.dart 한 곳(스크롤 끌기는 키보드를 닫지 않음 — Flutter 기본 manual).
// 시험 빌드 진단(Env.diagnostics — TestFlight): 키보드·포커스·라우트 기록(KeyboardDiag)을 켠다(util/diag_log.dart).
// 오프라인 띠는 builder가 아니라 지금 화면의 위 바 아래에 붙는다(§7 G — OfflineBand).
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../copy/copy.dart';
import '../data/api/api_client.dart';
import '../data/offline.dart';
import '../data/providers.dart';
import '../features/auth/require_login.dart';
import '../platform/keyboard_diag.dart';
import '../ui/graphics/flight_host.dart';
import '../ui/reel/reel_video_store.dart';
import '../ui/reel/session_image.dart';
import '../ui/theme/theme.dart';
import '../ui/theme/tripin_colors.dart';
import '../ui/theme/tripin_text.dart';
import '../ui/widgets/offline_band.dart';
import '../ui/widgets/toast.dart';
import '../util/diag_log.dart';
import 'deep_links.dart';
import 'lifecycle.dart';
import 'route_watch.dart';
import 'router.dart';

/// 로그아웃 뒤 화면 쪽 정리(§4.8 signOut 순서의 끝): 열린 시트 모두 닫기 → /onboarding → 토스트 '로그아웃했어요'.
/// main·시험이 signOutUiProvider.overrideWithValue(defaultSignOutUi)로 넣는다.
Future<void> defaultSignOutUi() async {
  RouteWatch.root.removePopups();
  AppNav.router?.go('/onboarding');
  toast(kSignedOutText, tone: ToastTone.success);
}

/// 앱 전체 글자 배율 상한(§7 G·§8.9)
const double kMaxTextScale = 2.0;

class TripinApp extends ConsumerStatefulWidget {
  const TripinApp({super.key, this.initialLink, this.router, this.linkStream, this.themeMode = ThemeMode.system});

  /// 차가운 시작 딥링크(main이 받음 — S1에 넘어감)
  final Uri? initialLink;

  /// 시험이 넣는 라우터(없으면 buildRouter)
  final GoRouter? router;

  /// 시험이 넣는 딥링크 흐름(없으면 AppLinks().uriLinkStream)
  final Stream<Uri>? linkStream;
  final ThemeMode themeMode;

  @override
  ConsumerState<TripinApp> createState() => _TripinAppState();
}

class _TripinAppState extends ConsumerState<TripinApp> {
  late final GoRouter _router = widget.router ?? buildRouter(initialLink: widget.initialLink);
  late final OfflineState _offline = ref.read(offlineProvider);
  late bool _wasOffline = _offline.isOffline;
  LifecycleBridge? _life;
  ApiClient? _api;

  @override
  void initState() {
    super.initState();
    dismissToast(); // 앞 앱(시험)의 토스트가 남지 않게
    ref.read(dataWiringProvider);
    final api = ref.read(apiProvider);
    _api = api;
    api.setLoginHandler(
      (reason) async {
        final ctx = AppNav.sheetContext();
        if (ctx == null) return null;
        return requireLogin(ctx, reason);
      },
      leave: () async => _router.go('/onboarding'),
    );
    ref.read(sessionProvider.notifier).onUserChanged = () {
      PaintingBinding.instance.imageCache.clear();
      SessionImage.clearFailures();
      ReelVideoStore.clearFailures();
    };
    _offline.addListener(_onOffline);
    final container = ProviderScope.containerOf(context, listen: false);
    DeepLinks.instance.sheetContext = AppNav.sheetContext;
    DeepLinks.instance.attach(router: _router, container: container, initial: widget.initialLink, stream: widget.linkStream);
    _life = LifecycleBridge(container);
    KeyboardDiag.install(where: () => diagPath(_router.routerDelegate.currentConfiguration.uri));
  }

  void _onOffline() {
    final now = _offline.isOffline;
    if (_wasOffline && !now) toast(kReconnectedText, tone: ToastTone.success);
    _wasOffline = now;
  }

  @override
  void dispose() {
    _offline.removeListener(_onOffline);
    _life?.dispose();
    KeyboardDiag.uninstall();
    DeepLinks.instance.detach();
    _api?.setLoginHandler(null);
    if (widget.router == null) _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        routerConfig: _router,
        debugShowCheckedModeBanner: false,
        title: '트리핀',
        theme: tripinLight,
        darkTheme: tripinDark,
        themeMode: widget.themeMode,
        locale: const Locale('ko', 'KR'),
        supportedLocales: const [Locale('ko', 'KR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: kMaxTextScale)),
            child: DefaultTextStyle(
              // Material(Scaffold)이 없는 곳(셸 알약·시트·메뉴)의 기본 글자 — 머티리얼 오류 스타일(노란 밑줄)이 나오지 않게
              style: TripinText.of(context).body1.copyWith(color: TripinColors.of(context).text1),
              child: OfflineScope(
                offline: _offline,
                child: ToastHost(child: FlightHost(child: child ?? const SizedBox.shrink())),
              ),
            ),
          );
        },
      );
}
