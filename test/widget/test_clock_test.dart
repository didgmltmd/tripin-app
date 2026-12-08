// 시험 시계 하네스(test/support/clock.dart)의 성질을 직접 잰다 — '날짜 골든이 통과한다'는 간접 증거만으로는
// 시간이 흐르지 않거나, 앞 시험의 시간이 새거나, 순수 test()에서 흐르는 고장을 잡지 못한다(날짜는 그대로라 골든은 통과).
// 시험 순서에 기대는 확인이 있다(한 파일 안의 시험은 적힌 순서대로 돈다).
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/util/clock.dart';

import '../support/clock.dart';

void main() {
  test('바인딩 전 순수 test(): kTestNow', () {
    expect(AppClock.now(), kTestNow);
  });

  // 이 파일의 첫 위젯 시험이 늦게 처음 읽는다 — 첫 읽기를 기준으로 삼거나 그 기준이 다음 시험으로 새면 아래 시험들이 어긋난다.
  testWidgets('처음 읽기가 늦어도 기준은 시험 시작(첫 읽기 시각이 아님)', (tester) async {
    await tester.pump(const Duration(seconds: 2));
    expect(AppClock.now(), kTestNow.add(const Duration(seconds: 2)));
  });

  testWidgets('위젯 시험: 시작은 kTestNow, pump·타이머의 가짜 시간만큼 흐름, 실제 시간은 섞이지 않음', (tester) async {
    expect(AppClock.now(), kTestNow);
    await tester.pump(const Duration(seconds: 5));
    expect(AppClock.now(), kTestNow.add(const Duration(seconds: 5)));

    DateTime? fired;
    Timer(const Duration(milliseconds: 300), () => fired = AppClock.now());
    await tester.pump(const Duration(milliseconds: 299));
    expect(fired, isNull);
    await tester.pump(const Duration(milliseconds: 1));
    final at = kTestNow.add(const Duration(seconds: 5, milliseconds: 300));
    expect(fired, at);

    sleep(const Duration(milliseconds: 30)); // 실제 시간만 흐름(기기 부하 흉내)
    expect(AppClock.now(), at, reason: '실제 시간이 앱 시계에 섞이면 시간축 골든이 기기 부하에 따라 흔들림');
  });

  testWidgets('다음 위젯 시험은 다시 kTestNow에서 시작(앞 시험이 흘린 5.3초가 남지 않음)', (tester) async {
    expect(AppClock.now(), kTestNow);
  });

  testWidgets('시간 창(AppClock.within)은 가짜 시간으로만 판단', (tester) async {
    final t0 = AppClock.now();
    sleep(const Duration(milliseconds: 20));
    expect(AppClock.remaining(t0, const Duration(milliseconds: 300)), const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 299));
    expect(AppClock.within(t0, const Duration(milliseconds: 300)), isTrue);
    await tester.pump(const Duration(milliseconds: 1));
    expect(AppClock.within(t0, const Duration(milliseconds: 300)), isFalse);
  });

  group('위젯 시험의 setUp', () {
    late DateTime inSetUp;
    setUp(() => inSetUp = AppClock.now());

    testWidgets('setUp은 가짜 시계 시작 전이라 kTestNow', (tester) async {
      expect(inSetUp, kTestNow);
      expect(AppClock.now(), kTestNow);
    });
  });

  test('위젯 시험 뒤의 순수 test(): kTestNow에 멈춰 있음(실제 시간이 흘러도)', () async {
    expect(AppClock.now(), kTestNow);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(AppClock.now(), kTestNow);
  });

  group('fixClock', () {
    test('이 시험만 다른 시각', () {
      fixClock(() => DateTime(2030, 1, 1));
      expect(AppClock.now(), DateTime(2030, 1, 1));
    });

    test('끝나면 시험 시계로 돌아감', () {
      expect(AppClock.now(), kTestNow);
    });

    test('fixClock 없이 debugNow를 바꾼 시험이 있어도', () {
      AppClock.debugNow = () => DateTime(2031, 1, 1);
      expect(AppClock.now(), DateTime(2031, 1, 1));
    });

    testWidgets('다음 시험에는 새지 않음(모든 시험 앞에서 다시 넣음)', (tester) async {
      expect(AppClock.now(), kTestNow);
    });
  });
}
