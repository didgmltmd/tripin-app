// F4 인스타 연결 안내 문구(features/connect/connect_screen.dart — 제목 아래 안내 줄과 [DM 보내러 가기]).
// 연결은 서버가 끝낸다: [DM 보내러 가기]가 여는 ig.me 링크(?ref=코드)로 지금은 바로 연결되고, 백엔드 #85 뒤에는 트리핀 계정이 보낸 DM의
// [연결하기] 확인 버튼을 눌러야 연결된다. 두 동작 모두에 맞게 '안내대로 하면 연결돼요'로 쓰고, 링크가 안 열릴 때의 길(코드를 DM으로)을 보조로 둔다.
// 화면은 서버가 연결을 끝내면 지금처럼 2초 폴링으로 알아채 완료 화면으로 간다.
import '../util/format.dart';

/// 주 버튼(서비스 계정을 알 때 — 코드 복사 + 인스타 DM 열기)
const kConnectDm = 'DM 보내러 가기';

/// 안내 줄 — [DM 보내러 가기]가 있을 때(서비스 계정을 앎 = 서버가 ig.me 링크를 줌)
String connectGuide(String? account) => "'$kConnectDm'를 누르면 인스타가 열려요. ${igName(account)}의 안내대로 하면 연결돼요";

/// 안내 아래 보조 줄 — 링크가 안 열릴 때
const kConnectGuideFallback = '안 열리면 아래 코드를 DM으로 보내도 돼요';

/// 안내 줄 — 서비스 계정을 모를 때([코드 복사]만 있음): 코드를 DM으로 보내는 길만
String connectGuideCodeOnly(String? account) => '${accountTo(account)} 아래 코드를 DM으로 보내고, 안내대로 하면 연결돼요';

// ---------- 찾기 모드(/connect?from=recover — 로그인 시트 '인스타로 찾기'로 막 만든 빈 계정) ----------
// 서버 되찾기(백엔드 #86)는 코드를 '글로' 보낼 때만 열린다(ig.me ?ref= 링크로 보내면 보통 연결만 됨). 그래서 이 모드의 주 버튼은
// ref 없는 DM 열기이고, 안내는 코드를 붙여 넣어 보내라고 말한다. 인스타가 예전 계정에 붙어 있으면 트리핀 DM에 [예전 계정으로 돌아가기]가 온다.

const kConnectRecoverTitle = '인스타로 예전 계정을 찾아요';

/// 주 버튼(코드 복사 + ref 없는 DM 열기)
const kConnectOpenDm = '인스타 DM 열기';

/// 안내 줄(서비스 계정을 앎)
String connectRecoverGuide(String? account) =>
    "'$kConnectOpenDm'를 누르면 코드가 복사돼요. ${igName(account)}에게 코드를 붙여 넣어 보내고, [예전 계정으로 돌아가기]를 누르면 돼요";

/// 안내 줄(서비스 계정을 모름)
String connectRecoverGuideCodeOnly(String? account) =>
    '${accountTo(account)} 아래 코드를 직접 입력해 보내고, [예전 계정으로 돌아가기]를 누르면 돼요';

/// 안내 아래 보조 줄
const kConnectRecoverNote = '예전 계정이 없으면 이 계정에 인스타가 연결돼요';
