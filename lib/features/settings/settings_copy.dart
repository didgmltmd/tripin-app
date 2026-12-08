// 설정 화면 문구·주소(로드맵 2026-12-08 '설정 9묶음'). 줄 이름은 표(settings_spec.dart)가 이 상수를 쓴다.

/// 화면 제목
const kSettingsTitle = '설정';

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

// ---------- 로그인 수단 ----------
const kProviderConnected = '연결됨';
const kLoginNickNote = '닉네임 계정은 로그아웃하거나 휴대폰을 바꾸면 다시 들어올 수 없어요.';

// ---------- 화면 ----------
const kDarkMode = '다크 모드';
const kReduceMotion = '움직임 줄이기';
const kSettingOn = '켜짐';
const kSettingOff = '꺼짐';
const kDisplayNote = '화면 모드와 움직임 줄이기는 iPhone 설정을 따라요.';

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
const kMapData = '지도 데이터';
const kMapDataValue = '© OpenStreetMap';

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

// ---------- 링크 ----------
const kPageOpenFail = '페이지를 열지 못했어요';

/// 트리핀 인스타 계정(문의 DM — 서비스 계정을 서버가 알려 주지 않을 때도 이 계정)
const kTripinInstagram = 'tripin.kr';

/// 개인정보처리방침(공개 저장소 PRIVACY.md — 로드맵 0절 7)
const kPrivacyUrl = 'https://github.com/didgmltmd/tripin-app/blob/main/PRIVACY.md';

/// OpenStreetMap 저작권·라이선스(OSMF 표기 지침 — 지도 위 표기는 누를 수 없어 여기서 링크)
const kOsmCopyrightUrl = 'https://www.openstreetmap.org/copyright';
