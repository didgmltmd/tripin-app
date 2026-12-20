// 딥링크(명세 §5.6): 대응표(주소 → 앱 경로·로그인 필요 여부)와 app_links 구독.
// 딥링크는 app_links 한 길로만 들어온다(Info.plist FlutterDeepLinkingEnabled = false, 안드로이드 flutter_deeplinking_enabled = false).
// - 차가운 시작: main이 AppLinks().getInitialLink()를 받아 S1에 넘기고, S1의 runEntry가 분기 결과 위에 얹는다(entry.dart).
//   app_links 6+의 uriLinkStream은 처음 링크도 한 번 더 보내므로 그 한 번은 건너뛴다.
// - S1이 아직 분기하기 전에 온 링크는 보관했다가 runEntry가 가져간다(takePending).
// - 따뜻한 시작: 열린 시트를 모두 닫고 간다. 로그아웃이면 로그인이 필요한 주소는 온보딩 위에 requireLogin(이유) → 가입하면 그리로.
import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart';
import '../features/auth/require_login.dart';
import '../util/clock.dart';
import 'entry.dart' show openDeepLocation;
import 'route_watch.dart';

/// 앱 주소 체계.
const kDeepLinkScheme = 'tripin';

/// 모르는 딥링크가 갈 곳.
const kUnknownRoutePath = '/status/unknownRoute';

/// 받은 주소 → 앱 경로. 표 밖이면 '/status/unknownRoute'.
///
/// - `tripin://join?t=X` → `/join?t=X`
/// - `tripin://link?t=X` → `/link?t=X`
/// - `tripin://trips/{id}` → `/trips/{id}`
/// - `tripin://trips` → `/trips`
/// - `tripin://app` · `tripin://places` → `/places?view=list`
/// - `tripin://map` → `/places?view=map`
/// - `tripin://connect` → `/connect`
/// - `tripin://r/{slug}` → `/routes/{slug}`(공유 동선 — 로그인 없이 볼 수 있음)
/// - `tripin://save?url=…` → `/save?url=…`(공유 시트로 받은 릴스 저장 — iOS 공유 확장·안드로이드 공유 받기가 연다)
String deepLinkLocation(Uri uri) {
  if (uri.scheme != kDeepLinkScheme) return kUnknownRoutePath;
  final segs = [uri.host, ...uri.pathSegments].where((s) => s.isNotEmpty).toList();
  if (segs.isEmpty) return kUnknownRoutePath;
  final head = segs.first;
  final rest = segs.skip(1).toList();
  String withToken(String path) => '$path?t=${Uri.encodeQueryComponent(uri.queryParameters['t'] ?? '')}';
  switch (head) {
    case 'join' when rest.isEmpty:
      return withToken('/join');
    case 'link' when rest.isEmpty:
      return withToken('/link');
    case 'trips' when rest.isEmpty:
      return '/trips';
    case 'trips' when rest.length == 1:
      final id = int.tryParse(rest.first);
      return (id != null && id > 0 && '$id' == rest.first) ? '/trips/$id' : kUnknownRoutePath;
    case 'app' || 'places' when rest.isEmpty:
      return '/places?view=list';
    case 'map' when rest.isEmpty:
      return '/places?view=map';
    case 'connect' when rest.isEmpty:
      return '/connect';
    case 'r' when rest.length == 1 && RegExp(r'^[A-Za-z0-9_-]{4,64}$').hasMatch(rest.first):
      return '/routes/${rest.first}';
    case 'save' when rest.isEmpty && (uri.queryParameters['url'] ?? '').trim().isNotEmpty:
      return '/save?url=${Uri.encodeQueryComponent(uri.queryParameters['url']!.trim())}';
  }
  return kUnknownRoutePath;
}

/// 로그아웃 상태에서 로그인이 필요한 딥링크인지(`trips/{id}`·trips·app·places·map·connect·save). join·link는 흐름 화면 안에서 처리.
bool deepLinkNeedsLogin(String location) {
  final path = Uri.parse(location).path;
  return path == '/trips' || path.startsWith('/trips/') || path == '/places' || path == '/connect' || path == '/save';
}

/// 로그인이 필요한 딥링크의 이유: `trips/{id}` → viewTrip, connect → connect, 그 밖 → view.
LoginReason deepLinkLoginReason(String location) {
  final path = Uri.parse(location).path;
  if (path.startsWith('/trips/')) return LoginReason.viewTrip;
  if (path == '/connect') return LoginReason.connect;
  return LoginReason.view;
}

/// 붙인 뒤 이 시간 안에 스트림이 다시 보낸 처음 링크는 건너뛴다(app_links 6+가 처음 링크를 한 번 더 보냄 — S1이 이미 받음).
const kInitialLinkEcho = Duration(seconds: 10);

/// app_links 구독(앱에 하나). app.dart가 attach한다.
class DeepLinks {
  DeepLinks._();
  static final DeepLinks instance = DeepLinks._();

  StreamSubscription<Uri>? _sub;
  Uri? _initial;
  bool _initialSeen = false;
  /// 붙인 시각(앱 시계 — 처음 링크 재전송 10초 창을 잰다)
  DateTime? _attachedAt;
  Uri? _pending;

  /// S1이 분기를 마쳤는지(그 전에 온 링크는 보관)
  bool entryDone = false;

  /// 시트를 띄울 context(루트 Navigator의 Overlay — app.dart가 넣음)
  BuildContext? Function()? sheetContext;

  GoRouter? _router;
  ProviderContainer? _container;

  /// 구독 시작. initial = main이 받은 차가운 시작 링크(스트림이 다시 보내면 한 번 건너뜀).
  void attach({required GoRouter router, required ProviderContainer container, Uri? initial, Stream<Uri>? stream}) {
    _router = router;
    _container = container;
    _initial = initial;
    _initialSeen = initial == null;
    _attachedAt = AppClock.now();
    unawaited(_sub?.cancel());
    Stream<Uri> s;
    try {
      s = stream ?? AppLinks().uriLinkStream;
    } on Object {
      return; // 플랫폼 채널이 없는 곳(시험)
    }
    _sub = s.listen(handle, onError: (Object _) {});
  }

  void detach() {
    unawaited(_sub?.cancel());
    _sub = null;
    _router = null;
    _container = null;
    entryDone = false;
    _pending = null;
  }

  /// S1이 가져갈 보관 링크(한 번만)
  Uri? takePending() {
    final p = _pending;
    _pending = null;
    return p;
  }

  /// 링크 하나를 처리한다(따뜻한 시작·시험).
  Future<void> handle(Uri uri) async {
    if (!_initialSeen && uri == _initial) {
      _initialSeen = true;
      // 붙인 직후(10초 안) 스트림이 다시 보낸 처음 링크면 S1이 이미 받음
      if (AppClock.within(_attachedAt, kInitialLinkEcho)) return;
    }
    final router = _router;
    final container = _container;
    if (router == null || container == null) return;
    if (!entryDone) {
      _pending = uri;
      return;
    }
    final loc = deepLinkLocation(uri);
    // 열린 시트·메뉴를 모두 닫는다
    RouteWatch.root.removePopups();
    final loggedIn = container.read(sessionProvider).user != null;
    if (!loggedIn && deepLinkNeedsLogin(loc)) {
      router.go('/onboarding');
      await WidgetsBinding.instance.endOfFrame;
      final ctx = sheetContext?.call();
      if (ctx == null || !ctx.mounted) return;
      final user = await requireLogin(ctx, deepLinkLoginReason(loc));
      if (user == null) return;
      openDeepLocation(router, loc);
      return;
    }
    openDeepLocation(router, loc);
  }
}
