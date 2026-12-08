// 이 기기에만 두는 설정값(설정 화면 소유). 키 'tripin.settings.<이름>' — 서버로 보내지 않는다.
// - 키·기본값은 DeviceToggle 표 하나에 둔다. 설정 화면의 켬/끔 줄(ToggleItem)이 이 표를 가리킨다.
// - 저장소는 앱 기본 설정과 같은 Prefs(util/prefs.dart — 앱 시작 때 한 번 열어 두고 읽기는 동기). 그래서 설정 화면 첫 그림부터
//   저장된 값이 보이고, 읽기를 기다리거나 늦게 온 값과 겨룰 일이 없다. 시험은 Prefs.memory로 넣는다.
// - 쓰기: 누르는 즉시 화면 먼저(낙관적), 저장은 뒤에서.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart' show prefsProvider;

/// 켬/끔 설정 하나(저장 키·기본값)
enum DeviceToggle {
  /// 사용 기록 보내기 — 기본 켬(주인 결정 2026-12-08).
  /// 지금은 이 기기의 설정값으로만 저장한다. 사용 기록을 서버로 보내는 코드는 아직 없다
  /// (계측이 붙으면 그 코드가 이 값을 읽어, 꺼져 있으면 보내지 않는다).
  usageReport('tripin.settings.usageReport', defaultValue: true);

  const DeviceToggle(this.key, {required this.defaultValue});

  final String key;
  final bool defaultValue;
}

/// 지금 값(Prefs에서 동기로 읽음)
class DeviceSettings extends Notifier<Map<DeviceToggle, bool>> {
  @override
  Map<DeviceToggle, bool> build() {
    final prefs = ref.watch(prefsProvider);
    return {for (final t in DeviceToggle.values) t: prefs.setting(t.key, fallback: t.defaultValue)};
  }

  /// 지금 값
  bool valueOf(DeviceToggle t) => state[t] ?? t.defaultValue;

  /// 바꿈(화면 먼저, 저장은 뒤에서)
  void set(DeviceToggle t, bool on) {
    if (valueOf(t) == on) return;
    state = {...state, t: on};
    ref.read(prefsProvider).setSetting(t.key, on);
  }
}

final deviceSettingsProvider = NotifierProvider<DeviceSettings, Map<DeviceToggle, bool>>(DeviceSettings.new);
