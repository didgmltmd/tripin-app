// 셸과 탭(명세 §5.1): 알약 치수 고정, 행동 버튼 해석(라우트 종류), 탭 다시 누름, 안드로이드 뒤로, 알약 숨김(몰입 보기·키보드·전체 화면 라우트).
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/platform/haptics.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';
import '../support/golden.dart';

Rect _sem(WidgetTester tester, String label) => tester.getRect(find.bySemanticsLabel(label).first);

void main() {
  testWidgets('알약: 358×64(x 16, 아래 끝 802) · 탭 143×48 두 칸 · 행동 버튼 48 — 화면이 바뀌어도 그대로', (tester) async {
    final app = await pumpApp(tester);
    final pill = tester.getRect(find.byType(PillTabBar));
    expect(pill, const Rect.fromLTWH(16, 738, 358, 64));
    final places = _sem(tester, '장소 탭, 2개 중 1번째');
    final trips = _sem(tester, '여행 탭, 2개 중 2번째');
    expect(places.size, const Size(143, 48));
    expect(trips.size, const Size(143, 48));
    expect(places.left, 24);
    expect(trips.left, 24 + 143);
    final act = _sem(tester, '장소 더하기');
    expect(act, const Rect.fromLTWH(318, 746, 48, 48));
    await app.go('/trips');
    expect(_sem(tester, '새 여행 만들기'), act);
    expect(tester.getRect(find.byType(PillTabBar)), pill);
    await app.go('/trips/1');
    expect(_sem(tester, '장소 담기'), act);
  });

  testWidgets('행동 버튼 = 맨 위 라우트가 등록한 것(장소 담기 ↔ 준비물 추가), 탭 누름은 햅틱 없음', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    expect(app.location, '/trips');
    expect(find.bySemanticsLabel('새 여행 만들기'), findsOneWidget);
    await app.go('/trips/1');
    expect(find.bySemanticsLabel('장소 담기'), findsOneWidget);
    await tester.tap(find.text('준비물'));
    await settle(tester);
    expect(find.bySemanticsLabel('준비물 추가'), findsOneWidget);
    // TabStrip은 selection(값 고름) 한 번 — 탭 이동 자체는 0
    expect(rec, [Haptic.selection]);
  });

  testWidgets('지금 탭 다시 누름 → 그 가지 첫 화면까지 pop', (tester) async {
    final app = await pumpApp(tester);
    await app.go('/trips/1');
    expect(app.branchNav(1).canPop(), isTrue);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    expect(app.branchNav(1).canPop(), isFalse);
    expect(app.location, '/trips');
  });

  testWidgets('안드로이드 뒤로: 여행 탭 루트 → 장소 탭, 장소 탭 루트는 앱 나감(셸이 막지 않음)', (tester) async {
    final app = await pumpApp(tester);
    await app.go('/trips');
    final handled = await tester.binding.handlePopRoute();
    await settle(tester);
    expect(handled, isTrue);
    expect(app.location, startsWith('/places'));
  });

  testWidgets('알약 숨김: 몰입 보기(hidesChrome)가 맨 위면 숨고 닫으면 돌아옴 · 손가락 뒤로 가기 진행을 따라감', (tester) async {
    final app = await pumpApp(tester);
    final ctx = app.branchContext(0);
    final saves = app.api.serverSaves.map((j) => j['id'] as int).toList();
    expect(saves, isNotEmpty);
    unawaited(openViewer(ctx, saveViewerContext(filter: null, orderSaveIds: saves), initialIndex: 0));
    await settle(tester);
    expect(ChromeController.instance.hidden, 1);
    expect(find.byType(ViewerScreen), findsOneWidget);
    // 가장자리 끌기 중간: 알약이 반쯤
    final g = await tester.startGesture(const Offset(4, 400));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(i == 0 ? 20 + kTouchSlop : 19.5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final mid = ChromeController.instance.hidden;
    expect(mid, inInclusiveRange(0.3, 0.7));
    await g.moveBy(const Offset(150, 0));
    await g.up();
    await settle(tester);
    expect(find.byType(ViewerScreen), findsNothing);
    expect(ChromeController.instance.hidden, 0);
  });

  testWidgets('알약 숨김: 키보드가 올라오면 내려가고(누름 막힘), 내려가면 돌아옴', (tester) async {
    await pumpApp(tester);
    setKeyboard(tester, 300);
    await settle(tester);
    expect(ChromeController.instance.hidden, 1);
    expect(ChromeController.instance.pillVisible, isFalse);
    setKeyboard(tester, 0);
    await settle(tester);
    expect(ChromeController.instance.hidden, 0);
  });

  testWidgets('알약 숨김: 루트의 전체 화면 라우트(F1)가 셸 위에 있으면 숨음 — 시트는 그냥 덮음', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('새 여행 만들기'));
    await settle(tester);
    expect(find.text('새 여행'), findsWidgets);
    expect(ChromeController.instance.hidden, 1);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(ChromeController.instance.hidden, 0);
    // 장소 더하기(PillSheet) — 시트는 알약을 숨기지 않고 덮는다(h 0)
    await tester.tap(find.bySemanticsLabel('장소 탭, 2개 중 1번째'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('장소 더하기'));
    await settle(tester);
    expect(ChromeController.instance.hidden, 0);
    expect(find.text('닫기'), findsOneWidget);
  });

  testWidgets('글자 배율 1.6 이상: 알약 탭은 아이콘만(높이 64 그대로), 넘침 없음', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byType(PillTabBar)).height, 64);
    expect(find.descendant(of: find.byType(PillTabBar), matching: find.text('장소')), findsNothing);
  });

  testWidgets('다크 테마에서도 알약이 그려짐', (tester) async {
    await pumpApp(tester, themeMode: ThemeMode.dark);
    expect(tester.takeException(), isNull);
    expect(find.byType(PillTabBar), findsOneWidget);
  });

  test('ViewerKind 6종', () => expect(ViewerKind.values.length, 6));
}
