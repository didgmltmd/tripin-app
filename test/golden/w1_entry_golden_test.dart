// W1 골든: S1 시작(시간축 0·200·400·800ms) · O1 온보딩 3장(끝 모습) + 장 1·3 시간축(0·200·400·800·1400ms). 라이트·다크.
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

/// 지금까지 흐른 시간에서 목표 ms까지 pump
Future<int> _to(WidgetTester tester, int now, int ms) async {
  if (ms > now) await tester.pump(Duration(milliseconds: ms - now));
  return ms;
}

void main() {
  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    final mode = dark ? ThemeMode.dark : ThemeMode.light;

    testWidgets('S1 시간축 $tag', (tester) async {
      await pumpApp(tester, loggedIn: false, themeMode: mode, settleFirst: false);
      var now = 0;
      for (final ms in [0, 200, 400, 800]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_s1_${ms}ms_$tag');
      }
      await settle(tester);
    });

    testWidgets('O1 장 1 시간축 + 끝 $tag', (tester) async {
      await pumpApp(tester, loggedIn: false, location: '/onboarding', themeMode: mode, settleFirst: false);
      await tester.pump();
      var now = 0;
      for (final ms in [0, 200, 400, 800, 1400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_o1_p1_${ms}ms_$tag');
      }
      await settle(tester);
    });

    testWidgets('O1 장 2·3 $tag', (tester) async {
      await pumpApp(tester, loggedIn: false, location: '/onboarding', themeMode: mode);
      await tester.fling(find.byType(PageView), const Offset(0, -400), 1200);
      await tester.pump();
      var now = 0;
      for (final ms in [400, 800]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_o1_p2_${ms}ms_$tag');
      }
      await settle(tester);
      await _shot(tester, 'w1_o1_p2_end_$tag');
      await tester.fling(find.byType(PageView), const Offset(0, -400), 1200);
      await tester.pump();
      now = 0;
      for (final ms in [200, 400, 800, 1400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_o1_p3_${ms}ms_$tag');
      }
      await settle(tester);
    });
  }
}
