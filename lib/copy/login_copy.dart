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
