// 햅틱 예산(명세 §8.4 규칙 1 — 화면 이동·시트·메뉴 열기·페이지 넘김에는 울리지 않음). F의 틀·stub으로 잰다.
// 화면 작업자(W2)는 같은 시나리오를 실제 화면으로 haptics_budget_test에 더한다('T1 카드 열기 → V1 5장 → V2 → ⋯ → 닫기' 0회 등).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';

void main() {
  testWidgets('탭 바꾸기 · 몰입 보기 열기 → 5장 넘기기 → 장소 면 → ⋯ 메뉴 → 닫기 · 시트 열기: 햅틱 0회', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('장소 탭, 2개 중 1번째'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('장소 더하기'));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]);
    unawaited(openViewer(app.branchContext(0), ctx, initialIndex: 0));
    await settle(tester);
    for (var i = 0; i < 5; i++) {
      await tester.fling(find.byType(ViewerScreen), const Offset(0, -400), 1500);
      await settle(tester);
    }
    final v = tester.element(find.byType(ViewerScreen));
    unawaited(openPlaceFace(v, ctx, ViewerItem(save: saves.first)));
    await settle(tester);
    unawaited(showPlaceMenu(v, ctx, ViewerItem(save: saves.first)));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(rec, isEmpty);
  });
}
