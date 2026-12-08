// 햅틱 사전(명세 §8.4). 뜻 하나에 이름 하나 — 값을 고름·쓰기 결과·보이는 눌림이 없는 손동작의 인식에만 울린다.
// 화면 이동·시트·메뉴 열기·스크롤·페이지 멈춤·폴링 결과·연출 자체에는 울리지 않는다.
// 규칙(여기서 강제): ① 300ms 안의 두 번째 진동은 버림(종류 무관) — 단 heavy 뒤 80ms 안팎의 success 한 번은 도장 한 쌍으로 허용
//                   ② 한 동작 최대 3번은 [HapticRun]으로 센다 ③ 움직임 줄이기에서도 그대로 울림(결과 신호)
// iOS는 채널 'tripin/haptics'(ios/Runner/AppDelegate.swift 아래 TripinHaptics), 그 밖은 HapticFeedback 대체. 채널 실패는 조용히 무시.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum Haptic {
  /// 값을 고름(세그먼트·칩·일차·라디오·핀 고름·글쎄·취소·되돌리기·행 밀기 문턱 등)
  selection,

  /// 가벼운 쓰기 결과(복사·체크·좋아요·이름 확정·끝까지 밀어 삭제·빼기 성공·당겨서 새로 고침 문턱)
  light,

  /// 보이는 눌림이 없는 손동작의 인식(꾹 눌러 들어 올림·두 번 누름 핀) / 꼭 투표
  medium,

  /// 도장이 종이에 닿는 순간만
  heavy,

  /// 담기·만들기·참여·옮기기·연결·가입 성공
  success,

  /// 못 하는 동작·코드 만료
  warning,

  /// 쓰기 실패 되돌림·입력 오류 흔들기
  error,
}

abstract final class Haptics {
  static const _channel = MethodChannel('tripin/haptics');

  /// 시험 전용: null이 아니면 실제로 울린(규칙을 통과한) 이름을 여기에 쌓고 기기에는 보내지 않는다.
  static List<Haptic>? debugRecord;

  /// 시험이 바꿔 끼우는 시계(위젯 시험은 `() => tester.binding.clock.now()`)
  static DateTime Function() clockNow = DateTime.now;

  static DateTime? _last;
  static Haptic? _lastKind;
  static bool _pairUsed = false;

  /// 300ms 안의 두 번째 진동을 버리는 창
  static const window = Duration(milliseconds: 300);

  static bool selection() => fire(Haptic.selection);
  static bool light() => fire(Haptic.light);
  static bool medium() => fire(Haptic.medium);
  static bool heavy() => fire(Haptic.heavy);
  static bool success() => fire(Haptic.success);
  static bool warning() => fire(Haptic.warning);
  static bool error() => fire(Haptic.error);

  /// 규칙을 통과하면 울리고 true. 버려지면 false.
  static bool fire(Haptic h) {
    final now = clockNow();
    final last = _last;
    if (last != null && now.difference(last) < window) {
      // 도장 한 쌍: heavy 바로 뒤 success 한 번만
      final pair = _lastKind == Haptic.heavy && h == Haptic.success && !_pairUsed;
      if (!pair) return false;
      _pairUsed = true;
    } else {
      _pairUsed = false;
    }
    _last = now;
    _lastKind = h;
    final rec = debugRecord;
    if (rec != null) {
      rec.add(h);
      return true;
    }
    _send(h);
    return true;
  }

  /// 시험 사이에 상태를 비운다
  @visibleForTesting
  static void debugReset() {
    _last = null;
    _lastKind = null;
    _pairUsed = false;
  }

  static void _send(Haptic h) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final (String method, String? arg) = switch (h) {
        Haptic.selection => ('selection', null),
        Haptic.light => ('impact', 'light'),
        Haptic.medium => ('impact', 'medium'),
        Haptic.heavy => ('impact', 'rigid'),
        Haptic.success => ('notify', 'success'),
        Haptic.warning => ('notify', 'warning'),
        Haptic.error => ('notify', 'error'),
      };
      _channel.invokeMethod<void>(method, arg).catchError((Object _) {});
      return;
    }
    final Future<void> f = switch (h) {
      Haptic.selection => HapticFeedback.selectionClick(),
      Haptic.light => HapticFeedback.lightImpact(),
      Haptic.medium => HapticFeedback.mediumImpact(),
      Haptic.heavy => HapticFeedback.heavyImpact(),
      Haptic.success => HapticFeedback.mediumImpact(),
      Haptic.warning => HapticFeedback.heavyImpact(),
      Haptic.error => HapticFeedback.vibrate(),
    };
    f.catchError((Object _) {});
  }
}

/// 한 동작 안에서 최대 [max]번(기본 3)만 울린다 — 전광판 칸·그루터기 이빨처럼 눈금이 이어지는 곳.
class HapticRun {
  HapticRun({this.max = 3});

  final int max;
  int _count = 0;

  int get count => _count;

  bool fire(Haptic h) {
    if (_count >= max) return false;
    final ok = Haptics.fire(h);
    if (ok) _count++;
    return ok;
  }
}
