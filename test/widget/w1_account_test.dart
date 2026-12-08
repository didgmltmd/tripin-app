// W1 A1 계정 시트·A4 로그아웃(명세 §7 A1·A4): 머리·연결 도장 줄(G11)·준비 중 줄·로그아웃 확인·연결 화면으로·처음 열 때만 도장 찍힘,
// 높이 고정(0.8), 글자 배율 2.0, 다크, 햅틱 0(열기·도장 보여 주기).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/features/auth/account_sheet.dart';
import 'package:tripin/features/auth/sign_out.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/rows.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

void main() {
  setUp(debugResetAccountStamps);

  testWidgets('머리·연결 도장·준비 중·로그아웃·버전 + 높이 0.8 고정 + 햅틱 0', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    unawaited(showAccountSheet(app.rootContext));
    await tester.pumpAndSettle();
    expect(find.text('지우'), findsWidgets);
    expect(find.text('닉네임으로 가입했어요'), findsOneWidget);
    expect(find.text('인스타 연결'), findsOneWidget);
    expect(find.text('@jiwoo.trip'), findsOneWidget);
    expect(find.text('다른 인스타 계정 연결'), findsOneWidget);
    expect(find.byType(PassportStamp), findsOneWidget);
    final stamp = tester.widget<PassportStamp>(find.byType(PassportStamp));
    expect(stamp.size, 80);
    expect(stamp.text, '@jiwoo.trip');
    expect(stamp.date, linkStampDate(1796352354230));
    expect(stamp.play, isTrue);
    expect(find.byWidgetPredicate((w) => w is SoonRow && w.id == SoonId.notifications), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is SoonRow && w.id == SoonId.accountDelete), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);
    expect(find.text('v0.1.0 (1)'), findsOneWidget);
    // 높이 고정: 떠 있는 한 장 0.8 × maxSheetHeight, 아래 끝 = 알약 아래 끝(802)
    final sheet = tester.getRect(find.byType(SheetDragArea).first);
    final max = maxSheetHeight(app.rootContext);
    expect(sheet.top, closeTo(802 - max * 0.8, 1));
    expect(rec, isEmpty);
    // 두 번째 열기: 도장은 끝 모습(처음 열 때만 찍힘)
    RouteWatch.root.removePopups();
    await tester.pumpAndSettle();
    unawaited(showAccountSheet(app.rootContext));
    await tester.pumpAndSettle();
    expect(tester.widget<PassportStamp>(find.byType(PassportStamp)).play, isFalse);
  });

  testWidgets('연결이 없으면 점선 빈 원 인스타 계정 연결하기 → 시트 닫고 /connect', (tester) async {
    final api = await newUserApi();
    final app = await pumpApp(tester, api: api);
    unawaited(showAccountSheet(app.rootContext));
    await tester.pumpAndSettle();
    expect(find.byType(PassportStamp), findsNothing);
    expect(find.text('인스타 계정 연결하기'), findsOneWidget);
    await tester.tap(find.text('인스타 계정 연결하기'));
    await settle(tester);
    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('A4: [로그아웃] → 확인 시트(웹 문구) → [로그아웃] → 시트 모두 닫힘 + /onboarding', (tester) async {
    final app = await pumpApp(tester);
    unawaited(showAccountSheet(app.rootContext));
    await tester.pumpAndSettle();
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(find.text(kSignOutTitle), findsOneWidget);
    expect(find.text(kSignOutSub), findsOneWidget);
    await tester.tap(find.text(kSignOutConfirm).last);
    await tester.pumpAndSettle();
    expect(app.location, '/onboarding');
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('가입 수단 caption: 소셜 수단·켜진 공급자(웹 methodCaption)', (tester) async {
    expect(methodCaption(methods: const [], providers: const {}), '닉네임으로 가입했어요');
    expect(methodCaption(methods: const ['kakao'], providers: const {}), '카카오 계정');
    expect(methodCaption(methods: const ['kakao', 'google'], providers: const {}), '카카오 계정 · Google 계정');
    expect(methodCaption(methods: const [], providers: const {'kakao': true}), '카카오 계정을 연결하면 다른 기기에서도 이어 써요');
    expect(methodCaption(methods: const [], providers: const {'google': true}), 'Google 계정을 연결하면 다른 기기에서도 이어 써요');
  });

  testWidgets('글자 배율 2.0·다크: 넘침 없음', (tester) async {
    setTextScale(tester, 2.0);
    final app = await pumpApp(tester, themeMode: kDark);
    unawaited(showAccountSheet(app.rootContext));
    await tester.pumpAndSettle();
    expectNoException(tester);
  });
}
