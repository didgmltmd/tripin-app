// F-c 골든(명세 §10.7): 앱 전체(390×844 · 배율 3)로 알약 셸·떠 있는 시트·확인·입력·PillSheet(변신 시간축)·⋯ 메뉴·미리보기·상태 화면을 찍는다.
// 화면 작업자는 같은 꼴(pumpApp → 열기 → shotGolden)로 자기 화면 골든을 더한다.
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/features/auth/login_sheet.dart';
import 'package:tripin/ui/icons/tripin_icon.dart';
import 'package:tripin/ui/sheets/confirm_sheet.dart';
import 'package:tripin/ui/sheets/pill_menu.dart';
import 'package:tripin/ui/sheets/preview_menu.dart';
import 'package:tripin/ui/sheets/prompt_sheet.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

void main() {
  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    final mode = dark ? ThemeMode.dark : ThemeMode.light;

    testWidgets('셸(장소 탭 루트 + 알약) $tag', (tester) async {
      await pumpApp(tester, themeMode: mode);
      await _shot(tester, 'fc_shell_places_$tag');
    });

    testWidgets('A2 로그인 시트 $tag', (tester) async {
      final app = await pumpApp(tester, loggedIn: false, themeMode: mode);
      unawaited(showLoginSheet(app.rootContext, LoginReason.view));
      await tester.pumpAndSettle();
      await _shot(tester, 'fc_login_sheet_$tag');
    });

    // 같은 시트의 닉네임 단계(높이 그대로 — 키보드 없이 그린 모습)
    testWidgets('A2 닉네임 단계 $tag', (tester) async {
      final app = await pumpApp(tester, loggedIn: false, themeMode: mode);
      unawaited(showLoginSheet(app.rootContext, LoginReason.view));
      await tester.pumpAndSettle();
      await chooseNickname(tester);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _shot(tester, 'fc_login_nickname_$tag');
    });

    testWidgets('확인 시트 $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      unawaited(showConfirmSheet(app.rootContext, title: '로그아웃할까요?', sub: '닉네임 계정은 로그아웃하면 다시 들어올 수 없어요.', confirm: '로그아웃', danger: true));
      await tester.pumpAndSettle();
      await _shot(tester, 'fc_confirm_sheet_$tag');
    });

    testWidgets('PillSheet(알약 + 에서) $tag', (tester) async {
      await pumpApp(tester, themeMode: mode);
      await tester.tap(find.bySemanticsLabel('장소 더하기'));
      await tester.pumpAndSettle();
      await _shot(tester, 'fc_pill_sheet_$tag');
    });

    testWidgets('⋯ 메뉴(알약 위) $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      await app.go('/trips/1');
      unawaited(showPillMenu(app.rootContext, entries: [
        const MenuHeader('도쿄 먹방 3박 4일'),
        MenuAction(TI.info, '여행 정보', () {}),
        for (final id in tripMenuSoon(true)) MenuSoon(id),
      ]));
      await tester.pumpAndSettle();
      await _shot(tester, 'fc_pill_menu_$tag');
    });
  }

  testWidgets('입력 시트(키보드 336)', (tester) async {
    final app = await pumpApp(tester);
    unawaited(showPromptSheet(app.rootContext, title: '어떤 장소인가요?', sub: '가게 이름과 지점을 적어 주세요.', label: '장소 이름', placeholder: '예) 규카츠 모토무라 시부야점', initial: '규카츠 모토무라', max: 60, warning: '이름을 바꾸면 위치를 다시 찾아요. 못 찾으면 지도에서 빠질 수 있어요.'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await _shot(tester, 'fc_prompt_sheet_keyboard');
  });

  testWidgets('PillSheet 변신 시간축 0 · 120 · 240 · 420ms', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('장소 더하기'));
    await tester.pump();
    await _shot(tester, 'fc_pill_sheet_t000');
    await tester.pump(const Duration(milliseconds: 120));
    await _shot(tester, 'fc_pill_sheet_t120');
    await tester.pump(const Duration(milliseconds: 120));
    await _shot(tester, 'fc_pill_sheet_t240');
    await tester.pump(const Duration(milliseconds: 180));
    await _shot(tester, 'fc_pill_sheet_t420');
    await tester.pumpAndSettle();
  });

  testWidgets('미리보기 메뉴', (tester) async {
    final app = await pumpApp(tester);
    unawaited(showPreviewMenu(
      app.rootContext,
      preview: const ColoredBox(color: Color(0xFFF26B3A)),
      from: const Rect.fromLTWH(20, 200, 169, 300),
      entries: [MenuAction(TI.tabTrips, '여행에 담기', () {}), MenuAction(TI.map, '지도에서 보기', () {}), const MenuSoon(SoonId.saveDelete)],
    ));
    await tester.pumpAndSettle();
    await _shot(tester, 'fc_preview_menu');
  });

  for (final k in ['offline', 'tripNotFound', 'unknownRoute', 'linkUsed']) {
    testWidgets('상태 화면 $k', (tester) async {
      final app = await pumpApp(tester);
      await app.push('/status/$k');
      await tester.pump(const Duration(seconds: 2));
      await _shot(tester, 'fc_status_$k');
    });
  }

  testWidgets('오프라인 띠(위 바 아래) — 여행 상세 틀', (tester) async {
    final app = await pumpApp(tester);
    app.api.offlineMode = true;
    app.api.offline.set(true);
    await app.go('/trips/1');
    await _shot(tester, 'fc_offline_trip');
  });
}
