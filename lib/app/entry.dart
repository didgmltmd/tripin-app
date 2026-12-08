// 진입 분기(명세 §5.9, 웹 screens/root.tsx 규칙 그대로)와 딥링크 얹기(§5.6). S1(W1)이 연출이 끝날 때 runEntry를 한 번 부른다.
// 1. 디스크 캐시에서 세션·저장·여행을 미리 넣는다(main의 openDataLayer가 이미 함).
// 2. session.refresh()(이미 ok면 생략). offline → X offline([다시 시도] = 분기 다시), error → X server. 로그아웃 → /onboarding.
// 3. 로그인 → saves·trips를 함께 받음(캐시가 있으면 즉시). saves가 비고 trips가 있으면 /trips, 아니면 /places?view=<prefs>.
// 4. 딥링크가 있으면 3의 결과 위에 push(§5.6). 로그아웃인데 로그인이 필요한 딥링크면 온보딩 위에 requireLogin(이유) →
//    가입하면 그 딥링크로, 시트를 닫으면 온보딩에 머문다.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/models.dart';
import '../data/providers.dart';
import '../features/auth/require_login.dart';
import 'deep_links.dart';

/// 분기 결과 주소(딥링크 없이)
Future<String> decideEntry(WidgetRef ref) async {
  final session = ref.read(sessionProvider.notifier);
  if (ref.read(sessionProvider).status != SessionStatus.ok) {
    final r = await session.refresh();
    if (r == SessionStatus.offline) return '/status/offline';
    if (r == SessionStatus.error) return '/status/server';
  }
  if (ref.read(sessionProvider).user == null) return '/onboarding';
  final cache = ref.read(cacheProvider);
  List<Save>? saves = cache.peek<List<Save>>(ResKey.saves);
  List<Trip>? trips = cache.peek<List<Trip>>(ResKey.trips);
  if (saves == null || trips == null) {
    try {
      final got = await Future.wait<Object>([
        cache.load<List<Save>>(ResKey.saves),
        cache.load<List<Trip>>(ResKey.trips),
      ]);
      saves = got[0] as List<Save>;
      trips = got[1] as List<Trip>;
    } on Object {
      // 받기 실패는 탭 화면이 자기 상태(오류·오프라인)로 그린다
    }
  }
  if ((saves?.isEmpty ?? false) && (trips?.isNotEmpty ?? false)) return '/trips';
  return '/places?view=${ref.read(prefsProvider).placesView}';
}

/// 분기를 정하고 화면을 바꾼다. initialLink(차가운 시작) 또는 S1 동안 온 딥링크가 있으면 그 위에 얹는다.
Future<void> runEntry(BuildContext context, WidgetRef ref, {Uri? initialLink}) async {
  final router = GoRouter.of(context);
  final target = await decideEntry(ref);
  if (!context.mounted) return;
  final link = initialLink ?? DeepLinks.instance.takePending();
  DeepLinks.instance.entryDone = true;
  if (link == null) {
    router.go(target);
    return;
  }
  final loc = deepLinkLocation(link);
  if (target == '/onboarding') {
    router.go('/onboarding');
    if (deepLinkNeedsLogin(loc)) {
      // 온보딩이 깔린 뒤 그 위에 로그인 시트
      await WidgetsBinding.instance.endOfFrame;
      final ctx = DeepLinks.instance.sheetContext?.call() ?? (context.mounted ? context : null);
      if (ctx == null || !ctx.mounted) return;
      final user = await requireLogin(ctx, deepLinkLoginReason(loc));
      if (user == null) return;
      openDeepLocation(router, loc);
    } else {
      unawaited(router.push(loc)); // join·link·모르는 주소는 흐름 화면 안에서
    }
    return;
  }
  if (target.startsWith('/status/')) {
    router.go(target);
    return;
  }
  openDeepLocation(router, loc, base: target);
}

/// 딥링크 대응 경로로 간다: 탭 경로(/places·/trips…)는 go(그 가지에 쌓임), 그 밖(/join·/link·/connect·/status)은
/// base(없으면 지금 화면) 위에 push — 흐름이 끝나면 탭이 그 아래에 있다.
void openDeepLocation(GoRouter router, String location, {String? base}) {
  final path = Uri.parse(location).path;
  if (path == '/places' || path == '/trips' || path.startsWith('/trips/')) {
    router.go(location);
    return;
  }
  if (base != null) router.go(base);
  router.push(location);
}
