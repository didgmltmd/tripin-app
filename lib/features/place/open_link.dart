// 인스타 DM 주소·계정 이름 도우미(웹 lib/share.ts dmUrl). 바깥 열기 자체는 공용 platform/launcher.dart.
export '../../platform/launcher.dart' show openExternal, debugOpenExternal;

/// 인스타 DM 주소(웹 dmUrl)
String dmUrl(String account) => 'https://ig.me/m/${Uri.encodeComponent(account.trim().replaceFirst(RegExp('^@+'), ''))}';

/// 서비스 계정 이름 다듬기(앞 @ 떼기, 빈 값은 null)
String? cleanAccount(String? a) {
  final t = a?.trim().replaceFirst(RegExp('^@+'), '');
  return (t == null || t.isEmpty) ? null : t;
}

// 바깥 열기는 공용 platform/launcher.dart(openExternal·debugOpenExternal)로 옮겼다(I 통합) — 이 파일을 import하던 곳은 그대로 쓴다.
