// 로그인 시트 문구(웹 features/auth/login-sheet.tsx 그대로, 명세 §5.8). 앱은 소셜이 없으므로 noSocial = true로 부른다.

/// 로그인이 필요한 이유. ApiClient의 401 다시 로그인도 이 값을 쓴다(expired).
enum LoginReason {
  start('start'),
  connect('connect'),
  link('link'),
  join('join'),
  create('create'),
  view('view'),
  viewTrip('view-trip'),
  expired('expired');

  const LoginReason(this.wire);

  /// 웹 글자('view-trip')
  final String wire;
}

/// 이유별 제목(기존 계정으로 돌아올 길(소셜)이 있을 때).
const Map<LoginReason, String> kLoginTitle = {
  LoginReason.start: '트리핀을 시작해요',
  LoginReason.connect: '로그인하고 인스타를 연결해요',
  LoginReason.link: '로그인하고 릴스를 옮겨요',
  LoginReason.join: '로그인하고 여행에 참여해요',
  LoginReason.create: '로그인하고 여행을 만들어요',
  LoginReason.view: '로그인하면 이어서 볼 수 있어요',
  LoginReason.viewTrip: '로그인하면 이 여행을 볼 수 있어요',
  LoginReason.expired: '다시 로그인해 주세요',
};

/// 준비된 소셜이 없을 때(닉네임 가입뿐) 바뀌는 제목: view·view-trip만.
const Map<LoginReason, String> kNoSocialTitle = {
  LoginReason.view: '트리핀을 시작해요',
  LoginReason.viewTrip: '이 여행은 멤버만 볼 수 있어요',
};

const kLoginSub = '닉네임만 정하면 바로 시작해요';

const Map<LoginReason, String> kNoSocialSub = {
  LoginReason.viewTrip: '초대 링크로 들어오면 함께할 수 있어요',
};

/// POST /signup은 언제나 새 사용자를 만든다.
const kNewAccountNote = '닉네임으로 시작하면 새 계정이 만들어져요';
const kNickLabel = '닉네임';
const kNickPlaceholder = '예) 여행 가는 곰';
const kNickMax = 20;
const kNickError = '닉네임은 1~20자로 입력해 주세요';

/// 로그인 시트 제목. noSocial = 준비된 소셜 로그인이 하나도 없음(앱은 언제나 true).
String loginTitle(LoginReason reason, {bool noSocial = true}) =>
    (noSocial ? kNoSocialTitle[reason] : null) ?? kLoginTitle[reason]!;

/// 로그인 시트 보조 줄.
String loginSub(LoginReason reason, {bool noSocial = true}) => (noSocial ? kNoSocialSub[reason] : null) ?? kLoginSub;

/// 닉네임 입력칸 아래 '새 계정이 만들어져요'를 보일지.
bool newAccountHelp(LoginReason reason, {bool noSocial = true}) =>
    reason == LoginReason.expired || (noSocial && (reason == LoginReason.view || reason == LoginReason.viewTrip));

// ---------- 앱 로그인 시트(2026-12-10 주인 결정: Apple·Google 로그인을 열고 닉네임 시작은 남김) ----------
// 한 장(높이 고정) 안에서 단계만 바뀐다: 고르기(Apple·Google·닉네임으로 시작하기·카카오 준비 중·인스타로 찾기) → 닉네임 / 인스타로 찾기.
// 고르기 단계 제목은 소셜이 있을 때의 웹 제목(loginTitle(reason, noSocial: false)) 그대로.

/// 고르기 단계 보조 줄: 로그인 수단을 붙여 두는 까닭(닉네임 계정은 기기를 바꾸면 못 돌아옴)
const kLoginChoiceSub = '로그인해 두면 휴대폰을 바꿔도 그대로 이어 써요';

/// 소셜 버튼과 닉네임 시작 사이 나눔 글자
const kLoginOr = '또는';

/// 닉네임 단계로 가는 버튼
const kNicknameStart = '닉네임으로 시작하기';

/// 닉네임 단계 제목·보조(A3 닉네임 시트와 같은 글자)
const kNicknameTitle = '어떻게 불러 드릴까요?';
const kNicknameSub = '여행 친구들에게 이 이름으로 보여요.';

/// 닉네임·찾기 단계에서 고르기로 돌아가는 글자 버튼
const kLoginBack = '다른 방법으로 시작하기';

// ---------- 인스타로 예전 계정 찾기(백엔드 #86 되찾기) ----------
// 서버 되찾기는 '막 만든 빈 새 계정'이 받은 연결 코드를, 예전 계정에 붙은 인스타가 '글로' 보내야 열린다(링크 ?ref=로 보내면 안 됨).
// 그래서 닉네임 없이 찾을 수는 없다 — 닉네임을 정해 빈 계정을 만들고 바로 연결 화면(찾기 모드)으로 간다.
// 못 찾으면 그 닉네임 계정이 그대로 새 계정이 된다(임시 이름을 몰래 붙이지 않는다 — 앱에 닉네임 바꾸기가 없어서).

/// 고르기 단계 맨 아래 글자 버튼(시작하기(start)에서만 — 다른 이유는 로그인 뒤 바로 쓰기를 해서 빈 계정이 아니게 됨)
const kRecoverEntry = '예전에 쓰던 계정이 있나요? 인스타로 찾기';
const kRecoverTitle = '인스타로 예전 계정 찾기';
const kRecoverSub = '예전 계정에 연결해 둔 인스타로 찾아요. 닉네임을 정하면 인스타로 보낼 코드를 드려요.';

/// 찾기 단계 입력칸 도움
const kRecoverNote = '예전 계정을 찾으면 이 닉네임 대신 예전 계정으로 들어가요';

/// 찾기 단계 바닥 버튼
const kRecoverSubmit = '코드 받기';
