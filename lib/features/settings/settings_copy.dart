// 설정 화면 문구·주소(로드맵 2026-12-08 '설정 9묶음'). 줄 이름은 표(settings_spec.dart)가 이 상수를 쓴다.
import '../../copy/social_copy.dart' show kSocialConnected;

/// 화면 제목
const kSettingsTitle = '설정';

/// 장소·여행 탭 머리 줄 아바타의 접근 이름(누르면 설정 전체 화면 — 가는 곳 이름 그대로)
const kSettingsAvatarLabel = '설정';

// ---------- 프로필·인스타 ----------
const kProfileInstaLabel = '인스타 연결';
const kConnectInsta = '인스타 계정 연결하기';
const kConnectInstaMore = '다른 인스타 계정 연결';
const kUnlinkInsta = '인스타 연결 해제';
const kUnlinkTitle = '인스타 연결을 해제할까요?';

/// 봇이 받는 해제 명령(백엔드 bot.ts — '연결 해제'만 있는 DM)
const kUnlinkCommand = '연결 해제';
String unlinkSub(String account) =>
    '해제할 인스타 계정으로 @$account에 "$kUnlinkCommand"라고 DM을 보내면 바로 풀려요. 보낼 말은 복사해 둘게요. 이미 저장한 장소는 그대로 남아요.';
const kUnlinkGo = 'DM 보내러 가기';

// ---------- 묶음 이름 ----------
const kSectionLogin = '로그인 수단';
const kSectionNotify = '알림';
const kSectionDisplay = '화면';
const kSectionData = '내 데이터';
const kSectionHelp = '도움·의견';
const kSectionAbout = '약관·정보';
const kSectionDev = '개발';

// ---------- 프로필(계정 보호) ----------
/// 닉네임 계정(소셜 수단 없음)에게 늘 보이는 계정 잃음 경고. '준비 중' 숨김과 상관없이 프로필 카드 아래에 둔다(settings_spec.dart).
/// 아래 '로그인 수단'에서 Apple·Google을 붙이도록 민다(그 줄은 준비 중이 아니라 늘 보임).
const kNickAccountNote = '닉네임 계정은 로그아웃하거나 휴대폰을 바꾸면 다시 들어올 수 없어요. 아래에서 Apple이나 Google을 연결해 두세요.';

// ---------- 로그인 수단(Apple·Google 줄 문구는 copy/social_copy.dart) ----------
const kProviderConnected = kSocialConnected;

// ---------- 화면(iPhone 설정을 따르는 값 — 앱 안에서 바꾸지 않음) ----------
const kDarkMode = '다크 모드';

/// iOS 설정 이름 그대로(손쉬운 사용 > 동작 > 동작 줄이기) — 따라가는 설정을 찾기 쉽게
const kReduceMotion = '동작 줄이기';
const kSettingOn = '켜짐';
const kSettingOff = '꺼짐';
const kSystemSource = 'iPhone 설정';

/// 따라가는 값 글자: '켜짐 · iPhone 설정'(지금 값 + 어디서 정해지는지)
String systemValue(bool on) => '${on ? kSettingOn : kSettingOff} · $kSystemSource';

/// 따라가는 값 줄을 읽어 주는 글: '다크 모드, 켜짐, iPhone 설정을 따라요'
String systemSemantics(String label, bool on) => '$label, ${on ? kSettingOn : kSettingOff}, $kSystemSource을 따라요';

/// 바꾸는 곳 안내(iOS 설정 메뉴 이름)
const kDisplayNote = '$kDarkMode는 $kSystemSource > 디스플레이 및 밝기에서, $kReduceMotion는 손쉬운 사용 > 동작에서 바꿀 수 있어요.';

// ---------- 내 데이터 ----------
const kUsageReport = '사용 기록 보내기';
const kUsageReportNote = '어떤 기능을 얼마나 쓰는지 같은 사용 기록으로 앱을 고쳐요. 끄면 이 기기에서는 보내지 않아요.';

// ---------- 도움·의견 ----------
const kSupportDm = '인스타 DM으로 문의하기';
const kVersionLabel = '버전';

/// 버전을 못 읽을 때(시험·플러그인 없음) — pubspec version과 같게
const kVersionFallback = 'v0.1.0 (1)';

// ---------- 약관·정보 ----------
const kPrivacyLabel = '개인정보처리방침';
const kLicensesLabel = '오픈소스 라이선스';
const kMapData = '지도 데이터'; // 값은 지도 표기와 같은 글자(copy/copy.dart kOsmAttribution)

// ---------- 계정 ----------
const kSettingsSignOut = '로그아웃';
const kGalleryLabel = '그래픽 확인';

// ---------- 계정 삭제(2단 확인 — account_delete.dart) ----------
const kDeleteTitle = '계정을 지울까요?';
const kDeleteSub = '저장한 장소와 여행 기록이 모두 사라지고 되돌릴 수 없어요.';
const kDeleteContinue = '계속';
const kDeleteNickTitle = '닉네임을 한 번 더 입력해 주세요';
const kDeleteNickLabel = '닉네임';
String deleteNickSub(String nickname) => '지금 닉네임: $nickname';
const kDeleteConfirm = '계정 삭제';
const kDeleteNickMismatch = '닉네임이 맞지 않아요';

// ---------- 링크(못 열었을 때 문구·OSM 저작권 주소는 지도와 함께 쓰므로 copy/copy.dart) ----------
/// 트리핀 인스타 계정(문의 DM — 서비스 계정을 서버가 알려 주지 않을 때도 이 계정)
const kTripinInstagram = 'tripin.kr';

/// 개인정보처리방침(공개 저장소 PRIVACY.md — 로드맵 0절 7)
const kPrivacyUrl = 'https://github.com/didgmltmd/tripin-app/blob/main/PRIVACY.md';
