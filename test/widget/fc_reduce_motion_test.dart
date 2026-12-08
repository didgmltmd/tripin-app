// 움직임 줄이기(명세 §8.6): 셸 탭 바꾸기·PillSheet·AppSheet·HeroFadeRoute가 150ms 페이드(또는 즉시)로 끝나고,
// 그 뒤 진행 중인 애니메이션이 없다(hasScheduledFrame == false). 손가락을 따라가는 끌기는 그대로.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/sheets/pill_sheet.dart';

import '../support/app_harness.dart';

Future<void> _done(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 160));
  await tester.pump(const Duration(milliseconds: 16));
}

void main() {
  testWidgets('움직임 줄이기: 탭·PillSheet·AppSheet·몰입 보기가 150ms 안에 끝 모습', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final app = await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await _done(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.bySemanticsLabel('장소 탭, 2개 중 1번째'));
    await _done(tester);
    await tester.tap(find.bySemanticsLabel('장소 더하기'));
    await _done(tester);
    expect(find.byType(PillCtaButton), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.byType(PillCtaButton));
    await _done(tester);
    expect(find.byType(PillCtaButton), findsNothing);
    unawaited(showAppSheet<void>(app.rootContext, title: '시트', height: const SheetHeight.fixed(300), body: (_) => const SizedBox()));
    await _done(tester);
    expect(tester.getRect(find.byType(AppSheetBody)).bottom, 802);
    expect(tester.binding.hasScheduledFrame, isFalse);
    Navigator.of(app.rootContext).pop();
    await _done(tester);
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [saves.first.id]), initialIndex: 0));
    await _done(tester);
    expect(find.byType(ViewerScreen), findsOneWidget);
    expect(ChromeController.instance.hidden, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
