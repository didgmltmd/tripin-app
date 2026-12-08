// 화면 끝 시트·플레이어 골든(2026-12-08, 로드맵 부록 A ⑤): 390×844 · 배율 3 · 아래 안전 영역(홈 표시줄) 34로 그린다.
// - 플레이어 로딩(라이트·다크): 실측 전 같은 높이 뼈대(포스터 + 머리·바닥 막대 + RouteLoader + 단계 글), 바닥 [인스타에서 열기]는 홈 표시줄 위
// - 플레이어 실패: 같은 상자 크기에서 '여기서 재생할 수 없어요' + [인스타에서 열기]
// - 화면 끝 판 + CtaBar: 면은 화면 끝까지, 바닥 줄은 안전 영역 위에서 끝남(34를 두 번 더하지 않음)
@Tags(['golden'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/viewer/player_sheet.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/theme/tokens.dart';
import 'package:tripin/ui/widgets/buttons.dart';
import 'package:tripin/ui/widgets/cta_bar.dart';

import '../support/golden.dart';
import '../support/samples.dart';

Future<BuildContext> _host(WidgetTester tester, {bool dark = false}) async {
  setPhone(tester); // 390×844, 위 47 · 아래 34
  late BuildContext ctx;
  await tester.pumpWidget(goldenApp(Builder(builder: (c) {
    ctx = c;
    return const SizedBox.expand();
  }), dark: dark));
  return ctx;
}

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

void main() {
  setUp(() => PlayerBody.debugPretendWebView = true);
  tearDown(() => PlayerBody.debugPretendWebView = false);

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('플레이어 로딩(아래 안전 영역 34) $tag', (tester) async {
      final ctx = await _host(tester, dark: dark);
      unawaited(showPlayerSheet(ctx, fixtureSaves().first));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await _shot(tester, 'player_sheet_loading_$tag');
      await tester.pump(kPlayerTimeout);
    });
  }

  testWidgets('플레이어 실패(임베드 불가) — 같은 상자 크기', (tester) async {
    final ctx = await _host(tester);
    unawaited(showPlayerSheet(ctx, fixtureSaves().first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    tester.state<PlayerBodyState>(find.byType(PlayerBody)).onEmbedReport(jsonEncode({'vw': 300, 'h': 0, 'noMedia': true}));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, 'player_sheet_failed_light');
  });

  testWidgets('화면 끝 판 + CtaBar(아래 안전 영역 34)', (tester) async {
    final ctx = await _host(tester);
    unawaited(showAppSheet<void>(
      ctx,
      title: '규카츠 모토무라',
      height: const SheetHeight.fraction(0.92),
      showClose: true,
      body: (c) => const Padding(padding: EdgeInsets.all(T.gutter), child: Text('본문은 홈 표시줄 위에서 끝나요.')),
      footer: CtaBar(children: [TButton('확인', full: true, onPressed: () {})]),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await _shot(tester, 'edge_sheet_cta_light');
  });
}
