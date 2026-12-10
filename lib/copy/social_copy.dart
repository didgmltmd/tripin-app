// 소셜 로그인(Apple·Google) 문구 — 로그인 시트·설정 '로그인 수단'·로그아웃 막아 세우기·인스타 되찾기가 함께 쓴다(2026-12-10 주인 결정:
// Apple·Google 로그인을 열고, 닉네임 시작은 남기되 로그인 수단을 붙이도록 밀어 준다. 카카오는 앱 키가 생길 때까지 '준비 중').
// 서버 문구(503 '… 로그인이 아직 설정되지 않았어요' · 401 '로그인을 확인하지 못했어요' · 502 '잠시 후 다시 시도해 주세요')는 한글이라 그대로 보이고,
// 409(그 로그인이 다른 계정 것)만 어느 로그인인지 말하는 글로 바꾼다.

/// 공급자 이름(서버 provider 글자 → 화면 이름). 설정 머리 caption·연결 줄·토스트가 함께 쓴다.
const Map<String, String> kSocialName = {'apple': 'Apple', 'google': 'Google', 'kakao': '카카오'};

/// 'apple' → 'Apple'(모르는 글자는 그대로)
String socialName(String provider) => kSocialName[provider] ?? provider;

/// 로그인 버튼(Apple 휴먼 인터페이스 지침의 '…로 계속하기' 꼴 — 로그인·가입을 한 버튼으로)
String socialContinue(String provider) => '${socialName(provider)}로 계속하기';

/// 409: 지금 계정에 붙이려는 로그인이 이미 다른 트리핀 계정에 있음(서버는 합치지 않는다)
String socialTakenText(String provider) => '이 ${socialName(provider)} 계정은 이미 다른 트리핀 계정에 연결돼 있어요';

/// 이 기기에서 그 SDK를 못 씀(안드로이드의 Apple 등)
String socialUnavailableText(String provider) => '이 기기에서는 ${socialName(provider)} 로그인을 쓸 수 없어요';

/// SDK가 실패했거나 토큰을 주지 않음
const kSocialFailedText = '로그인을 마치지 못했어요. 다시 시도해 주세요';

/// 로그인한 채 수단을 붙였을 때(설정·로그아웃 막아 세우기)
String socialLinkedText(String provider) => '${socialName(provider)} 계정을 연결했어요';

// ---------- 설정 '로그인 수단' ----------
/// 줄 이름: 'Apple 연결'
String socialLinkLabel(String provider) => '${socialName(provider)} 연결';

/// 붙어 있을 때 값
const kSocialConnected = '연결됨';

/// 안 붙어 있을 때 값(누르면 그 SDK 로그인 → 지금 계정에 붙임)
const kSocialConnect = '연결하기';

/// 읽어 주는 글: 'Apple 연결, 연결됨' / 'Apple 연결, 연결하기'
String socialLinkSemantics(String provider, {required bool connected}) =>
    '${socialLinkLabel(provider)}, ${connected ? kSocialConnected : kSocialConnect}';

// ---------- 인스타 되찾기(백엔드 #86) ----------
/// 연결 코드 상태가 recovered로 끝났을 때(서버가 이 기기 세션을 예전 계정으로 옮김)
String recoveredText(String nickname) => '예전 계정 $nickname님으로 돌아왔어요';

/// 되찾기는 끝났는데 이 기기 세션이 아직 예전 계정으로 확인되지 않음(확인 실패) — 지금 계정 이름을 예전 계정으로 잘못 부르지 않게 이름 없이
const kRecoveredGenericText = '예전 계정으로 돌아왔어요';

/// 로그인 상태로 연결을 눌렀는데 서버 세션이 이미 끊겨 있어 서버가 연결 대신 그 로그인의 계정으로 들여보냄(linked false).
/// 이 기기는 그 계정으로 바뀌었고, 앞 계정은 로그아웃하지 않는다(그 계정 그대로 남음 — 다시 들어갈 길은 없을 수 있음).
String socialRelogText(String provider) => '로그인이 풀려 있어서 ${socialName(provider)} 계정으로 새로 들어왔어요';
