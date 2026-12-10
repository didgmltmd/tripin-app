// W1 S1 시작·O1 온보딩(명세 §7 S1·O1): 안무 시간축·분기·온보딩 3장·[시작하기] → 가입 → /places + /connect?from=start,
// 높이 고정 자리, 글자 배율 2.0 넘침 0, 다크, 움직임 줄이기, 웹 문구 동등.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/entry/onboarding_screen.dart';
import 'package:tripin/features/entry/splash_screen.dart';
import 'package:tripin/features/places/places_screen.dart';
import 'package:tripin/features/status/status_screen.dart';
import 'package:tripin/copy/status_copy.dart';
import 'package:tripin/ui/graphics/route_loader.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/util/prefs.dart';
import 'package:tripin/app/app.dart';
import 'package:tripin/app/router.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/ui/widgets/buttons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../support/golden.dart' show setPhone, findText;

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import 'w1_helpers.dart';

void main() {
  group('S1', () {
    testWidgets('안무 시간축: 0ms 핀만 · 450ms 전 글자 없음 · 700ms 글자 · 900ms 전 분기 없음 → 뒤 /places', (tester) async {
      final app = await pumpApp(tester, settleFirst: false);
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Tripin'), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Tripin'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300)); // 700ms
      expect(find.text('Tripin'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150)); // 850ms — 아직 분기 전
      expect(app.location, '/');
      await settle(tester);
      expect(app.location, startsWith('/places'));
      expect(find.byType(PlacesScreen), findsOneWidget);
    });

    testWidgets('핀 상자 가운데 = 화면 가운데(네이티브 실행 화면과 같은 자리 96×120)', (tester) async {
      await pumpApp(tester, settleFirst: false);
      await tester.pump(const Duration(milliseconds: 600));
      final pin = tester.getRect(
        find.descendant(of: find.byType(SplashScreen), matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'BrandPin')).first,
      );
      expect(pin.width, closeTo(96, 0.5));
      expect(pin.height, closeTo(120, 0.5));
      expect(pin.center.dx, closeTo(195, 0.5));
      expect(pin.center.dy, closeTo(422, 0.5));
      await settle(tester);
    });

    testWidgets('데이터가 늦으면 0.9초 뒤 글자 아래 RouteLoader(불러오는 중) → 받으면 분기', (tester) async {
      final api = FakeApi.fromFixtures();
      final gate = Completer<void>();
      api.gate = (m, p) => p == '/saves' ? gate.future : Future.value();
      final app = await pumpApp(tester, api: api, settleFirst: false);
      await pumpFor(tester, const Duration(milliseconds: 1000));
      expect(find.byType(RouteLoader), findsOneWidget);
      expect(tester.widget<RouteLoader>(find.byType(RouteLoader)).label, '불러오는 중');
      expect(app.location, '/');
      gate.complete();
      await settle(tester);
      expect(app.location, startsWith('/places'));
    });

    testWidgets('다시 연 사람(expectSignedIn + 캐시)은 0.4초 — 핀 착지까지만(글자 없음)', (tester) async {
      setPhone(tester);
      final api = FakeApi.fromFixtures();
      final cache = fakeCache(api)..put<List<Save>>(ResKey.saves, const []);
      final prefs = Prefs.memory()..lastSignedIn = true;
      final router = buildRouter();
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          ...fakeDataOverrides(api, prefs: prefs, cache: cache),
          signOutUiProvider.overrideWithValue(defaultSignOutUi),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TripinApp(router: router, linkStream: const Stream<Uri>.empty()),
        ),
      );
      await tester.pump();
      await pumpFor(tester, const Duration(milliseconds: 380));
      expect(find.text('Tripin'), findsNothing);
      expect(router.state.uri.toString(), '/');
      await settle(tester);
      // 캐시의 저장이 비었고 여행이 있으면 /trips(§5.9)
      expect(router.state.uri.toString(), '/trips');
    });

    testWidgets('로그아웃 → 온보딩, 오프라인 → X offline', (tester) async {
      final app = await pumpApp(tester, loggedIn: false);
      expect(app.location, '/onboarding');
      expect(find.byType(OnboardingScreen), findsOneWidget);
    });

    testWidgets('오프라인이면 X offline(다시 시도)', (tester) async {
      final api = FakeApi.fromFixtures()..offlineMode = true;
      final app = await pumpApp(tester, api: api);
      expect(app.location, '/status/offline');
      expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.offline);
    });

    testWidgets('움직임 줄이기: 끝 모습 바로 + 0.3초 뒤 분기', (tester) async {
      setReduceMotion(tester);
      final app = await pumpApp(tester, settleFirst: false);
      await tester.pump();
      expect(find.text('Tripin'), findsOneWidget);
      await pumpFor(tester, const Duration(milliseconds: 360));
      await tester.pump();
      expect(app.location, startsWith('/places'));
    });
  });

  group('O1', () {
    testWidgets('문구(장 1 = 웹 그대로, 장 2·3 = O12) · 위로 넘기기 · 막대 칸 누름', (tester) async {
      await pumpApp(tester, loggedIn: false, location: '/onboarding');
      expect(find.text('릴스로 본 맛집,\n지도에 모아 볼까요?'), findsOneWidget);
      expect(findText('인스타 DM으로 릴스를 보내면 장소를 찾아 저장해요. 친구와 여행 동선도 함께 짜요.'), findsOneWidget);
      expect(find.text('위로 넘기기'), findsOneWidget);
      expect(find.text('시작하기'), findsOneWidget);
      await tester.fling(find.byType(PageView), const Offset(0, -400), 1200);
      await settle(tester);
      expect(find.text('보낸 릴스마다 핀이 꽂혀요'), findsOneWidget);
      expect(findText('보낸 릴스는 장소를 찾아 지도에 핀으로 꽂혀요.'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('3번째 장, 3장 중'));
      await settle(tester);
      expect(find.text('친구와 동선을 함께 짜요'), findsOneWidget);
      expect(findText('여행을 만들고 친구를 초대해 투표하고 하루 동선을 짜요.'), findsOneWidget);
    });

    testWidgets('높이 고정: 장이 바뀌어도 [시작하기]·위로 넘기기 자리 그대로(버튼 아래 끝 = 844 − 34 − 16)', (tester) async {
      await pumpApp(tester, loggedIn: false, location: '/onboarding');
      final b0 = rectOfText(tester, '시작하기');
      final button0 = tester.getRect(find.ancestor(of: find.text('시작하기'), matching: find.byType(TButton)).first);
      expect(button0.bottom, 844 - 34 - 16);
      final hint0 = rectOfText(tester, '위로 넘기기');
      await tester.fling(find.byType(PageView), const Offset(0, -400), 1200);
      await settle(tester);
      expect(rectOfText(tester, '시작하기'), b0);
      expect(rectOfText(tester, '위로 넘기기'), hint0);
      // 장면 자리: 위 안전 영역 + 35, 350×262
      final scene = tester.getRect(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'OnboardingScene').first);
      expect(scene.top, closeTo(82, 0.5));
      expect(scene.size, const Size(350, 262));
    });

    testWidgets('[시작하기] → A2(start) → 가입 → /places 위에 /connect?from=start (같은 호출 안에서 go → push)', (tester) async {
      final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
      await tester.tap(find.text('시작하기'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSheetBody), findsOneWidget);
      await chooseNickname(tester);
      await tester.enterText(find.byType(EditableText), '새 친구');
      await tester.pump();
      await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
      await settle(tester);
      expect(find.byType(ConnectScreen), findsOneWidget);
      expect(tester.widget<ConnectScreen>(find.byType(ConnectScreen)).fromStart, isTrue);
      expect(RouteWatch.root.stack.length, 2); // 셸 + 연결
      // '나중에 할게요' → /places
      await tester.tap(find.text('나중에 할게요'));
      await settle(tester);
      expect(app.location, startsWith('/places'));
      expect(find.byType(ConnectScreen), findsNothing);
    });

    testWidgets('시트를 닫으면 온보딩 그대로', (tester) async {
      final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
      await tester.tap(find.text('시작하기'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 100));
      await tester.pumpAndSettle();
      expect(app.location, '/onboarding');
      expect(find.byType(AppSheetBody), findsNothing);
    });

    testWidgets('이야기 막대: 지금 장 막대가 장면 동안 차오름(0 → 1.2초에 가득)', (tester) async {
      await pumpApp(tester, loggedIn: false, location: '/onboarding', settleFirst: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final mid = _barFill(tester);
      expect(mid, inExclusiveRange(0.3, 0.8));
      await tester.pump(const Duration(milliseconds: 700));
      expect(_barFill(tester), 1);
      await settle(tester);
    });

    testWidgets('글자 배율 2.0: 세 장 모두 넘침 없음', (tester) async {
      setTextScale(tester, 2.0);
      await pumpApp(tester, loggedIn: false, location: '/onboarding');
      expectNoException(tester);
      for (var i = 0; i < 2; i++) {
        await tester.fling(find.byType(PageView), const Offset(0, -400), 1200);
        await settle(tester);
        expectNoException(tester);
      }
    });

    testWidgets('다크·움직임 줄이기: 한 번 pump 뒤 끝 모습(남은 애니메이션 없음)', (tester) async {
      setReduceMotion(tester);
      await pumpApp(tester, loggedIn: false, location: '/onboarding', themeMode: kDark);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expectNoException(tester);
    });
  });
}

/// 첫 막대의 채움 값(painter 값)
double _barFill(WidgetTester tester) {
  final paints = tester.widgetList<CustomPaint>(find.descendant(of: find.byType(OnboardingScreen), matching: find.byType(CustomPaint)));
  for (final p in paints) {
    final painter = p.painter;
    if (painter != null && painter.runtimeType.toString() == '_BarPainter') {
      return (painter as dynamic).value as double;
    }
  }
  return -1;
}
