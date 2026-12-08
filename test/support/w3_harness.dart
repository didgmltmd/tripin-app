// W3 시험 도우미: F의 pumpApp과 같되 캐시의 받기를 바꿔 끼울 수 있다(여행 0개·느린 응답·실패를 서버 자료 없이 흉내).
// 글자 배율·움직임 줄이기는 tester.platformDispatcher 값으로(앱 builder가 그대로 읽음).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/app.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/app/router.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/cache/resource_cache.dart';
import 'package:tripin/data/providers.dart';

import 'app_harness.dart';
import 'fake_api.dart';
import 'golden.dart';

export 'app_harness.dart';
export 'fake_api.dart';
export 'golden.dart';

/// 받기 가로채기: null을 돌려주면 원래 받기(FakeApi)로
typedef W3Fetch = Future<Object?>? Function(ResKey key);

/// 앱을 띄운다(pumpApp과 같은 순서). fetch로 특정 자원의 응답을 바꾼다.
Future<AppHarness> pumpW3App(
  WidgetTester tester, {
  FakeApi? api,
  W3Fetch? fetch,
  String? location,
  Size size = kPhone,
  EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  ThemeMode themeMode = ThemeMode.light,
  bool settleFirst = true,
  bool signedIn = true,
}) async {
  setPhone(tester, size: size, padding: padding);
  final a = api ?? FakeApi.fromFixtures();
  final cache = ResourceCache(
    fetch: (k, {cancel, auth = ApiAuth.retry}) => fetch?.call(k) ?? fetchResource(a, k, cancel: cancel, auth: auth),
  );
  final router = buildRouter(initialLocation: location ?? '/');
  addTearDown(router.dispose);
  final links = StreamController<Uri>.broadcast();
  addTearDown(links.close);
  final container = ProviderContainer(
    overrides: [...fakeDataOverrides(a, cache: cache), signOutUiProvider.overrideWithValue(defaultSignOutUi)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TripinApp(router: router, linkStream: links.stream, themeMode: themeMode),
    ),
  );
  if (location != null) {
    DeepLinks.instance.entryDone = true;
    // S1을 건너뛰었으니 세션만 먼저(앱에서는 S1이 받아 둠 — 여행 상세 할 일·계정 아바타가 씀)
    if (signedIn) {
      unawaited(container.read(sessionProvider.notifier).refresh());
      await tester.pump();
    }
  }
  if (settleFirst) await settle(tester);
  return AppHarness(tester, a, router, container, links);
}

/// 글자 배율(끝나면 되돌림)
void setTextScale(WidgetTester tester, double s) {
  tester.platformDispatcher.textScaleFactorTestValue = s;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// 움직임 줄이기(끝나면 되돌림)
void setReduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// 지정 시간만큼 16ms씩 그린다(시간축 시험 — pump(Duration) 한 번은 중간 프레임을 건너뜀)
Future<void> advance(WidgetTester tester, Duration d) async {
  var t = Duration.zero;
  const step = Duration(milliseconds: 16);
  while (t + step <= d) {
    await tester.pump(step);
    t += step;
  }
  if (d - t > Duration.zero) await tester.pump(d - t);
}
