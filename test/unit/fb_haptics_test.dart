// 햅틱 규칙(명세 §8.4): 300ms 안 두 번째 버림 · heavy 뒤 success 한 쌍 · 한 동작 최대 3번 · 기록 모드.
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/platform/haptics.dart';

import '../support/clock.dart';

void main() {
  late DateTime now;
  late List<Haptic> rec;
  setUp(() {
    now = DateTime(2026, 12, 8, 12);
    rec = [];
    Haptics.debugRecord = rec;
    fixClock(() => now);
    Haptics.debugReset();
  });
  tearDown(() {
    Haptics.debugRecord = null;
    Haptics.debugReset();
  });

  test('300ms 안의 두 번째 진동은 버린다(종류 무관)', () {
    expect(Haptics.selection(), isTrue);
    now = now.add(const Duration(milliseconds: 120));
    expect(Haptics.light(), isFalse);
    now = now.add(const Duration(milliseconds: 179));
    expect(Haptics.selection(), isFalse);
    now = now.add(const Duration(milliseconds: 300));
    expect(Haptics.medium(), isTrue);
    expect(rec, [Haptic.selection, Haptic.medium]);
  });

  test('시계가 뒤로 가면(기기 시각 변경) 창이 끝난 것 — 뒤로 간 만큼 진동이 막히지 않음', () {
    expect(Haptics.selection(), isTrue);
    now = now.subtract(const Duration(minutes: 1));
    expect(Haptics.light(), isTrue, reason: '뒤로 간 시계를 300ms 창 안으로 보면 1분 넘게 진동이 막힘');
    now = now.add(const Duration(milliseconds: 100));
    expect(Haptics.selection(), isFalse, reason: '새 시각 기준 300ms 창은 그대로');
    now = now.add(const Duration(milliseconds: 200));
    expect(Haptics.medium(), isTrue);
    expect(rec, [Haptic.selection, Haptic.light, Haptic.medium]);
  });

  test('heavy 뒤 80ms success는 도장 한 쌍으로 허용(한 번만)', () {
    Haptics.heavy();
    now = now.add(const Duration(milliseconds: 80));
    expect(Haptics.success(), isTrue);
    now = now.add(const Duration(milliseconds: 40));
    expect(Haptics.success(), isFalse);
    expect(rec, [Haptic.heavy, Haptic.success]);
  });

  test('HapticRun — 한 동작에 최대 3번', () {
    final run = HapticRun();
    for (var i = 0; i < 6; i++) {
      run.fire(Haptic.selection);
      now = now.add(const Duration(milliseconds: 320));
    }
    expect(run.count, 3);
    expect(rec.length, 3);
  });

  test('기록 모드에서는 기기로 보내지 않고 쌓기만 한다', () {
    Haptics.warning();
    expect(rec.single, Haptic.warning);
  });
}
