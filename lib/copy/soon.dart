// '준비 중' 줄 목록(웹 lib/features.ts SOON 그대로 + 앱 줄, 명세 §1.4). 누를 수 없고 반응·햅틱 없음.
// 보임 여부는 soonShown(id) 한 곳에서 정한다 — SoonRow·MenuSoon이 스스로 숨고, 묶음(RowGroup·메뉴 머리·설정 묶음)은
// 안의 줄이 모두 숨으면 소제목까지 자리째 뺀다. 화면 쪽에서 `if (kShowSoon)`로 감싸지 않는다(검사: soon_hidden_test).
import 'package:flutter/foundation.dart';

/// 스토어 제출 빌드에서 끌지는 O17로 주인이 정한다. false면 '준비 중' 줄과, 그 줄만 있던 묶음의 소제목까지 그리지 않는다.
const kShowSoon = bool.fromEnvironment('TRIPIN_SHOW_SOON', defaultValue: true);

/// 시험이 '준비 중' 보임을 바꿔 끼운다(null이면 빌드 상수 kShowSoon).
@visibleForTesting
bool? debugShowSoon;

/// 이 '준비 중' 줄을 그리는지. 지금은 빌드 상수 하나로 정하고, 서버 기능 표(로드맵 — GET /session features)가 생기면
/// 줄마다 여기서 가른다. SoonRow·MenuSoon·묶음 소제목이 모두 이것만 본다.
bool soonShown(SoonId id) => debugShowSoon ?? kShowSoon;

enum SoonId {
  kakaoLogin('kakao-login'),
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
  accountDelete('account-delete'),
  dataExport('data-export');

  const SoonId(this.wire);

  /// 웹 글자('kakao-login')
  final String wire;
}

/// 앱에서 더한 줄(웹 SOON 표에 없음)
const Set<SoonId> kAppOnlySoon = {SoonId.kakaoLink, SoonId.accountDelete, SoonId.dataExport};

/// 웹 SOON 표에 있었지만 앱에서 실제 기능이 된 줄(웹 글자). 'google-login' = 로그인 시트 [Google로 계속하기](2026-12-10).
/// 앱 줄이던 'google-link'(설정 Google 계정 연결)도 같은 날 실제 줄(settings/social_link_row.dart)이 되어 목록에서 뺐다.
const Set<String> kReleasedSoonWires = {'google-login'};

/// 줄 하나: 글자 + 회색 아이콘(아이콘 이름 또는 공급자 마크 'kakao'·'google').
typedef SoonItem = ({String label, String icon});

const Map<SoonId, SoonItem> kSoon = {
  // 로그인 시트 '다른 방법'
  SoonId.kakaoLogin: (label: '카카오로 시작하기', icon: 'kakao'),
  // 장소 더하기 시트(저장 방법)
  SoonId.googleMapsImport: (label: '구글맵 저장 목록 가져오기', icon: 'download'),
  SoonId.screenshotSave: (label: '스크린샷 자동 저장', icon: 'image'),
  // 설정 '알림'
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
  // 앱: 설정 '로그인 수단'(카카오로 아직 가입하지 않았을 때 — Apple·Google은 실제 연결 줄)
  SoonId.kakaoLink: (label: '카카오 계정 연결', icon: 'kakao'),
  // 앱: 설정 맨 아래(백엔드 계정 삭제 API가 생기면 2단 확인 흐름 — features/settings/account_delete.dart)
  SoonId.accountDelete: (label: '계정 삭제', icon: 'trash'),
  // 앱: 설정 '내 데이터'(백엔드 내보내기 API가 생기면 바꿈)
  SoonId.dataExport: (label: '내 데이터 내보내기', icon: 'download'),
};

/// SoonRow 맨 끝 표식 글자.
const kSoonTag = '준비 중';

/// 여행 ⋯ 메뉴의 준비 중 줄(방장이면 삭제, 아니면 나가기). 방장 여부를 모르면(null) 그 줄을 빼 틀린 줄을 보이지 않는다.
List<SoonId> tripMenuSoon(bool? isOwner) {
  const rest = [SoonId.expense, SoonId.splitTime];
  if (isOwner == null) return rest;
  return [isOwner ? SoonId.tripDelete : SoonId.tripLeave, ...rest];
}
