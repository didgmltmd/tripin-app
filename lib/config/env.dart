// 주소·환경(명세 §4.1). --dart-define으로만 바꾼다. 운영 주소는 저장소·코드에 쓰지 않는다(변수로만).

abstract final class Env {
  /// 백엔드 출처(끝 '/' 없음). API = '$apiOrigin/api', 프레임 이미지 = '$apiOrigin' + save.frames[i]('/api/…').
  static const apiOrigin = String.fromEnvironment('TRIPIN_API_ORIGIN', defaultValue: 'http://127.0.0.1:3200');

  /// 'dev'(격리 사본, 쓰기 허용) | 'readonly'(공용 시연 백엔드, GET만) | 'beta'(TestFlight 시험 백엔드) | 'prod'
  /// — 화면 표시용이 아니라 안전장치용
  static const flavor = String.fromEnvironment('TRIPIN_FLAVOR', defaultValue: 'dev');

  static const tileUrl =
      String.fromEnvironment('TRIPIN_TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  /// 시험 전용: 있으면 SecureSidStore보다 먼저 쓴다(디버그 빌드에서만, 명세 §10.9).
  static const testSid = String.fromEnvironment('TRIPIN_TEST_SID');

  /// 시험 빌드 진단(폴링 회차·키보드·포커스·라우트 기록과 설정 > 개발 > 진단). 기본은 TestFlight('beta') 빌드만 켬 —
  /// 실기기에서만 나는 문제(2026-12-09 빌드 2 보고: 키보드가 따라옴·장소 목록이 실시간으로 안 바뀜)의 원인을 잡으려고(util/diag_log.dart).
  static const diagnostics = bool.fromEnvironment('TRIPIN_DIAG', defaultValue: flavor == 'beta');

  /// Google 로그인 iOS 클라이언트 ID(공개 값 — 서버 GOOGLE_IOS_CLIENT_ID와 같아야 토큰이 통과).
  /// --dart-define으로 바꾸지 않는다: Info.plist의 GIDClientID·뒤집은 URL 스킴과 어긋나면 google_sign_in_ios(6.3.7+)가
  /// 네이티브에서 바로 앱을 끝낸다. 바꿀 때는 Info.plist와 함께(platform_config_test가 plist를 읽어 대조).
  /// serverClientId는 주지 않는다: 주면 idToken의 aud가 서버용 ID로 바뀌어 서버 확인(aud = iOS 클라이언트 ID)에서 거절된다.
  static const googleIosClientId = '85590917328-676c6774h69o303gj0vhfj67q392sbmq.apps.googleusercontent.com';

  /// 카카오 네이티브 앱 키(카카오 디벨로퍼스 → 내 애플리케이션 → 앱 키). 비어 있으면 카카오톡 공유 버튼 대신 '준비 중' 줄이 보인다.
  /// 공개 값이지만 저장소에는 쓰지 않고 CI 변수(KAKAO_NATIVE_APP_KEY)로만 넣는다.
  static const kakaoNativeKey = String.fromEnvironment('TRIPIN_KAKAO_KEY');

  /// 'readonly'면 ApiClient가 GET 아닌 요청을 보내기 전에 막는다.
  static bool get isReadonly => flavor == 'readonly';

  /// http인데 로컬(127.0.0.1·10.0.2.2·localhost)이 아니면 true — 실행 첫 화면에 빨간 개발 띠(F, 명세 §4.1).
  static bool get showsDevBand => originNeedsDevBand(apiOrigin);
}

/// http이고 로컬 주소가 아니면 잘못 붙은 것(개발 띠). 시험이 쓰도록 함수로 둔다.
bool originNeedsDevBand(String origin) {
  final u = Uri.tryParse(origin);
  if (u == null) return true;
  if (u.scheme != 'http') return false;
  return !(u.host == '127.0.0.1' || u.host == '10.0.2.2' || u.host == 'localhost');
}

/// 프레임 상대 경로('/api/saves/1/frames/0') → 전체 주소. 이미 전체 주소면 그대로.
String frameUrl(String rel, {String origin = Env.apiOrigin}) {
  if (rel.startsWith('http://') || rel.startsWith('https://')) return rel;
  return '$origin${rel.startsWith('/') ? '' : '/'}$rel';
}
