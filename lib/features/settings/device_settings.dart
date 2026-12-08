// 이 기기에만 두는 설정값(설정 화면 소유). shared_preferences 키 'tripin.settings.<이름>' — 서버로 보내지 않는다.
// - 키·기본값은 DeviceToggle 표 하나에 둔다. 설정 화면의 켬/끔 줄(ToggleItem)이 이 표를 가리킨다.
// - 읽기: 처음 쓰일 때 한 번(openSettings가 끝날 때까지 기다림 → 설정 화면 첫 그림부터 저장된 값). 쓰기: 누르는 즉시(낙관적).
// - 앱 기본 설정(util/prefs.dart의 Prefs)과 같은 저장소(shared_preferences)를 쓰고, 키 이름 앞머리만 나눈다.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// 저장소(앱 = shared_preferences, 시험 = 메모리)
abstract class DeviceSettingsStore {
  /// 저장된 값(없거나 못 읽으면 null)
  Future<bool?> read(String key);
  Future<void> write(String key, bool value);
}

/// shared_preferences 저장소. 막힌 저장소(플러그인 없음·읽기 실패)는 조용히 기본값으로 — 이번 실행만 잃는다.
class SharedDeviceSettingsStore implements DeviceSettingsStore {
  const SharedDeviceSettingsStore();

  @override
  Future<bool?> read(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getBool(key);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, bool value) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(key, value);
    } on Object {
      // 막힌 저장소: 이번 실행만 잃음
    }
  }
}

/// 메모리 저장소(시험)
class MemoryDeviceSettingsStore implements DeviceSettingsStore {
  MemoryDeviceSettingsStore([Map<String, bool>? initial]) : values = {...?initial};

  final Map<String, bool> values;

  @override
  Future<bool?> read(String key) async => values[key];

  @override
  Future<void> write(String key, bool value) async => values[key] = value;
}

final deviceSettingsStoreProvider = Provider<DeviceSettingsStore>((ref) => const SharedDeviceSettingsStore());

/// 지금 값. 처음엔 기본값이고, 저장된 값을 읽으면 바뀐다(그사이 사용자가 바꾼 줄은 덮지 않음).
class DeviceSettings extends Notifier<Map<DeviceToggle, bool>> {
  Future<void> _loaded = Future<void>.value();
  final Set<DeviceToggle> _touched = {};

  /// 저장된 값을 다 읽었을 때 끝나는 Future
  Future<void> get loaded => _loaded;

  @override
  Map<DeviceToggle, bool> build() {
    final store = ref.watch(deviceSettingsStoreProvider);
    _touched.clear();
    _loaded = _load(store);
    return {for (final t in DeviceToggle.values) t: t.defaultValue};
  }

  Future<void> _load(DeviceSettingsStore store) async {
    final got = <DeviceToggle, bool>{};
    for (final t in DeviceToggle.values) {
      final v = await store.read(t.key);
      if (v != null && !_touched.contains(t)) got[t] = v;
    }
    if (got.isNotEmpty) state = {...state, ...got};
  }

  /// 지금 값
  bool valueOf(DeviceToggle t) => state[t] ?? t.defaultValue;

  /// 바꿈(화면 먼저, 저장은 뒤에서)
  Future<void> set(DeviceToggle t, bool on) async {
    _touched.add(t);
    if (valueOf(t) == on) return;
    state = {...state, t: on};
    await ref.read(deviceSettingsStoreProvider).write(t.key, on);
  }
}

final deviceSettingsProvider = NotifierProvider<DeviceSettings, Map<DeviceToggle, bool>>(DeviceSettings.new);
