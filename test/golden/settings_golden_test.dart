// 설정 전체 화면 골든(390×844 · 배율 3): 맨 위(프로필·인스타 카드 + 앞 묶음) 라이트·다크, 맨 아래(약관·정보·로그아웃·계정 삭제) 라이트,
// '준비 중' 숨김(TRIPIN_SHOW_SOON=false — 로그인 수단·알림 묶음이 소제목째 빠지고, 닉네임 계정 경고는 프로필 카드 아래에 남은 모습) 라이트,
// 닉네임 계정 [로그아웃] → 막아 세우는 시트(기록 수 카드) 라이트·다크.
// 이름 = settings_<모습>_<light|dark>.
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/features/auth/sign_out.dart' show SignOutGuardBody;
import 'package:tripin/features/settings/profile_card.dart';
import 'package:tripin/features/settings/settings_copy.dart' show kSettingsAvatarLabel, kSettingsSignOut;
import 'package:tripin/features/settings/settings_screen.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import '../widget/w1_helpers.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

/// 장소 탭 아바타 → 설정(도장이 다 찍힌 끝 모습까지)
Future<void> _open(WidgetTester tester, ThemeMode mode) async {
  await pumpApp(tester, themeMode: mode);
  await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
  await settle(tester);
  expect(find.byType(SettingsScreen), findsOneWidget);
}

void main() {
  setUp(() {
    useQuietFrames();
    debugResetSettingsStamps();
  });
  tearDown(() => debugShowSoon = null);

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('설정 맨 위 $tag', (tester) async {
      await _open(tester, dark ? ThemeMode.dark : ThemeMode.light);
      await _shot(tester, 'settings_top_$tag');
    });
  }

  testWidgets('설정 맨 아래 light', (tester) async {
    await _open(tester, ThemeMode.light);
    await tester.drag(find.byType(SettingsScreen), const Offset(0, -4000));
    await settle(tester);
    await _shot(tester, 'settings_bottom_light');
  });

  // 닉네임 계정 [로그아웃] → '다시 들어올 수 없어요'(기록 수 카드 · 기본 [로그아웃 안 함] · 아래 [그래도 로그아웃])
  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('설정 로그아웃 막아 세우기 $tag', (tester) async {
      await _open(tester, dark ? ThemeMode.dark : ThemeMode.light);
      await tester.drag(find.byType(SettingsScreen), const Offset(0, -4000));
      await settle(tester);
      await tester.tap(find.text(kSettingsSignOut));
      await settle(tester);
      expect(find.byType(SignOutGuardBody), findsOneWidget);
      await _shot(tester, 'settings_signout_guard_$tag');
    });
  }

  testWidgets('설정 준비 중 숨김 light', (tester) async {
    debugShowSoon = false;
    await _open(tester, ThemeMode.light);
    await _shot(tester, 'settings_nosoon_light');
  });
}
