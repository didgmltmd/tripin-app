// 앱 시계(lib/util/clock.dart AppClock)의 시간 창 규칙: within·remaining의 없음·경계·시계가 뒤로 감.
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/util/clock.dart';

import '../support/clock.dart';

void main() {
  late DateTime now;
  setUp(() {
    now = DateTime(2026, 12, 8, 12);
    fixClock(() => now);
  });

  const w = Duration(milliseconds: 300);

  test('since가 없으면 창 밖(false · 남은 시간 0)', () {
    expect(AppClock.within(null, w), isFalse);
    expect(AppClock.remaining(null, w), Duration.zero);
  });

  test('시작한 순간은 창 안 — 남은 시간은 창 전체', () {
    expect(AppClock.within(now, w), isTrue);
    expect(AppClock.remaining(now, w), w);
  });

  test('경계: 창 길이보다 1µs 짧으면 안, 딱 창 길이면 끝', () {
    final since = now;
    now = since.add(w - const Duration(microseconds: 1));
    expect(AppClock.within(since, w), isTrue);
    expect(AppClock.remaining(since, w), const Duration(microseconds: 1));
    now = since.add(w);
    expect(AppClock.within(since, w), isFalse);
    expect(AppClock.remaining(since, w), Duration.zero);
    now = since.add(const Duration(hours: 1));
    expect(AppClock.within(since, w), isFalse);
    expect(AppClock.remaining(since, w), Duration.zero);
  });

  test('중간: 남은 시간 = 창 − 흐른 시간', () {
    final since = now;
    now = since.add(const Duration(milliseconds: 120));
    expect(AppClock.remaining(since, w), const Duration(milliseconds: 180));
  });

  test('시계가 뒤로 가면(기기 시각 변경·시험마다 처음 시각) 창이 끝난 것 — 뒤로 간 만큼 창이 길어지지 않음', () {
    final since = now;
    now = since.subtract(const Duration(milliseconds: 1));
    expect(AppClock.within(since, w), isFalse);
    expect(AppClock.remaining(since, w), Duration.zero);
    now = since.subtract(const Duration(days: 1));
    expect(AppClock.within(since, w), isFalse);
    expect(AppClock.remaining(since, w), Duration.zero);
  });

  test('길이 0인 창은 늘 끝', () {
    expect(AppClock.within(now, Duration.zero), isFalse);
    expect(AppClock.remaining(now, Duration.zero), Duration.zero);
  });

  test('within은 remaining > 0과 같다(여러 시각)', () {
    final since = now;
    for (final ms in [-5, -1, 0, 1, 150, 299, 300, 301, 10000]) {
      now = since.add(Duration(milliseconds: ms));
      expect(AppClock.within(since, w), AppClock.remaining(since, w) > Duration.zero, reason: '$ms ms');
    }
  });
}
