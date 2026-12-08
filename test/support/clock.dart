// 시험 시계: 앱 시계 하나(lib/util/clock.dart AppClock)에 고정 시각을 넣는다. flutter_test_config가 모든 시험에 넣는다.
// - kTestNow = 2026-12-08 12:00(기기 현지 시각 = 한국 시각). 골든을 처음 찍은 날이라, 날짜에 기대는 그림(D-day·달력·남은 시간)이 날마다 같다.
// - 위젯 시험(testWidgets) 안에서는 가짜 시간(pump·타이머)만큼 흐른다: kTestNow + 이 시험의 가짜 시계가 시작부터 흐른 시간
//   → 5초 번쩍임 창·1초 넘김·300ms 햅틱 창·SM3 120ms가 기기 부하와 상관없이 가짜 시간으로만 판단된다.
//   flutter_test는 위젯 시험마다 가짜 시계를 새로 만들고 늘 같은 시각에서 시작하므로(_kFakeClockStart), 시험마다 kTestNow에서 다시 시작한다.
//   상태(시험마다 비워야 할 시작 시각)를 두지 않아서, 앞 시험이 흘린 시간이 다음 시험으로 새지 않는다.
// - 순수 test()와 setUp(위젯 시험의 가짜 시계가 시작되기 전)에서는 kTestNow 그대로(흐르지 않음).
// - 한 시험만 다른 시각이 필요하면 fixClock(시각) — 끝나면 시험 시계로 돌아간다.
// - 실서버 시험(TRIPIN_LIVE)은 서버가 준 실제 시각(연결 코드 만료 등)과 비교하므로 넣지 않는다(flutter_test_config).
// 이 성질들은 test/widget/test_clock_test.dart가 직접 잰다.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/util/clock.dart';

/// 시험의 '지금'(2026-12-08 12:00, 현지 시각)
final kTestNow = DateTime(2026, 12, 8, 12);

/// flutter_test가 위젯 시험마다 새로 만드는 가짜 시계의 시작 시각
/// (AutomatedTestWidgetsFlutterBinding.runTest: `fakeAsync.getClock(DateTime.utc(2015))`).
/// Flutter를 올려 이 값이 바뀌면 test_clock_test의 '시작은 kTestNow'가 실패한다.
final _kFakeClockStart = DateTime.utc(2015);

/// 시험 시계: 위젯 시험 안이면 kTestNow + 그 시험에서 흐른 가짜 시간, 밖이면 kTestNow
DateTime testClockNow() {
  if (BindingBase.debugBindingType() != null) {
    final b = WidgetsBinding.instance;
    if (b is AutomatedTestWidgetsFlutterBinding && b.inTest) {
      return kTestNow.add(b.clock.now().difference(_kFakeClockStart));
    }
  }
  return kTestNow;
}

/// 모든 시험 앞단(flutter_test_config): 앱 시계를 시험 시계로 바꾸고, 시험마다 다시 넣는다(fixClock 없이 바꾼 시험이 있어도 새지 않게).
void installTestClock() {
  AppClock.debugNow = testClockNow;
  setUp(() => AppClock.debugNow = testClockNow);
}

/// 이 시험만 다른 시각(now가 함수면 그대로 — 흐르는 시계도 가능). 끝나면 시험 시계로.
void fixClock(DateTime Function() now) {
  AppClock.debugNow = now;
  addTearDown(() => AppClock.debugNow = testClockNow);
}
