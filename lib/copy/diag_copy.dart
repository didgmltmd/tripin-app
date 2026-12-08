// 시험 빌드 진단 문구(설정 > 개발 > 진단 — features/settings/diagnostics_sheet.dart, 기록은 util/diag_log.dart).
// 개발·시험용 화면이라 사용자 문구 규칙(웹과 같은 글자)은 따르지 않고, 붙여 보낸 글을 개발자가 읽기 쉽게 짧게 쓴다.

/// 설정 줄 · 시트 제목
const kDiagLabel = '진단';
const kDiagTitle = '진단 기록';

/// 시트 보조 줄
const kDiagSub = '시험 빌드에서만 보여요. [복사]해서 보내 주면 원인을 찾는 데 써요.';

/// 버튼
const kDiagCopy = '복사';
const kDiagCopied = '진단 기록을 복사했어요';

/// 글 묶음 제목
const kDiagSession = '세션';
const kDiagPoll = '폴링';
const kDiagEvents = '최근 기록';

/// 폴러 상태
const kDiagForeground = '앱 앞';
const kDiagBackground = '앱 뒤';
const kDiagHalted = '401 멈춤';
const kDiagNoKeys = '등록된 폴링 없음';
const kDiagNoEvents = '아직 기록 없음';
const kDiagNoUser = '로그인 안 됨';

/// 폴링 회차 결과(PollResult)
const kPollApplied = '반영';
const kPollSame = '같음';
const kPollDroppedWriting = '버림(쓰기 중)';
const kPollDroppedGen = '버림(그사이 쓰기)';
const kPollError = '오류';
const kPollRan = '돎';
const kPollSkipHalted = '건너뜀(401 멈춤)';
const kPollSkipBackground = '건너뜀(앱 뒤)';
const kPollSkipEditing = '건너뜀(입력 중)';
const kPollSkipHidden = '건너뜀(화면 안 보임)';

/// 키보드·포커스·라우트 기록
const kDiagKbUp = '키보드 올라옴';
const kDiagKbDown = '키보드 내려감';
const kDiagTextFocus = '글 입력 포커스';
const kDiagTextBlur = '글 입력 포커스 풀림';
const kDiagFocusText = '포커스=글 입력';
const kDiagFocusNone = '포커스=없음';
