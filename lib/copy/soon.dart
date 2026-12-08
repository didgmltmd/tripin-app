// '준비 중' 줄 목록(웹 lib/features.ts SOON 그대로 + 앱 3줄, 명세 §1.4). 누를 수 없고 반응·햅틱 없음.

/// 스토어 제출 빌드에서 끌지는 O17로 주인이 정한다. false면 SoonRow·MenuSoon을 자리째 그리지 않는다(시트 높이는 그대로).
const kShowSoon = bool.fromEnvironment('TRIPIN_SHOW_SOON', defaultValue: true);

enum SoonId {
  kakaoLogin('kakao-login'),
  googleLogin('google-login'),
  googleMapsImport('google-maps-import'),
  screenshotSave('screenshot-save'),
  notifications('notifications'),
  saveDelete('save-delete'),
  reservation('reservation'),
  tripEdit('trip-edit'),
  tripLeave('trip-leave'),
  tripDelete('trip-delete'),
  expense('expense'),
  splitTime('split-time'),
  travelMode('travel-mode'),
  autoChecklist('auto-checklist'),
  kakaoShare('kakao-share'),
  // 앱에서 더한 줄
  kakaoLink('kakao-link'),
  googleLink('google-link'),
  accountDelete('account-delete');

  const SoonId(this.wire);

  /// 웹 글자('kakao-login')
  final String wire;
}

/// 줄 하나: 글자 + 회색 아이콘(아이콘 이름 또는 공급자 마크 'kakao'·'google').
typedef SoonItem = ({String label, String icon});

const Map<SoonId, SoonItem> kSoon = {
  // 로그인 시트 '다른 방법'
  SoonId.kakaoLogin: (label: '카카오로 시작하기', icon: 'kakao'),
  SoonId.googleLogin: (label: 'Google로 시작하기', icon: 'google'),
  // 장소 더하기 시트(저장 방법)
  SoonId.googleMapsImport: (label: '구글맵 저장 목록 가져오기', icon: 'download'),
  SoonId.screenshotSave: (label: '스크린샷 자동 저장', icon: 'image'),
  // 계정 시트
  SoonId.notifications: (label: '알림 설정', icon: 'bell'),
  // 저장 맥락 ⋯ 메뉴
  SoonId.saveDelete: (label: '저장 삭제', icon: 'trash'),
  // 여행 맥락 ⋯ 메뉴 맨 아래
  SoonId.reservation: (label: '예약 링크 · 예약 오픈 알림', icon: 'calendar-clock'),
  // 여행 정보 시트 맨 아래
  SoonId.tripEdit: (label: '여행 정보 수정', icon: 'edit'),
  // 여행 ⋯ 메뉴(나가기 또는 삭제는 isOwner로 하나만)
  SoonId.tripLeave: (label: '여행 나가기', icon: 'logout'),
  SoonId.tripDelete: (label: '여행 삭제', icon: 'trash'),
  SoonId.expense: (label: '경비 정산', icon: 'wallet'),
  SoonId.splitTime: (label: '따로 다니는 시간', icon: 'split'),
  // 일정 탭 맨 끝
  SoonId.travelMode: (label: '여행 중 모드', icon: 'route'),
  // 준비물 탭 맨 끝
  SoonId.autoChecklist: (label: '일정에 맞춰 준비물 채우기', icon: 'list-checks'),
  // 함께하는 사람 시트
  SoonId.kakaoShare: (label: '카카오톡으로 보내기', icon: 'message'),
  // 앱: 계정 시트 공급자 연결 줄(서버 키가 있을 때만 줄이 보임)
  SoonId.kakaoLink: (label: '카카오 계정 연결', icon: 'kakao'),
  SoonId.googleLink: (label: 'Google 계정 연결', icon: 'google'),
  // 앱: 계정 시트 맨 아래(§12-3 API가 생기면 2단 확인 흐름으로 바꿈)
  SoonId.accountDelete: (label: '계정 삭제', icon: 'trash'),
};

/// SoonRow 맨 끝 표식 글자.
const kSoonTag = '준비 중';

/// 여행 ⋯ 메뉴의 준비 중 줄(방장이면 삭제, 아니면 나가기). 방장 여부를 모르면(null) 그 줄을 빼 틀린 줄을 보이지 않는다.
List<SoonId> tripMenuSoon(bool? isOwner) {
  const rest = [SoonId.expense, SoonId.splitTime];
  if (isOwner == null) return rest;
  return [isOwner ? SoonId.tripDelete : SoonId.tripLeave, ...rest];
}
