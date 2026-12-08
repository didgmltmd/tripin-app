// 로그인이 필요한 곳(명세 §5.8)·A2 로그인 시트·401 다시 로그인·A4 로그아웃 확인(§7 A·G).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/copy/copy.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/auth/require_login.dart';
import 'package:tripin/features/auth/sign_out.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/widgets/toast.dart';

import 'package:tripin/ui/sheets/app_sheet.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';

void main() {
  testWidgets('로그인돼 있으면 requireLogin은 시트 없이 바로 user', (tester) async {
    final app = await pumpApp(tester);
    User? u;
    unawaited(requireLogin(app.rootContext, LoginReason.create).then((v) => u = v));
    await tester.pumpAndSettle();
    expect(u?.nickname, isNotEmpty);
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('로그아웃: A2 시트(제목·보조·도움·다른 방법 준비 중 2줄) → 닉네임 → [시작하기] → user + success 햅틱', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester, loggedIn: false);
    expect(app.location, '/onboarding');
    User? u;
    unawaited(requireLogin(app.rootContext, LoginReason.view).then((v) => u = v));
    await tester.pumpAndSettle();
    expect(find.text(loginTitle(LoginReason.view)), findsOneWidget);
    expect(find.text(loginSub(LoginReason.view)), findsOneWidget);
    expect(find.text(kNewAccountNote), findsOneWidget);
    expect(find.text('다른 방법'), findsOneWidget);
    expect(find.text('카카오로 시작하기'), findsOneWidget);
    expect(find.text('Google로 시작하기'), findsOneWidget);
    // 빈 값이면 [시작하기] 꺼짐
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await tester.pump();
    expect(app.api.calls.where((c) => c.path == '/signup'), isEmpty);
    await tester.enterText(find.byType(EditableText), '여행 가는 곰');
    await tester.pump();
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await tester.pumpAndSettle();
    expect(u?.nickname, '여행 가는 곰');
    expect(app.container.read(sessionProvider).user?.nickname, '여행 가는 곰');
    expect(RouteWatch.root.popups, isEmpty);
    expect(rec, [Haptic.success]);
  });

  testWidgets('A2: 400이면 입력칸 오류 문구 + error 햅틱(흔들림), 시트는 열린 채', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester, loggedIn: false);
    unawaited(requireLogin(app.rootContext, LoginReason.start));
    await tester.pumpAndSettle();
    app.api.failNext('POST', '/signup', status: 400, error: 'nickname required');
    await tester.enterText(find.byType(EditableText), 'x');
    await tester.pump();
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await tester.pumpAndSettle();
    expect(find.text(kNickError), findsOneWidget);
    expect(rec, [Haptic.error]);
    expect(RouteWatch.root.popups.length, 1);
  });

  testWidgets('같은 때 두 곳이 부르면 시트 하나를 함께 기다림(처음 이유의 제목)', (tester) async {
    final app = await pumpApp(tester, loggedIn: false);
    final a = requireLogin(app.rootContext, LoginReason.join);
    final b = requireLogin(app.rootContext, LoginReason.link);
    await tester.pumpAndSettle();
    expect(RouteWatch.root.popups.length, 1);
    expect(find.text(loginTitle(LoginReason.join)), findsOneWidget);
    await tester.tapAt(const Offset(195, 120)); // 바깥 누름 → 닫음
    await tester.pumpAndSettle();
    expect(await a, isNull);
    expect(await b, isNull);
  });

  testWidgets('401 다시 로그인: 시트(다시 로그인해 주세요)를 닫으면 /onboarding + 세션 비움', (tester) async {
    final app = await pumpApp(tester);
    expect(app.location, startsWith('/places'));
    unawaited(app.api.loginAgain());
    await tester.pumpAndSettle();
    expect(find.text(loginTitle(LoginReason.expired)), findsOneWidget);
    expect(find.text(kNewAccountNote), findsOneWidget);
    await tester.tapAt(const Offset(195, 120));
    await tester.pumpAndSettle();
    expect(app.location, '/onboarding');
    expect(app.container.read(sessionProvider).user, isNull);
  });

  group('A4 로그아웃 막아 세우기(닉네임 계정 = methods 비어 있음)', () {
    bool loggedOut(AppHarness app) => app.api.calls.any((c) => c.method == 'POST' && c.path == '/logout');

    testWidgets('① 다시 들어올 수 없어요 시트: 지금 계정의 저장·여행 수(캐시) + 기본 [로그아웃 안 함] → 그대로', (tester) async {
      final app = await pumpApp(tester);
      final cache = app.container.read(cacheProvider);
      // 여행 목록도 캐시에 있게(장소 탭에서 시작하면 저장만 받아 둠)
      await cache.load<List<Trip>>(ResKey.trips);
      final saves = cache.peek<List<Save>>(ResKey.saves)!.length;
      final trips = cache.peek<List<Trip>>(ResKey.trips)!.length;
      expect(saves, greaterThan(0));
      unawaited(confirmSignOut(app.rootContext));
      await tester.pumpAndSettle();
      expect(find.text(kSignOutGuardTitle), findsOneWidget);
      expect(findText(signOutGuardSub(withCounts: true)), findsOneWidget);
      Finder inGuard(String s) => find.descendant(of: find.byType(SignOutGuardBody), matching: find.text(s));
      expect(inGuard(kSignOutSavesLabel), findsOneWidget);
      expect(inGuard(signOutCountText(saves)), findsWidgets);
      expect(inGuard(kSignOutTripsLabel), findsOneWidget);
      expect(inGuard(signOutCountText(trips)), findsWidgets);
      // 기본 버튼이 주 버튼(위), 위험은 아래 글자 버튼
      expect(tester.getCenter(find.text(kSignOutKeep)).dy, lessThan(tester.getCenter(find.text(kSignOutAnyway)).dy));
      await tester.tap(find.text(kSignOutKeep));
      await tester.pumpAndSettle();
      expect(RouteWatch.root.popups, isEmpty);
      expect(loggedOut(app), isFalse);
      expect(app.container.read(sessionProvider).user, isNotNull);
      expect(app.location, startsWith('/places'));
    });

    testWidgets('바깥 누름도 로그아웃 안 함 · 캐시에 없으면 수 카드 없이 계정 문구', (tester) async {
      final app = await pumpApp(tester);
      app.container.read(cacheProvider).clearAll();
      bool? r;
      unawaited(confirmSignOut(app.rootContext).then((v) => r = v));
      await tester.pumpAndSettle();
      expect(findText(signOutGuardSub(withCounts: false)), findsOneWidget);
      expect(find.text(kSignOutSavesLabel), findsNothing);
      await tester.tapAt(const Offset(195, 100));
      await tester.pumpAndSettle();
      expect(r, isFalse);
      expect(RouteWatch.root.popups, isEmpty);
      expect(loggedOut(app), isFalse);
    });

    testWidgets('② [그래도 로그아웃] → 한 번 더 확인: [취소]면 그대로, [로그아웃]이면 /onboarding + 토스트', (tester) async {
      final app = await pumpApp(tester);
      final cache = app.container.read(cacheProvider);
      final saves = cache.peek<List<Save>>(ResKey.saves)!.length;
      final trips = cache.peek<List<Trip>>(ResKey.trips)?.length;
      unawaited(confirmSignOut(app.rootContext));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kSignOutAnyway));
      await tester.pumpAndSettle();
      expect(find.text(kSignOutGuardTitle), findsNothing);
      expect(find.text(kSignOutFinalTitle), findsOneWidget);
      expect(find.text(signOutFinalSub(saves: saves, trips: trips)), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(RouteWatch.root.popups, isEmpty);
      expect(loggedOut(app), isFalse, reason: '2단에서 그만두면 로그아웃하지 않음');

      unawaited(confirmSignOut(app.rootContext));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kSignOutAnyway));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kSignOutConfirm));
      await tester.pumpAndSettle();
      expect(app.location, '/onboarding');
      expect(RouteWatch.root.popups, isEmpty);
      expect(ToastController.instance.currentText, kSignedOutText);
      expect(app.container.read(sessionProvider).user, isNull);
      expect(loggedOut(app), isTrue);
    });

    testWidgets('소셜 수단이 있으면 막지 않고 바로 로그아웃(지금처럼)', (tester) async {
      final app = await pumpApp(tester);
      app.api.serverSession['methods'] = ['kakao'];
      await app.container.read(sessionProvider.notifier).refresh();
      await tester.pumpAndSettle();
      unawaited(confirmSignOut(app.rootContext));
      await tester.pumpAndSettle();
      expect(find.text(kSignOutGuardTitle), findsNothing);
      expect(find.text(kSignOutFinalTitle), findsNothing);
      expect(app.location, '/onboarding');
      expect(loggedOut(app), isTrue);
    });
  });

  test('hasSocialMethod: 서버 identities의 provider가 하나라도 있으면 다시 로그인할 수 있음', () {
    expect(hasSocialMethod(const []), isFalse);
    expect(hasSocialMethod(['nickname']), isFalse);
    expect(hasSocialMethod(['nickname', 'kakao']), isTrue);
    expect(hasSocialMethod(['google']), isTrue);
    expect(hasSocialMethod(['apple']), isTrue);
  });

  test('2단 확인 보조 줄: 0보다 큰 기록만, 없으면 계정 문구(조사 와·를)', () {
    expect(signOutFinalSub(saves: 14, trips: 2), '저장한 장소 14개와 여행 2개를 다시 볼 수 없어요.');
    expect(signOutFinalSub(saves: 14, trips: 0), '저장한 장소 14개를 다시 볼 수 없어요.');
    expect(signOutFinalSub(trips: 3), '여행 3개를 다시 볼 수 없어요.');
    expect(signOutFinalSub(), '이 계정으로 다시 들어올 수 없어요.');
  });
}
