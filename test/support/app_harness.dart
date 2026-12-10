// 앱 전체(라우터·셸·시트·딥링크)를 FakeApi로 띄우는 위젯 시험 도우미(F-c). 화면 작업자도 자기 화면 이음새 시험에 쓴다.
//
//   final app = await pumpApp(tester);              // S1 → 분기 → /places(로그인) 까지
//   await app.go('/trips/1');                        // 라우터 이동 + 끝까지 pump
//   app.location                                     // 지금 주소
//   app.branchContext(0)                             // 가지 0 맨 위 화면의 context(시트·몰입 보기 열기)
//   await app.link(Uri.parse('tripin://trips'));     // 따뜻한 딥링크
//
// 시험이 끝나면 프레임워크가 트리를 내린다(PollScope 해제 → 폴러 타이머 해제).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tripin/app/app.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/app/router.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/copy/login_copy.dart' show kNicknameStart;
import 'package:tripin/data/providers.dart';
import 'package:tripin/platform/native_auth.dart' show nativeAuthProvider;
import 'package:tripin/util/prefs.dart';

import 'fake_api.dart';
import 'golden.dart';

class AppHarness {
  AppHarness(this.tester, this.api, this.router, this.container, this._links);

  final WidgetTester tester;
  final FakeApi api;
  final GoRouter router;
  final ProviderContainer container;
  final StreamController<Uri> _links;

  /// 가짜 기기 로그인 SDK(pumpApp이 넣은 것)
  FakeNativeAuth get nativeAuth => container.read(nativeAuthProvider) as FakeNativeAuth;

  NavigatorState get rootNav => AppNav.rootKey.currentState!;
  NavigatorState branchNav(int i) => AppNav.branchKeys[i].currentState!;

  /// 루트 Overlay context(시트를 띄울 때)
  BuildContext get rootContext => AppNav.sheetContext()!;

  /// 가지 i 맨 위 등록 화면의 context(없으면 그 가지 Navigator의 Overlay)
  BuildContext branchContext(int i) {
    final ctl = ChromeController.instance;
    if (ctl.branchIndex == i) {
      final c = ctl.topContext;
      if (c != null) return c;
    }
    return branchNav(i).overlay!.context;
  }

  /// 지금 주소(go_router)
  String get location => router.state.uri.toString();

  Future<void> go(String location, {Object? extra}) async {
    router.go(location, extra: extra);
    await settle(tester);
  }

  Future<void> push(String location, {Object? extra}) async {
    unawaited(router.push(location, extra: extra));
    await settle(tester);
  }

  /// 따뜻한 딥링크 하나(app_links 흐름 대신)
  Future<void> link(Uri uri) async {
    _links.add(uri);
    await tester.pump();
    await settle(tester);
  }
}

/// 로그인 시트 고르기 단계 → [닉네임으로 시작하기](닉네임 입력칸이 나옴 — 자동 포커스)
Future<void> chooseNickname(WidgetTester tester) async {
  await tester.tap(find.text(kNicknameStart));
  await settle(tester);
}

/// pumpAndSettle과 같되 배경 루프(장면·구름 — 끝나지 않는 움직임)가 있어도 max 뒤에 멈춘다.
Future<void> settle(WidgetTester tester, {Duration max = const Duration(seconds: 3)}) async {
  var t = Duration.zero;
  await tester.pump();
  while (tester.binding.hasScheduledFrame && t < max) {
    await tester.pump(const Duration(milliseconds: 16));
    t += const Duration(milliseconds: 16);
  }
}

/// 앱을 띄운다. location을 주면 S1을 건너뛰고 그 주소에서 시작(분기 없이).
/// liveTyping: 폴러가 앱과 같은 '입력 중' 판정을 씀(기본은 늘 입력 중 아님) · extraObservers: 루트 Navigator 관찰자를 더함.
Future<AppHarness> pumpApp(
  WidgetTester tester, {
  FakeApi? api,
  bool loggedIn = true,
  String? location,
  Size size = kPhone,
  EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  Prefs? prefs,
  ThemeMode themeMode = ThemeMode.light,
  Uri? initialLink,
  bool settleFirst = true,
  bool liveTyping = false,
  List<NavigatorObserver> extraObservers = const [],
  FakeNativeAuth? nativeAuth,
}) async {
  setPhone(tester, size: size, padding: padding);
  final a = api ?? FakeApi.fromFixtures(loggedIn: loggedIn);
  final router = buildRouter(initialLink: initialLink, initialLocation: location ?? '/', extraObservers: extraObservers);
  addTearDown(router.dispose);
  final links = StreamController<Uri>.broadcast();
  addTearDown(links.close);
  final container = ProviderContainer(
    overrides: [
      ...fakeDataOverrides(a, prefs: prefs, liveTyping: liveTyping, nativeAuth: nativeAuth ?? FakeNativeAuth()),
      signOutUiProvider.overrideWithValue(defaultSignOutUi),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TripinApp(router: router, linkStream: links.stream, initialLink: initialLink, themeMode: themeMode),
    ),
  );
  if (location != null) {
    // S1을 건너뛰었으면 진입이 끝난 것으로 본다(딥링크가 보관되지 않게)
    DeepLinks.instance.entryDone = true;
  }
  if (settleFirst) await settle(tester);
  return AppHarness(tester, a, router, container, links);
}
