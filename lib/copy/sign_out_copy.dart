// 로그아웃 문구(A4 · 설정 [로그아웃] — features/auth/sign_out.dart).
// 닉네임 계정(/api/session methods가 비어 있음 = 다시 로그인할 수단이 없음)은 로그아웃하면 그 계정으로 다시 들어올 수 없다
// (서버에 계정·기록은 남지만 열 방법이 없음 — 인스타 연결은 아직 되찾기 수단이 아님, 백엔드 #86 전까지).
// 그래서 일반 확인 대신 막아 세우는 시트(기본 = 로그아웃 안 함) → [그래도 로그아웃] → 한 번 더 확인(2단).

// ---------- 1단: 막아 세우기 ----------
const kSignOutGuardTitle = '로그아웃하면 다시 들어올 수 없어요';

/// 보조 줄. 기록 수를 보여 줄 때는 '아래 기록', 모를 때는 '이 계정의 기록'.
String signOutGuardSub({required bool withCounts}) =>
    '닉네임으로 만든 계정이라 다시 로그인할 방법이 없어요. 로그아웃하면 ${withCounts ? '아래 기록' : '이 계정의 기록'}을 다시 볼 수 없어요.';

/// 기록 줄 이름(값은 'n개')
const kSignOutSavesLabel = '저장한 장소';
const kSignOutTripsLabel = '여행';
String signOutCountText(int n) => '$n개';

/// 기본 버튼(주) — 누르면 그대로 남음
const kSignOutKeep = '로그아웃 안 함';

/// 위험 버튼(글자) — 2단 확인으로
const kSignOutAnyway = '그래도 로그아웃';

// ---------- 2단: 한 번 더 확인 ----------
const kSignOutFinalTitle = '정말 로그아웃할까요?';

/// 2단 보조 줄: 0보다 큰 기록만 말한다. 없으면(모름·0) 계정 자체를 말한다.
String signOutFinalSub({int? saves, int? trips}) {
  final s = saves != null && saves > 0 ? '$kSignOutSavesLabel ${signOutCountText(saves)}' : null;
  final t = trips != null && trips > 0 ? '$kSignOutTripsLabel ${signOutCountText(trips)}' : null;
  if (s != null && t != null) return '$s와 $t를 다시 볼 수 없어요.';
  if (s != null) return '$s를 다시 볼 수 없어요.';
  if (t != null) return '$t를 다시 볼 수 없어요.';
  return '이 계정으로 다시 들어올 수 없어요.';
}

/// 2단 확인 버튼(danger)
const kSignOutConfirm = '로그아웃';
