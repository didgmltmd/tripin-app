// 앱 앞/뒤(명세 §2.3 lifecycle.dart · §4.9 · §7 G): resumed → 폴러 앞(즉시 1회 — 글 입력 중이어도 돎) + 세션 확인,
// 그 밖(inactive·hidden·paused) → 폴러 멈춤.
// F4의 연결 코드 즉시 확인은 F4의 PollTask가 같은 폴러 규칙으로 한다(setForeground(true)가 모든 작업을 즉시 한 번 돌림).
// 진행 중인 비행의 점프(AppLifecycleState.inactive)는 FlightHost가 스스로 본다.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';

class LifecycleBridge {
  LifecycleBridge(this._container) {
    _listener = AppLifecycleListener(onStateChange: onState);
  }

  final ProviderContainer _container;
  late final AppLifecycleListener _listener;

  /// 상태 하나를 처리(시험도 부름)
  void onState(AppLifecycleState s) {
    final poller = _container.read(pollerProvider);
    if (s == AppLifecycleState.resumed) {
      poller.setForeground(true);
      unawaited(_container.read(sessionProvider.notifier).refresh());
    } else {
      poller.setForeground(false);
    }
  }

  void dispose() => _listener.dispose();
}
