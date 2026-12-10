// 로그아웃 문구(A4 · 설정 [로그아웃] — features/auth/sign_out.dart).
// 닉네임 계정(/api/session methods가 비어 있음 = 다시 로그인할 수단이 없음)은 로그아웃하면 그 계정으로 다시 들어올 수 없다
// (서버에 계정·기록은 남지만 열 방법이 없음. 인스타 되찾기(백엔드 #86)는 인스타를 붙여 둔 계정만, 새 빈 계정을 거쳐서만 된다).
// 그래서 일반 확인 대신 막아 세우는 시트: 먼저 Apple·Google을 붙이고 로그아웃(주 길) · [로그아웃 안 함] · [그래도 로그아웃] → 한 번 더 확인(2단).
// (2026-12-10 주인 결정: 로그인 수단이 없는 계정의 로그아웃은 계속 막는다)

// ---------- 1단: 막아 세우기 ----------
const kSignOutGuardTitle = '로그아웃하면 다시 들어올 수 없어요';

/// 보조 줄. 기록 카드를 보여 줄 때(잃는 기록이 하나라도 있음)는 '아래 기록', 없을 때(모름·모두 0)는 '이 계정의 기록'.
String signOutGuardSub({required bool withCounts}) =>
    '닉네임으로 만든 계정이라 다시 로그인할 방법이 없어요. 로그아웃하면 ${withCounts ? '아래 기록' : '이 계정의 기록'}을 다시 볼 수 없어요.';

/// 기록 줄 이름(값은 'n개')
const kSignOutSavesLabel = '저장한 장소';
const kSignOutTripsLabel = '여행';
String signOutCountText(int n) => '$n개';

/// 잃는 기록(1단 카드·2단 보조 줄이 함께 쓰는 한 규칙): 0보다 큰 것만. 모름(null)·0은 빼고, 비면 기록 대신 계정 자체를 말한다.
List<({String label, int count})> signOutLosses({int? saves, int? trips}) => [
      if (saves != null && saves > 0) (label: kSignOutSavesLabel, count: saves),
      if (trips != null && trips > 0) (label: kSignOutTripsLabel, count: trips),
    ];

/// 소셜 버튼 위 안내(버튼 글자는 Apple 지침의 '…로 계속하기' 꼴이라 무엇을 하는지는 이 줄이 말한다)
const kSignOutLinkLead = '로그인을 연결하고 로그아웃하면 언제든 다시 들어올 수 있어요';

/// 보조 버튼 — 누르면 그대로 남음
const kSignOutKeep = '로그아웃 안 함';

/// 위험 버튼(글자) — 2단 확인으로
const kSignOutAnyway = '그래도 로그아웃';

// ---------- 2단: 한 번 더 확인 ----------
const kSignOutFinalTitle = '정말 로그아웃할까요?';

/// 2단 보조 줄: 잃는 기록(signOutLosses — 0보다 큰 것만)을 말한다. 없으면(모름·0) 계정 자체를 말한다.
String signOutFinalSub({int? saves, int? trips}) {
  final parts = [for (final l in signOutLosses(saves: saves, trips: trips)) '${l.label} ${signOutCountText(l.count)}'];
  if (parts.isEmpty) return '이 계정으로 다시 들어올 수 없어요.';
  return '${parts.join('와 ')}를 다시 볼 수 없어요.';
}

/// 2단 확인 버튼(danger)
const kSignOutConfirm = '로그아웃';
