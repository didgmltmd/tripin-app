// 시험 빌드 진단 기록. 실기기(TestFlight)에서만 나고 위젯 시험으로 재현되지 않는 문제의 원인을 잡으려고 둔다
// (2026-12-09 빌드 2 보고: (a) 가입 뒤 키보드가 다음 화면으로 따라옴 · (b) 서버엔 저장됐는데 장소 목록이 실시간으로 안 바뀜).
// - 켜짐: Env.diagnostics(TRIPIN_DIAG — 기본은 TestFlight 'beta' 빌드만). 꺼져 있으면 아무것도 쌓지 않는다.
// - 쌓는 것: 최근 [DiagLog.capacity]건의 사건(시각은 AppClock). 폴러 회차 결과(data/poll/poller.dart — 상태가 바뀔 때·오류·반영),
//   키보드 오르내림·글 입력 포커스·라우트 바뀜(platform/keyboard_diag.dart · app/route_watch.dart).
// - 보는 곳: 설정 > 개발 > 진단(features/settings/diagnostics_sheet.dart) — [복사]로 붙여 보낸다.
// - 개인 정보: 주소는 경로만 남긴다(질의 문자열 — 링크·초대 토큰 — 은 남기지 않음). 입력한 글자는 남기지 않는다.
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../config/env.dart';
import 'clock.dart';

/// 진단 사건 하나
@immutable
class DiagEvent {
  const DiagEvent(this.at, this.tag, this.text);

  final DateTime at;

  /// 'poll' · 'kb' · 'focus' · 'route' · 'app'
  final String tag;
  final String text;
}

abstract final class DiagLog {
  /// 남기는 사건 수(오래된 것부터 버림)
  static const int capacity = 300;

  static bool? _debugEnabled;

  /// 기록이 켜져 있는지(Env.diagnostics, 시험은 [debugEnabled]로 바꿈)
  static bool get enabled => _debugEnabled ?? Env.diagnostics;

  /// 시험 전용: 켬/끔을 바꿔 끼운다(null이면 빌드 값)
  @visibleForTesting
  static set debugEnabled(bool? v) => _debugEnabled = v;

  static final ListQueue<DiagEvent> _events = ListQueue<DiagEvent>();

  /// 사건이 더해질 때마다 1씩 오름(진단 화면이 다시 그림)
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// 사건 하나를 남긴다(꺼져 있으면 무시)
  static void add(String tag, String text) {
    if (!enabled) return;
    _events.addLast(DiagEvent(AppClock.now(), tag, text));
    while (_events.length > capacity) {
      _events.removeFirst();
    }
    changes.value++;
  }

  /// 오래된 것 → 최근 것
  static List<DiagEvent> get events => List.unmodifiable(_events);

  /// 모두 비움(시험·진단 화면 [비우기])
  static void clear() {
    _events.clear();
    changes.value++;
  }
}

/// 진단 글의 시각('13:05:09.120' — 날짜는 빼고 밀리초까지)
String diagTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.${t.millisecond.toString().padLeft(3, '0')}';
}

/// 주소를 진단에 남길 모양으로: 경로만(질의 문자열에 링크·초대 토큰이 있을 수 있음)
String diagPath(Uri? uri) {
  if (uri == null) return '-';
  final p = uri.path.isEmpty ? '/' : uri.path;
  return uri.hasQuery ? '$p?…' : p;
}
