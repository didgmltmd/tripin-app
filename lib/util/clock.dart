// 앱 시계 하나. 화면·모델·포매터가 읽는 '지금'(D-day·달력·남은 시간·'n분 전'·화면 동작의 시간 창)은 모두 여기서 온다.
// - 왜: 화면이 DateTime.now()를 직접 읽으면 날이 바뀔 때마다 골든이 깨진다(D-7 → D-8). 시험은 이 한 곳에 고정 시각을 넣는다
//   (test/support/clock.dart — flutter_test_config가 모든 시험에 넣음). 앱에서는 실제 시계 그대로다.
// - 왜 Riverpod provider가 아닌가: dday·ago 같은 순수 포매터와 정적 도우미(Haptics·PlacesBridge·DoneHandoff)도 읽어야 해서 ref가 없다.
// - 왜 package:clock이 아닌가: 바꿔 끼울 함수 하나면 되므로 새 의존성을 들이지 않는다.
// - lib/ 안에서 DateTime.now를 직접 쓰는 것은 test/unit/no_raw_style_test.dart가 막는다. 실제 시계가 맞는 곳(캐시 수명·쿠키 만료·
//   파일 시각·플랫폼 재전송 거르기)만 그 시험의 허용 목록에 이유와 함께 둔다.
import 'package:flutter/foundation.dart';

abstract final class AppClock {
  static DateTime Function() _now = DateTime.now;

  /// 지금
  static DateTime now() => _now();

  /// 지금(epoch ms)
  static int nowMs() => _now().millisecondsSinceEpoch;

  /// since부터 지금까지가 window보다 짧은지(since가 없으면 false).
  /// 시계가 뒤로 갔으면(기기 시각을 바꿈·시험마다 처음 시각으로 돌아감) 창이 끝난 것으로 본다 — 뒤로 간 만큼 창이 길어지지 않게.
  static bool within(DateTime? since, Duration window) {
    if (since == null) return false;
    final d = now().difference(since);
    return !d.isNegative && d < window;
  }

  /// 시험 전용: 시계를 바꿔 끼운다(null이면 실제 시계).
  @visibleForTesting
  static set debugNow(DateTime Function()? now) => _now = now ?? DateTime.now;
}
