// 상태 화면 9종 프리셋(웹 ui/status.tsx preset() 그대로, 명세 §6.1). 이동 주소만 앱 경로로 바꾼다(kWebToAppPath).
// 웹 맥락 문구 4곳(unknownRoute 제목·보조, linkExpired·linkInvalid 보조·버튼)은 O16 확정 전까지 웹 그대로.

enum StatusKind { offline, server, tripNotFound, unknownRoute, linkExpired, linkInvalid, linkUsed, inviteInvalid, codeExpired }

/// 웹 이동 주소 → 앱 경로(웹 /app은 앱 라우트 표에 없음).
const Map<String, String> kWebToAppPath = {'/app': '/places', '/': '/', '/trips': '/trips', '/connect': '/connect'};

const kLinkSub = '앱에서 인스타를 연결하면 보관 중인 릴스도 함께 옮겨져요.';
const kLinkNote = 'DM으로 릴스를 다시 보내도 새 링크를 받아요';

class StatusCopy {
  const StatusCopy({
    required this.icon,
    this.scene,
    required this.tone,
    required this.title,
    required this.sub,
    required this.actionLabel,
    this.webTo,
    this.note,
  });

  /// 웹 아이콘 이름(TI 상수와 같은 글자)
  final String icon;

  /// 장면을 따로 정한 경우(codeExpired → 'link-expired'). 없으면 아이콘에서 고름(웹 SCENE_BY_ICON)
  final String? scene;

  /// 'neutral'|'warning'|'danger'|'success'
  final String tone;
  final String title;
  final String sub;
  final String actionLabel;

  /// 웹 이동 주소(없으면 화면이 행동을 줌: 다시 시도·새 코드 받기)
  final String? webTo;
  final String? note;

  /// 앱 경로(kWebToAppPath로 바꾼 것)
  String? get to => webTo == null ? null : (kWebToAppPath[webTo] ?? webTo);
}

/// 상태 하나의 문구. inviteInvalid만 로그인 여부로 행동이 바뀐다.
StatusCopy statusCopy(StatusKind kind, {bool loggedIn = true}) {
  switch (kind) {
    case StatusKind.offline:
      return const StatusCopy(
        icon: 'offline',
        tone: 'warning',
        title: '인터넷 연결이 끊겼어요',
        sub: '연결되면 바로 다시 불러올게요.',
        actionLabel: '다시 시도',
      );
    case StatusKind.server:
      return const StatusCopy(
        icon: 'error',
        tone: 'danger',
        title: '잠시 문제가 생겼어요',
        sub: '조금 뒤에 다시 시도해 주세요.',
        actionLabel: '다시 시도',
      );
    case StatusKind.tripNotFound:
      return const StatusCopy(
        icon: 'lock',
        tone: 'neutral',
        title: '이 여행을 볼 수 없어요',
        sub: '여행이 없거나 아직 멤버가 아니에요. 초대 링크로 들어와 주세요.',
        actionLabel: '내 여행 보기',
        webTo: '/trips',
      );
    case StatusKind.unknownRoute:
      return const StatusCopy(
        icon: 'area',
        tone: 'neutral',
        title: '없는 페이지예요',
        sub: '주소를 다시 확인해 주세요.',
        actionLabel: '처음으로',
        webTo: '/',
      );
    case StatusKind.linkExpired:
      return const StatusCopy(
        icon: 'hourglass',
        tone: 'neutral',
        title: '링크 시간이 지났어요',
        sub: kLinkSub,
        actionLabel: '앱에서 연결하기',
        webTo: '/connect',
        note: kLinkNote,
      );
    case StatusKind.linkInvalid:
      return const StatusCopy(
        icon: 'warning',
        tone: 'neutral',
        title: '링크가 맞지 않아요',
        sub: kLinkSub,
        actionLabel: '앱에서 연결하기',
        webTo: '/connect',
        note: kLinkNote,
      );
    case StatusKind.linkUsed:
      return const StatusCopy(
        icon: 'check-circle',
        tone: 'success',
        title: '이미 옮긴 릴스예요',
        sub: '옮긴 릴스는 내 장소에서 볼 수 있어요.',
        actionLabel: '내 장소 보기',
        webTo: '/app',
      );
    case StatusKind.inviteInvalid:
      return StatusCopy(
        icon: 'warning',
        tone: 'neutral',
        title: '초대 링크가 맞지 않아요',
        sub: '초대한 친구에게 새 링크를 받아 주세요.',
        actionLabel: loggedIn ? '내 여행 보기' : '트리핀 둘러보기',
        webTo: loggedIn ? '/trips' : '/app',
      );
    case StatusKind.codeExpired:
      return const StatusCopy(
        icon: 'hourglass',
        scene: 'link-expired',
        tone: 'neutral',
        title: '코드 시간이 지났어요',
        sub: '새 코드를 받아 다시 보내 주세요.',
        actionLabel: '새 코드 받기',
      );
  }
}
