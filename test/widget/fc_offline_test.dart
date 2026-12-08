// G 전역(명세 §7 G): 오프라인 띠는 지금 화면의 위 바 바로 아래(버튼을 덮지 않음), 다시 연결되면 토스트 '다시 연결됐어요'(햅틱 없음),
// 바가 없는 화면(X)은 위 안전 영역 바로 아래. 글자 배율 상한 2.0.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/copy.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/places/places_screen.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/ui/widgets/offline_band.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';
import '../support/golden.dart';

void main() {
  testWidgets('오프라인: F4(←)·T4(← ⋯)·V1(←)·R3(←)의 위 바 버튼이 띠에 막히지 않고 띠와 겹치지 않음', (tester) async {
    final app = await pumpApp(tester);
    app.api.offlineMode = true; // 요청이 모두 연결 실패(응답이 와서 띠가 꺼지지 않게)
    app.api.offline.set(true);
    await settle(tester);
    // F4
    await app.push('/connect');
    expect(tester.getRect(find.byType(OfflineBand).last).height, 36);
    expect(tester.getRect(find.byType(OfflineBand).last).top, 47 + 56); // 위 바 바로 아래
    expectNotCoveredByBand(tester, find.bySemanticsLabel('뒤로').last);
    await tester.binding.handlePopRoute();
    await settle(tester);
    // T4
    await app.go('/trips/1');
    expectNotCoveredByBand(tester, find.bySemanticsLabel('뒤로').last);
    expectNotCoveredByBand(tester, find.bySemanticsLabel('여행 메뉴').last);
    // V1
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    unawaited(openViewer(app.branchContext(1), saveViewerContext(filter: null, orderSaveIds: [saves.first.id]), initialIndex: 0));
    await settle(tester);
    expectNotCoveredByBand(tester, find.bySemanticsLabel('뒤로').last);
  });

  testWidgets('X 상태 화면: 바가 없는 화면은 띠가 위 안전 영역 바로 아래(y 47)', (tester) async {
    final app = await pumpApp(tester);
    app.api.offlineMode = true;
    app.api.offline.set(true);
    await app.push('/status/server');
    final band = find.byType(OfflineBand).last;
    expect(tester.getRect(band).top, 47);
    expect(tester.getRect(band).height, 36);
  });

  testWidgets('다시 연결: 오프라인 → 온라인이 되는 순간 토스트 다시 연결됐어요(한 번)', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    app.api.offline.set(true);
    await tester.pump();
    expect(ToastController.instance.currentText, isNull);
    app.api.offline.set(false);
    await tester.pump();
    expect(ToastController.instance.currentText, kReconnectedText);
    expect(rec, isEmpty);
    await settle(tester);
  });

  testWidgets('앱 글자 배율 상한 2.0(시스템 3.0이어도)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    expect(MediaQuery.textScalerOf(tester.element(find.byType(PlacesScreen))).scale(10), 20);
  });
}
