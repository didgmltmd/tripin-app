// 덮인 화면의 폴링(명세 §4.9·§5.3): 여행 상세(PollScope trip(1) 5초) 위에 몸입 보기(opaque: false)가 덮이면 그 회차를 건너뛰고,
// 위 화면(saves 4초)은 돈다. 닫혀서 다시 보이면 그 키를 즉시 한 번 받는다. 시트(PopupRoute)가 위에 있을 때는 계속 돈다.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';

import '../support/app_harness.dart';

int _gets(AppHarness app, String path) => app.api.calls.where((c) => c.method == 'GET' && c.path == path).length;

void main() {
  testWidgets('덮이면 trip(1) 폴링을 건너뛰고, 다시 보이면 즉시 한 번', (tester) async {
    final app = await pumpApp(tester);
    await app.go('/trips/1');
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    unawaited(openViewer(app.branchContext(1), saveViewerContext(filter: null, orderSaveIds: [saves.first.id]), initialIndex: 0));
    await settle(tester);
    app.api.calls.clear();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(_gets(app, '/trips/1'), 0, reason: '덮인 여행 상세가 폴링함');
    expect(_gets(app, '/saves'), greaterThanOrEqualTo(2), reason: '위 화면(몰입 보기) 폴링이 돌아야 함');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(_gets(app, '/trips/1'), greaterThanOrEqualTo(1), reason: '다시 보일 때 즉시 한 번');
  });

  testWidgets('시트가 위에 있어도 폴링은 돈다(PopupRoute는 덮음이 아님)', (tester) async {
    final app = await pumpApp(tester);
    await app.go('/trips/1');
    unawaited(showAppSheet<void>(app.rootContext, title: '시트', height: const SheetHeight.fixed(300), body: (_) => const SizedBox()));
    await settle(tester);
    app.api.calls.clear();
    for (var i = 0; i < 11; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(_gets(app, '/trips/1'), greaterThanOrEqualTo(2));
  });
}
