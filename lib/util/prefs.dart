// 작은 기기 설정(명세 §4.10). shared_preferences를 감싼 것 — 읽기는 동기(앱 시작 때 한 번 열어 둠).
import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 키·값 저장소(앱 = shared_preferences, 시험 = 메모리).
abstract class PrefsStore {
  String? getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
  Iterable<String> get keys;
}

class _SharedStore implements PrefsStore {
  _SharedStore(this._p);

  final SharedPreferences _p;

  @override
  String? getString(String key) {
    try {
      final v = _p.get(key);
      return v is String ? v : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> setString(String key, String value) async {
    try {
      await _p.setString(key, value);
    } on Object {
      // 막힌 저장소: 이번 실행만 잃음
    }
  }

  @override
  Future<void> remove(String key) async {
    try {
      await _p.remove(key);
    } on Object {
      // 할 일 없음
    }
  }

  @override
  Iterable<String> get keys => _p.getKeys();
}

class _MemoryStore implements PrefsStore {
  _MemoryStore(Map<String, String>? initial) : _m = {...?initial};

  final Map<String, String> _m;

  @override
  String? getString(String key) => _m[key];

  @override
  Future<void> setString(String key, String value) async => _m[key] = value;

  @override
  Future<void> remove(String key) async => _m.remove(key);

  @override
  Iterable<String> get keys => _m.keys.toList();
}

/// 연결 코드 재사용(같은 사용자·만료 전이면 다시 받지 않음).
class ConnectCodeMemo {
  const ConnectCodeMemo({required this.userId, required this.code, required this.expiresAt, this.account, this.deepLink});

  final int userId;
  final String code;

  /// epoch ms
  final int expiresAt;
  final String? account;
  final String? deepLink;

  Map<String, Object?> toJson() =>
      {'userId': userId, 'code': code, 'expiresAt': expiresAt, 'account': account, 'deepLink': deepLink};

  static ConnectCodeMemo? fromJson(Object? j) {
    if (j is! Map) return null;
    final userId = j['userId'];
    final code = j['code'];
    final expiresAt = j['expiresAt'];
    if (userId is! num || code is! String || expiresAt is! num) return null;
    return ConnectCodeMemo(
      userId: userId.toInt(),
      code: code,
      expiresAt: expiresAt.toInt(),
      account: j['account'] is String ? j['account'] as String : null,
      deepLink: j['deepLink'] is String ? j['deepLink'] as String : null,
    );
  }
}

class Prefs {
  Prefs(this._store);

  /// 메모리 저장소(시험·위젯 시험 기본값).
  factory Prefs.memory([Map<String, String>? initial]) => Prefs(_MemoryStore(initial));

  /// 앱: shared_preferences를 연다.
  static Future<Prefs> open() async {
    try {
      return Prefs(_SharedStore(await SharedPreferences.getInstance()));
    } on Object {
      return Prefs.memory();
    }
  }

  final PrefsStore _store;

  static const kPlacesView = 'tripin.placesView';
  static const kTripTabPrefix = 'tripin.tripTab.';
  static const kLastSignedIn = 'tripin.lastSignedIn';
  static const kLastUserId = 'tripin.lastUserId';
  static const kConnectCode = 'tripin.connectCode';
  static const kMeetAlarmPrefix = 'tripin.meetAlarm.';

  /// 마지막 장소 보기 'list' | 'map'(기본 list).
  String get placesView => _store.getString(kPlacesView) == 'map' ? 'map' : 'list';
  set placesView(String v) => unawaited(_store.setString(kPlacesView, v == 'map' ? 'map' : 'list'));

  /// 여행마다 마지막 탭 'places' | 'plan' | 'check'(없으면 null).
  String? tripTab(int tripId) {
    final v = _store.getString('$kTripTabPrefix$tripId');
    return (v == 'places' || v == 'plan' || v == 'check') ? v : null;
  }

  void setTripTab(int tripId, String tab) => unawaited(_store.setString('$kTripTabPrefix$tripId', tab));

  /// 마지막 세션 확인에서 로그인돼 있었는지(첫 화면 모양 고르기에만 — 권한 판단 금지).
  bool get lastSignedIn => _store.getString(kLastSignedIn) == '1';
  set lastSignedIn(bool on) => unawaited(_store.setString(kLastSignedIn, on ? '1' : '0'));

  /// 마지막 사용자 id(디스크 캐시 첫 그림이 같은 사람 것인지).
  int? get lastUserId => int.tryParse(_store.getString(kLastUserId) ?? '');
  set lastUserId(int? id) =>
      unawaited(id == null ? _store.remove(kLastUserId) : _store.setString(kLastUserId, '$id'));

  /// 연결 코드 재사용.
  ConnectCodeMemo? get connectCode {
    final raw = _store.getString(kConnectCode);
    if (raw == null) return null;
    try {
      return ConnectCodeMemo.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  set connectCode(ConnectCodeMemo? m) =>
      unawaited(m == null ? _store.remove(kConnectCode) : _store.setString(kConnectCode, jsonEncode(m.toJson())));

  /// 이 기기의 켬/끔 설정(키 'tripin.settings.<이름>' — 표는 features/settings/device_settings.dart DeviceToggle, 서버로 보내지 않음).
  /// '1'/'0'으로 저장한다. 저장된 값이 없거나 알아볼 수 없으면 fallback. 로그아웃해도 지우지 않는다(기기 설정).
  bool setting(String key, {required bool fallback}) => switch (_store.getString(key)) {
        '1' => true,
        '0' => false,
        _ => fallback,
      };

  void setSetting(String key, bool on) => unawaited(_store.setString(key, on ? '1' : '0'));

  /// 따로 다니는 구간(splitId)의 '다시 만날 시각' 알림을 걸어 둔 시각(epoch ms). 없으면 null.
  int? meetAlarmAt(int splitId) => int.tryParse(_store.getString('$kMeetAlarmPrefix$splitId') ?? '');

  void setMeetAlarm(int splitId, int? at) =>
      unawaited(at == null ? _store.remove('$kMeetAlarmPrefix$splitId') : _store.setString('$kMeetAlarmPrefix$splitId', '$at'));

  /// 로그아웃 때 지울 것: 여행마다 탭·마지막 사용자 id·연결 코드·만날 시각 알림 표시(명세 §4.10).
  Future<void> clearOnSignOut() async {
    for (final k in _store.keys.where((k) => k.startsWith(kTripTabPrefix) || k.startsWith(kMeetAlarmPrefix)).toList()) {
      await _store.remove(k);
    }
    await _store.remove(kLastUserId);
    await _store.remove(kConnectCode);
  }
}
