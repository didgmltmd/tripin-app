// 앱 시계 하나. 화면·모델·포매터가 읽는 '지금'(D-day·달력·남은 시간·'n분 전')과 앱 안의 시간 간격
// (화면 동작의 시간 창·기다림, 캐시 수명, 재시도 간격, 플랫폼 재전송 거르기)은 모두 여기서 잰다.
// - 왜: 화면이 DateTime.now()를 직접 읽으면 날이 바뀔 때마다 골든이 깨진다(D-7 → D-8). Stopwatch·DateTime.now로 간격을 재면
//   위젯 시험에서 실제 시간(기기 부하)이 가짜 시간(pump·타이머)에 섞여 시간축 골든이 흔들린다. 시험은 이 한 곳에 고정 시각을 넣는다
//   (test/support/clock.dart — flutter_test_config가 모든 시험에 넣음, 위젯 시험 안에서는 가짜 시간만큼 흐름). 앱에서는 실제 시계 그대로다.
// - 간격 재기: 시작 시각을 now()로 받아 두고 within(창 안인지)·remaining(창이 끝날 때까지 남은 시간)으로 잰다(Stopwatch 대신).
// - 왜 Riverpod provider가 아닌가: dday·ago 같은 순수 포매터와 정적 도우미(Haptics·PlacesBridge·DoneHandoff)도 읽어야 해서 ref가 없다.
// - 왜 package:clock이 아닌가: 바꿔 끼울 함수 하나면 되므로 새 의존성을 들이지 않는다.
// - lib/ 안에서 실제 시계(DateTime.now·DateTime.timestamp·Stopwatch·Timeline.now)를 직접 읽는 것은 test/unit/no_raw_style_test.dart가 막는다.
//   앱 밖의 실제 시각(서버가 준 만료 시각·OS 파일 시각)과 비교하거나 앱을 다시 켜도 남는 시각만 그 시험의 허용 목록에 파일별 개수·이유와 함께 둔다.
import 'package:flutter/foundation.dart';

abstract final class AppClock {
  static DateTime Function() _now = DateTime.now;

  /// 지금
  static DateTime now() => _now();

  /// 지금(epoch ms)
  static int nowMs() => _now().millisecondsSinceEpoch;

  /// since부터 지금까지가 window보다 짧은지(since가 없으면 false). remaining(since, window) > 0과 같다.
  /// 시계가 뒤로 갔으면(기기 시각을 바꿈·시험마다 처음 시각으로 돌아감) 창이 끝난 것으로 본다 — 뒤로 간 만큼 창이 길어지지 않게.
  static bool within(DateTime? since, Duration window) => remaining(since, window) > Duration.zero;

  /// since에서 시작한 window가 끝날 때까지 남은 시간(0 ~ window). since가 없거나 창이 끝났으면 0.
  /// within과 같은 규칙: 시계가 뒤로 갔으면 끝난 것(0).
  static Duration remaining(DateTime? since, Duration window) {
    if (since == null) return Duration.zero;
    final d = now().difference(since);
    if (d.isNegative || d >= window) return Duration.zero;
    return window - d;
  }

  /// 시험 전용: 시계를 바꿔 끼운다(null이면 실제 시계).
  @visibleForTesting
  static set debugNow(DateTime Function()? now) => _now = now ?? DateTime.now;
}
