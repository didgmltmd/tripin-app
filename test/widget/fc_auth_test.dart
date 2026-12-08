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

  testWidgets('A4 로그아웃(닉네임 계정): 확인 시트 → [로그아웃] 기다림 → 시트 모두 닫힘 → /onboarding + 토스트', (tester) async {
    final app = await pumpApp(tester);
    unawaited(confirmSignOut(app.rootContext));
    await tester.pumpAndSettle();
    expect(find.text(kSignOutTitle), findsOneWidget);
    expect(find.text(kSignOutSub), findsOneWidget);
    await tester.tap(find.text(kSignOutConfirm));
    await tester.pumpAndSettle();
    expect(app.location, '/onboarding');
    expect(RouteWatch.root.popups, isEmpty);
    expect(ToastController.instance.currentText, kSignedOutText);
    expect(app.container.read(sessionProvider).user, isNull);
    expect(app.api.calls.any((c) => c.method == 'POST' && c.path == '/logout'), isTrue);
  });

  test('hasSocialMethod', () {
    expect(hasSocialMethod(['nickname']), isFalse);
    expect(hasSocialMethod(['nickname', 'kakao']), isTrue);
  });
}
