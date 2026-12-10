// 딥링크(명세 §5.6): tripin:// 4갈래(흐름 위 push · 탭 경로 go · 연결 push · 모르는 주소) + 로그아웃 딥링크(온보딩 위 로그인 시트)
// + 차가운 시작(S1이 분기 결과 위에 얹음) + 따뜻할 때 열린 시트 닫기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/join/join_screen.dart';
import 'package:tripin/features/link/link_screen.dart';
import 'package:tripin/features/status/status_screen.dart';
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/util/clock.dart';

import '../support/app_harness.dart';
import '../support/clock.dart';

void main() {
  testWidgets('로그인 · join/link → 탭 위에 흐름 화면(루트 push), 닫으면 탭이 아래에', (tester) async {
    final app = await pumpApp(tester);
    await app.link(Uri.parse('tripin://join?t=TEST_INVITE'));
    expect(find.byType(JoinScreen), findsOneWidget);
    expect(app.location, '/join?t=TEST_INVITE');
    expect(RouteWatch.root.stack.length, 2);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, startsWith('/places'));
    await app.link(Uri.parse('tripin://link?t=TEST_LINK'));
    expect(find.byType(LinkScreen), findsOneWidget);
  });

  testWidgets('로그인 · trips/<id> → 여행 탭 가지에 [/trips, /trips/1] · trips → /trips', (tester) async {
    final app = await pumpApp(tester);
    await app.link(Uri.parse('tripin://trips/1'));
    expect(app.location, '/trips/1');
    expect(find.byType(TripScreen), findsOneWidget);
    expect(app.branchNav(1).canPop(), isTrue);
    await app.link(Uri.parse('tripin://trips'));
    expect(app.location, '/trips');
  });

  testWidgets('로그인 · app/places/map → 장소 탭 목록·지도, connect → 탭 위 F4, 모르는 주소 → X', (tester) async {
    final app = await pumpApp(tester);
    await app.link(Uri.parse('tripin://map'));
    expect(app.location, '/places?view=map');
    await app.link(Uri.parse('tripin://app'));
    expect(app.location, '/places?view=list');
    await app.link(Uri.parse('tripin://connect'));
    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(RouteWatch.root.stack.length, 2);
    await app.link(Uri.parse('tripin://nowhere/1'));
    expect(find.byType(StatusScreen), findsOneWidget);
    expect(find.text('없는 페이지예요'), findsOneWidget);
  });

  testWidgets('따뜻한 시작: 열린 시트·메뉴를 모두 닫고 간다', (tester) async {
    final app = await pumpApp(tester);
    unawaited(showAppSheet<void>(app.rootContext, title: '열린 시트', height: const SheetHeight.fixed(300), body: (_) => const SizedBox()));
    await tester.pumpAndSettle();
    expect(RouteWatch.root.popups.length, 1);
    await app.link(Uri.parse('tripin://trips'));
    expect(RouteWatch.root.popups, isEmpty);
    expect(app.location, '/trips');
  });

  testWidgets('로그아웃 + 로그인이 필요한 딥링크: 온보딩 위 로그인 시트(viewTrip) → 가입하면 그 여행으로', (tester) async {
    final app = await pumpApp(tester, loggedIn: false);
    expect(app.location, '/onboarding');
    await app.link(Uri.parse('tripin://trips/1'));
    expect(app.location, '/onboarding');
    expect(find.text(loginTitle(LoginReason.viewTrip, noSocial: false)), findsOneWidget);
    await chooseNickname(tester);
    await tester.enterText(find.byType(EditableText), '새 친구');
    await tester.pump();
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await tester.pumpAndSettle();
    expect(app.location, '/trips/1');
  });

  testWidgets('로그아웃 + 로그인 필요 딥링크에서 시트를 닫으면 온보딩에 머묾 · connect는 이유 connect', (tester) async {
    final app = await pumpApp(tester, loggedIn: false);
    await app.link(Uri.parse('tripin://connect'));
    expect(find.text(loginTitle(LoginReason.connect)), findsOneWidget);
    await tester.tapAt(const Offset(195, 100));
    await tester.pumpAndSettle();
    expect(app.location, '/onboarding');
    expect(find.byType(ConnectScreen), findsNothing);
  });

  testWidgets('로그아웃 + join 딥링크: 흐름 화면 안에서(로그인 시트 없이 온보딩 위 F2)', (tester) async {
    final app = await pumpApp(tester, loggedIn: false);
    await app.link(Uri.parse('tripin://join?t=TEST_INVITE'));
    expect(find.byType(JoinScreen), findsOneWidget);
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('차가운 시작(로그인): S1 분기 뒤 그 딥링크로 — trips/1', (tester) async {
    final app = await pumpApp(tester, initialLink: Uri.parse('tripin://trips/1'));
    expect(app.location, '/trips/1');
    // 스트림이 같은 처음 링크를 다시 보내도 한 번만 처리
    await app.link(Uri.parse('tripin://trips/1'));
    expect(app.branchNav(1).canPop(), isTrue);
  });

  testWidgets('차가운 시작: 스트림이 다시 보낸 처음 링크는 붙인 뒤 10초 안이면 건너뜀(앱 시계)', (tester) async {
    final app = await pumpApp(tester, initialLink: Uri.parse('tripin://trips/1'));
    await app.link(Uri.parse('tripin://trips'));
    expect(app.location, '/trips');
    expect(AppClock.within(kTestNow, kInitialLinkEcho), isTrue, reason: '여기까지 가짜 시간 10초 안');
    await app.link(Uri.parse('tripin://trips/1'));
    expect(app.location, '/trips', reason: 'S1이 이미 받은 처음 링크');
  });

  testWidgets('차가운 시작: 10초가 지나 온 같은 주소는 새 링크로 처리(앱 시계 — 시험은 가짜 시간)', (tester) async {
    final app = await pumpApp(tester, initialLink: Uri.parse('tripin://trips/1'));
    await app.link(Uri.parse('tripin://trips'));
    await tester.pump(kInitialLinkEcho);
    await app.link(Uri.parse('tripin://trips/1'));
    expect(app.location, '/trips/1');
  });

  testWidgets('차가운 시작(로그인): join → 분기 결과(탭) 위에 F2', (tester) async {
    final app = await pumpApp(tester, initialLink: Uri.parse('tripin://join?t=TEST_INVITE'));
    expect(find.byType(JoinScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, startsWith('/places'));
  });

  testWidgets('차가운 시작(로그아웃): trips/1 → 온보딩 위 로그인 시트', (tester) async {
    final app = await pumpApp(tester, loggedIn: false, initialLink: Uri.parse('tripin://trips/1'));
    expect(app.location, '/onboarding');
    expect(find.text(loginTitle(LoginReason.viewTrip, noSocial: false)), findsOneWidget);
  });
}
