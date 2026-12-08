// 공용 문구(웹과 같은 글자). 화면 하나에서만 쓰는 문구는 그 화면 파일에 둔다(웹에 같은 문구가 있으면 같은 글자).
export '../data/api/api_error.dart' show kOfflineText, kServerText;

/// 오프라인이 꺼지는 순간 토스트(웹 ui/shell.tsx). 햅틱 없음.
const kReconnectedText = '다시 연결됐어요';

/// 로그아웃 뒤 토스트(웹 lib/actions.ts signOut).
const kSignedOutText = '로그아웃했어요';

/// 공유를 못 했을 때 클립보드 복사 토스트(웹 lib/share.ts).
const kInviteCopiedText = '초대 링크를 복사했어요';

/// 클립보드가 막혔을 때 코드 칸 아래 안내(웹 screens/connect.tsx·members.tsx).
const kLongPressCopyText = '길게 눌러 복사해 주세요';

/// 앱에서 새로 생긴 문구(명세 §1.5 — 웹에는 외부 앱 열기 실패가 없음).
const kInstaOpenFailText = '인스타를 열지 못했어요';
const kMapOpenFailText = '지도를 열지 못했어요';

/// 웹 페이지(앱 안 브라우저 — 개인정보처리방침·OSM 저작권 안내)를 못 열었을 때(앱에서 새로 생김)
const kPageOpenFailText = '페이지를 열지 못했어요';

/// 지도 저작권 표기(OSMF 표기 지침). 지도 왼쪽 아래 표기와 설정 '지도 데이터' 값이 같은 글자.
const kOsmAttribution = '© OpenStreetMap';

/// 지도 저작권 표기를 VoiceOver가 읽는 이름(누르면 저작권 안내)
const kOsmAttributionSemantics = '지도 데이터 © OpenStreetMap 기여자, 저작권 안내 열기';

/// OpenStreetMap 저작권·라이선스 안내(ODbL). 지도 표기와 설정 '지도 데이터'가 같은 주소를 앱 안 브라우저로 연다.
const kOsmCopyrightUrl = 'https://www.openstreetmap.org/copyright';

/// 지도: 받은 뒤 일부 타일이 실패했을 때 위 알약 글자(앱에서 새로 생김)
const kMapPartialFailText = '일부 지도를 불러오지 못했어요';

/// 지도: 모든 핀이 들어오게 맞추는 버튼(앱에서 새로 생김)
const kMapFitAllLabel = '전체 보기';

/// ErrorView inline(웹 ui/status.tsx ErrorView).
const kErrorInlineOfflineTitle = '인터넷 연결이 끊겼어요';
const kErrorInlineFallbackTitle = '잠시 문제가 생겼어요';
const kRetryLabel = '다시 시도';

/// 화면 안 오류 문구(명세 §1.3 표, 웹 그대로).
const kPlacesLoadFailText = '장소를 불러오지 못했어요';
const kMapLoadFailText = '지도를 불러오지 못했어요';
const kTripsLoadFailText = '여행 목록을 불러오지 못했어요';
const kPlanFailText = '동선을 짜지 못했어요';
const kCodeIssueFailText = '코드를 만들지 못했어요';
const kPlayerFailText = '여기서 재생할 수 없어요';
const kRemovedFromTripText = '이 장소는 여행에서 빠졌어요';
const kRelocatingText = '위치를 다시 찾는 중이에요';
