// sid 보관(명세 §4.2). 앱은 키체인(SecureSidStore), 시험은 MemorySidStore.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class SidStore {
  Future<String?> read();
  Future<void> write(String v);
  Future<void> clear();
}

/// iOS 키체인(first_unlock — 앱을 지웠다 다시 깔아도 남아 닉네임 계정이 살아남). 키체인 공유 그룹은 쓰지 않는다.
class SecureSidStore implements SidStore {
  SecureSidStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
              aOptions: AndroidOptions(),
            );

  static const key = 'tripin.sid';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      final v = await _storage.read(key: key);
      return (v == null || v.isEmpty) ? null : v;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String v) async {
    try {
      await _storage.write(key: key, value: v);
    } on Object {
      // 키체인이 막혀도 메모리 값으로 이번 실행은 이어 간다.
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: key);
    } on Object {
      // 지우기 실패는 다음 set-cookie가 덮는다.
    }
  }
}

/// 메모리에만(시험·키체인 없는 환경). initial로 시작 값을 줄 수 있다(시연 sid).
class MemorySidStore implements SidStore {
  MemorySidStore([this.value]);

  String? value;

  /// 쓰기 횟수(시험: 바뀔 때만 쓰는지)
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String v) async {
    value = v;
    writes += 1;
  }

  @override
  Future<void> clear() async {
    value = null;
    writes += 1;
  }
}
