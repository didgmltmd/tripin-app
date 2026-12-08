// 키보드·포커스·라우트 진단 기록(시험 빌드만 — util/diag_log.dart). 실기기 TestFlight 빌드 2 보고 (a) '가입 뒤 키보드가 다음 화면으로
// 따라옴'은 위젯 시험에서 재현되지 않았다(시험에서는 연결 화면에 글 입력도, 입력 연결도, 키보드도 남지 않음). 그래서 실기기에서
// 시간 순서를 남긴다: 키보드 오르내림(뷰 viewInsets — 실제 키보드 높이) · 글 입력 포커스 잡힘/풀림 · 라우트 바뀜(지금 주소 경로).
// '연결 화면에서 포커스=없음인데 키보드 올라옴'이면 Flutter 밖(iOS 입력 처리)의 문제, '포커스=글 입력'이면 앱 안에 남은 입력이다.
import 'package:flutter/widgets.dart';

import '../copy/diag_copy.dart';
import '../util/diag_log.dart';
import 'keyboard.dart';

class KeyboardDiag with WidgetsBindingObserver {
  KeyboardDiag._(this._where);

  static KeyboardDiag? _on;

  /// 켠다(진단이 꺼져 있으면 아무것도 안 함). where = 지금 주소 경로(질의 문자열 없이 — diagPath).
  static void install({required String Function() where}) {
    if (!DiagLog.enabled || _on != null) return;
    final d = KeyboardDiag._(where);
    _on = d;
    WidgetsBinding.instance.addObserver(d);
    FocusManager.instance.addListener(d._onFocus);
    d._kb = d._keyboardHeight();
    d._text = textFocused;
  }

  /// 끈다(앱 dispose·시험 정리)
  static void uninstall() {
    final d = _on;
    if (d == null) return;
    _on = null;
    WidgetsBinding.instance.removeObserver(d);
    FocusManager.instance.removeListener(d._onFocus);
  }

  /// 라우트가 바뀜(RouteWatch가 부름). nav = 'root' · 'branch0' …, what = push·pop·remove·replace.
  /// 라우트 이름(페이지 라우트는 matchedLocation — 경로만)을 함께 남긴다: 관찰자가 불리는 순간에는 라우터의 지금 주소가 아직 앞 화면일 수 있다.
  static void route(String nav, String what, Route<dynamic>? route) {
    final d = _on;
    if (d == null) return;
    final name = route?.settings.name;
    final label = name == null ? '' : ' ${diagPath(Uri.tryParse(name))}';
    DiagLog.add('route', '$nav $what ${route?.runtimeType ?? '-'}$label · ${d._state()}');
  }

  final String Function() _where;
  double _kb = 0;
  bool _text = false;

  double _keyboardHeight() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view == null) return 0;
    return view.viewInsets.bottom / view.devicePixelRatio;
  }

  String _state() {
    String where;
    try {
      where = _where();
    } on Object {
      where = '-';
    }
    final kb = _keyboardHeight();
    return '$where · ${textFocused ? kDiagFocusText : kDiagFocusNone} · ${kb > 0 ? '$kDiagKbUp ${kb.round()}' : kDiagKbDown}';
  }

  @override
  void didChangeMetrics() {
    final h = _keyboardHeight();
    final up = h > 0;
    if (up != (_kb > 0)) DiagLog.add('kb', '${up ? kDiagKbUp : kDiagKbDown} · ${_state()}');
    _kb = h;
  }

  void _onFocus() {
    final t = textFocused;
    if (t == _text) return;
    _text = t;
    DiagLog.add('focus', '${t ? kDiagTextFocus : kDiagTextBlur} · ${_state()}');
  }
}
