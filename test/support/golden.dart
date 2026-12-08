// 골든·위젯 시험 도우미(명세 §10.7). 390×844 · 기기 배율 3 · 라이트/다크.
// - goldenApp(child, dark:): 테마·한국어·토스트·비행 호스트를 갖춘 최소 앱(라우터 없이)
// - setPhone(tester, size:, dpr:): 화면 크기·배율 고정(끝나면 원래대로)
// - shotGolden(tester, finder, name): test/golden/goldens/<name>.png와 비교
// - recordHaptics(tester): Haptics.debugRecord를 켜고 시험 시계를 연결(끝나면 끔)
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/theme/theme.dart';
import 'package:tripin/ui/widgets/toast.dart';

const kPhone = Size(390, 844);

/// 화면 크기·배율 고정(addTearDown으로 되돌림)
void setPhone(WidgetTester tester, {Size size = kPhone, double dpr = 3, EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34)}) {
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  tester.view.padding = FakeViewPadding(top: padding.top * dpr, bottom: padding.bottom * dpr);
  tester.view.viewPadding = FakeViewPadding(top: padding.top * dpr, bottom: padding.bottom * dpr);
  addTearDown(tester.view.reset);
}

/// 최소 앱: 테마(라이트/다크)·한국어·ToastHost·FlightHost. home은 Scaffold로 감쌈(바탕 bg).
Widget goldenApp(
  Widget child, {
  bool dark = false,
  bool reduceMotion = false,
  double textScale = 1,
  bool scaffold = true,
}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? tripinDark : tripinLight,
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, w) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(disableAnimations: reduceMotion, textScaler: TextScaler.linear(textScale)),
          child: ToastHost(child: FlightHost(child: w!)),
        );
      },
      home: scaffold ? Scaffold(body: child) : child,
    );

/// 골든 비교(파일: test/golden/goldens/{name}.png)
Future<void> shotGolden(WidgetTester tester, Finder finder, String name) =>
    expectLater(finder, matchesGoldenFile('goldens/$name.png'));

/// 햅틱 기록 켜기(시험 시계 연결). 끝나면 끔.
List<Haptic> recordHaptics(WidgetTester tester) {
  final rec = <Haptic>[];
  Haptics.debugRecord = rec;
  Haptics.clockNow = () => tester.binding.clock.now();
  Haptics.debugReset();
  addTearDown(() {
    Haptics.debugRecord = null;
    Haptics.clockNow = DateTime.now;
    Haptics.debugReset();
  });
  return rec;
}

/// keep-all 글자(TripinText.keepAll — 낱말 이음 U+2060이 든 포스터 글씨·캡션·티켓 제목)까지 찾는 find.text
Finder findText(String s) => find.byWidgetPredicate((w) => w is Text && w.data != null && w.data!.replaceAll('\u2060', '') == s);
