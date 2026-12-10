// 흐름 화면 응답: DM 링크(/link)·옮기기·연결 코드·초대(/join).
import 'json.dart';
import 'save.dart';
import 'session.dart' show User;
import 'trip.dart';

/// GET /link/:token
sealed class LinkInfo implements JsonModel {
  const LinkInfo();

  factory LinkInfo.fromJson(Json j) {
    final status = asStringOrNull(j['status']);
    if (status == 'valid') {
      return LinkValid(username: asStringOrNull(j['username']), saves: asModelList(j['saves'], Save.fromJson));
    }
    if (status == 'expired' || status == 'used') {
      return LinkClosed(status: status!, username: asStringOrNull(j['username']));
    }
    return const LinkInvalid();
  }

  String get status;
}

/// {status:'invalid'}
class LinkInvalid extends LinkInfo {
  const LinkInvalid();

  @override
  String get status => 'invalid';

  @override
  Json toJson() => {'status': 'invalid'};
}

/// {status:'expired'|'used', username}
class LinkClosed extends LinkInfo {
  const LinkClosed({required this.status, this.username});

  @override
  final String status;
  final String? username;

  @override
  Json toJson() => {'status': status, 'username': username};
}

/// {status:'valid', username, saves}
class LinkValid extends LinkInfo {
  const LinkValid({this.username, this.saves = const []});

  final String? username;
  final List<Save> saves;

  @override
  String get status => 'valid';

  @override
  Json toJson() => {'status': 'valid', 'username': username, 'saves': [for (final s in saves) s.toJson()]};
}

/// POST /link/:token/claim. 400 {ok:false,status}도 던지지 않고 값으로(endpoints.claimLink).
sealed class ClaimResult implements JsonModel {
  const ClaimResult();

  factory ClaimResult.fromJson(Json j) {
    if (j['ok'] == true) return ClaimOk(moved: asInt(j['moved']), username: asStringOrNull(j['username']));
    return ClaimFail(status: asString(j['status'], 'invalid'));
  }
}

class ClaimOk extends ClaimResult {
  const ClaimOk({required this.moved, this.username});

  final int moved;
  final String? username;

  @override
  Json toJson() => {'ok': true, 'moved': moved, 'username': username};
}

class ClaimFail extends ClaimResult {
  const ClaimFail({required this.status});

  /// 'valid'|'invalid'|'expired'|'used'
  final String status;

  @override
  Json toJson() => {'ok': false, 'status': status};
}

/// POST /connect-code
class ConnectCode implements JsonModel {
  const ConnectCode({required this.code, required this.expiresAt, this.account, this.deepLink});

  factory ConnectCode.fromJson(Json j) => ConnectCode(
        code: reqString(j, 'code'),
        expiresAt: asInt(j['expiresAt']),
        account: asStringOrNull(j['account']),
        deepLink: asStringOrNull(j['deepLink']),
      );

  final String code;

  /// epoch ms
  final int expiresAt;
  final String? account;
  final String? deepLink;

  @override
  Json toJson() => {'code': code, 'expiresAt': expiresAt, 'account': account, 'deepLink': deepLink};
}

/// GET /connect-code/:code
class ConnectStatus implements JsonModel {
  const ConnectStatus({required this.status, this.username, this.recovered = false, this.recoveredUserId});

  factory ConnectStatus.fromJson(Json j) => ConnectStatus(
        status: asString(j['status'], 'invalid'),
        username: asStringOrNull(j['username']),
        recovered: j['status'] == 'linked' && asBool(j['recovered']),
        recoveredUserId: j['status'] == 'linked' && asBool(j['recovered']) ? asIntOrNull(j['recoveredUserId']) : null,
      );

  /// pending|linked|expired|invalid
  final String status;
  final String? username;

  /// 인스타 되찾기로 끝남(백엔드 #86): 서버가 이 기기 세션을 그 인스타가 붙은 예전 계정으로 옮겼다(코드를 만든 빈 새 계정은 지워짐).
  /// 앱은 세션·캐시를 예전 계정 것으로 바꿔야 한다(actions.adoptSession).
  final bool recovered;

  /// 되찾은 예전 계정 id(서버가 세션을 옮긴 뒤의 사용자) — 앱이 다시 확인한 세션이 정말 그 계정인지 대조한다
  final int? recoveredUserId;

  @override
  Json toJson() => {
        'status': status,
        'username': username,
        if (recovered) 'recovered': true,
        'recoveredUserId': ?recoveredUserId,
      };
}

/// POST /auth/:provider/native — linked: 로그인돼 있던 계정에 그 수단을 붙임(true) / 그 수단의 계정으로 로그인·새로 만듦(false)
class NativeLoginResult implements JsonModel {
  const NativeLoginResult({required this.user, required this.linked});

  factory NativeLoginResult.fromJson(Json j) => NativeLoginResult(user: User.fromJson(reqMap(j, 'user')), linked: asBool(j['linked']));

  final User user;
  final bool linked;

  @override
  Json toJson() => {'user': user.toJson(), 'linked': linked};
}

/// GET /join/:token
sealed class JoinResponse implements JsonModel {
  const JoinResponse();

  factory JoinResponse.fromJson(Json j) {
    if (j['status'] == 'valid') {
      return JoinInfo(
        trip: Trip.fromJson(reqMap(j, 'trip')),
        owner: asStringOrNull(j['owner']),
        members: asStringList(j['members']),
        alreadyMember: asBool(j['alreadyMember']),
      );
    }
    return const JoinInvalid();
  }
}

class JoinInvalid extends JoinResponse {
  const JoinInvalid();

  @override
  Json toJson() => {'status': 'invalid'};
}

/// 방장 이름(owner)만 있고 보낸 사람은 모른다.
class JoinInfo extends JoinResponse {
  const JoinInfo({required this.trip, this.owner, this.members = const [], this.alreadyMember = false});

  final Trip trip;
  final String? owner;
  final List<String> members;
  final bool alreadyMember;

  @override
  Json toJson() => {
        'status': 'valid',
        'trip': trip.toJson(),
        'owner': owner,
        'members': members,
        'alreadyMember': alreadyMember,
      };
}
