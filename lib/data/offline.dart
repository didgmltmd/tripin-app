// 오프라인 상태(명세 §4.11). 켬 = 요청이 연결 실패로 끝남 · connectivity가 none. 끔 = 응답이 옴.
// connectivity가 none이 아닌 값으로 바뀌면 끄지 않고 '다시 연결 시도'(지금 화면 다시 받기 + 폴러 즉시 1회)를 알린다.
// 오프라인이 꺼지는 순간의 토스트 '다시 연결됐어요'는 화면 쪽(F)이 이 값을 구독해 띄운다(햅틱 없음).
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

class OfflineState extends ChangeNotifier implements ValueListenable<bool> {
  OfflineState({bool initial = false}) : _offline = initial;

  bool _offline;
  final _retry = <VoidCallback>{};
  StreamSubscription<List<ConnectivityResult>>? _sub;

  /// 지금 오프라인 띠를 보일지.
  bool get isOffline => _offline;

  @override
  bool get value => _offline;

  /// 상태를 바꾼다(같으면 아무것도 안 함).
  void set(bool on) {
    if (_offline == on) return;
    _offline = on;
    notifyListeners();
  }

  /// 다시 연결 시도 알림(connectivity가 살아남 · 오프라인이 꺼짐). 해제 함수를 돌려준다.
  VoidCallback onRetry(VoidCallback fn) {
    _retry.add(fn);
    return () => _retry.remove(fn);
  }

  void _emitRetry() {
    for (final fn in [..._retry]) {
      fn();
    }
  }

  /// connectivity_plus 신호를 붙인다(앱 시작 때 한 번). 시험은 stream을 직접 준다.
  void attachConnectivity([Stream<List<ConnectivityResult>>? stream]) {
    unawaited(_sub?.cancel());
    final s = stream ?? Connectivity().onConnectivityChanged;
    _sub = s.listen(handleConnectivity, onError: (Object _) {});
  }

  /// connectivity 결과 하나를 처리(시험에서도 부름).
  void handleConnectivity(List<ConnectivityResult> r) {
    final none = r.isEmpty || r.every((x) => x == ConnectivityResult.none);
    if (none) {
      set(true);
    } else if (_offline) {
      // 끄지 않는다: 다시 받기가 성공 응답을 받으면 ApiClient가 끈다.
      _emitRetry();
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }
}
