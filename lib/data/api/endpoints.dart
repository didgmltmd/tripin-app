// 백엔드 주소마다 타입 붙은 함수(웹 lib/endpoints.ts, 명세 §4.3 — 24개 중 앱이 부르는 것 전부).
// - 2·3 소셜 시작·콜백: 앱은 부르지 않는다(준비 중, §12-1).
// - 12 프레임 이미지: SessionImage(F)가 직접 받는다(frameUrl + authHeaders).
import '../cache/resource_key.dart';
import '../models/models.dart';
import 'api_client.dart';

const _unset = Object();

String _enc(String s) => Uri.encodeComponent(s);

extension TripinEndpoints on ApiClient {
  // ---------- 세션·계정 ----------

  /// 1. 세션 확인은 401 다시 로그인을 열지 않는다(로그아웃이면 user null로 200).
  Future<Session> getSession({CancelToken? cancel}) =>
      call('/session', cancel: cancel, auth: ApiAuth.none, parse: (j) => Session.fromJson(asMap(j)));

  /// 4. 닉네임 가입(언제나 새 사용자). 응답의 set-cookie로 sid가 저장된다.
  Future<User> signup(String nickname) => call(
        '/signup',
        method: 'POST',
        body: {'nickname': nickname},
        auth: ApiAuth.none,
        parse: (j) => User.fromJson(reqMap(asMap(j), 'user')),
      );

  /// 25. 앱 SDK 토큰으로 로그인·연결(provider 'apple'|'google' — 본문은 platform/native_auth.dart). JSON으로만 보낸다(서버가 로그인 CSRF를 막음).
  /// 로그인돼 있으면 지금 계정에 붙이고(linked true — 그 수단이 다른 계정 것이면 409), 아니면 그 수단의 계정으로 로그인·새로 만들고 set-cookie sid.
  /// 401(토큰 거절)은 '세션 끊김'이 아니므로 다시 로그인 시트를 열지 않는다(auth none). 503(서버 설정 없음)·502는 서버 문구 그대로 던진다.
  Future<NativeLoginResult> nativeLogin(String provider, Map<String, Object?> body) => call(
        '/auth/${_enc(provider)}/native',
        method: 'POST',
        body: body,
        auth: ApiAuth.none,
        parse: (j) => NativeLoginResult.fromJson(asMap(j)),
      );

  /// 5.
  Future<void> logout() => call('/logout', method: 'POST', auth: ApiAuth.none, parse: (_) {});

  // ---------- DM 링크(/link) ----------

  /// 6.
  Future<LinkInfo> getLink(String token, {CancelToken? cancel}) =>
      call('/link/${_enc(token)}', cancel: cancel, parse: (j) => LinkInfo.fromJson(asMap(j)));

  /// 7. 400 {ok:false,status}(지났거나 이미 옮김)는 던지지 않고 그 값으로 돌려준다.
  Future<ClaimResult> claimLink(String token) async {
    try {
      return await call('/link/${_enc(token)}/claim', method: 'POST', parse: (j) => ClaimResult.fromJson(asMap(j)));
    } on ApiError catch (e) {
      final status = e.status == 400 ? e.data['status'] : null;
      if (status is String && const ['valid', 'invalid', 'expired', 'used'].contains(status)) {
        return ClaimFail(status: status);
      }
      rethrow;
    }
  }

  // ---------- 인스타 연결 코드(/connect) ----------

  /// 8.
  Future<ConnectCode> issueConnectCode() =>
      call('/connect-code', method: 'POST', parse: (j) => ConnectCode.fromJson(asMap(j)));

  /// 9. 2초 폴링은 auth none으로 부른다(401은 폴러 규칙).
  Future<ConnectStatus> connectStatus(String code, {CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) =>
      call('/connect-code/${_enc(code)}', cancel: cancel, auth: auth, parse: (j) => ConnectStatus.fromJson(asMap(j)));

  // ---------- 저장 ----------

  /// 10. 내 저장 목록(tripIds 있음).
  Future<List<Save>> getSaves({CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) =>
      call('/saves', cancel: cancel, auth: auth, parse: (j) => asModelList(asMap(j)['saves'], Save.fromJson));

  /// 11. 응답은 갱신된 save 하나(tripIds 없음). null이면 캡션에서 찾은 이름으로 되돌린다.
  Future<Save> patchSave(int id, String? placeConfirmed) => call(
        '/saves/$id',
        method: 'PATCH',
        body: {'placeConfirmed': placeConfirmed},
        parse: (j) => Save.fromJson(asMap(j)),
      );

  // ---------- 여행 ----------

  /// 13. 내 여행 목록(memberCount·placeCount 있음, isOwner 없음).
  Future<List<Trip>> getTrips({CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) =>
      call('/trips', cancel: cancel, auth: auth, parse: (j) => asModelList(asMap(j)['trips'], Trip.fromJson));

  /// 14.
  Future<int> createTrip(TripDraft d) =>
      call('/trips', method: 'POST', body: d.toJson(), parse: (j) => reqInt(asMap(j), 'id'));

  /// 15. 여행 상세(trip.isOwner 있음).
  Future<TripDetail> getTrip(int id, {CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) =>
      call('/trips/$id', cancel: cancel, auth: auth, parse: (j) => TripDetail.fromJson(asMap(j)));

  /// 16.
  Future<Plan> getPlan(int id, {CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) =>
      call('/trips/$id/plan', cancel: cancel, auth: auth, parse: (j) => Plan.fromJson(asMap(j)));

  /// 17. 이미 담긴 저장·남의 저장은 세지 않는다(added).
  Future<int> addPlaces(int tripId, List<int> saveIds) => call(
        '/trips/$tripId/places',
        method: 'POST',
        body: {'saveIds': saveIds},
        parse: (j) => asInt(asMap(j)['added']),
      );

  /// 18.
  Future<void> removePlace(int tripId, int tp) =>
      call('/trips/$tripId/places/$tp', method: 'DELETE', parse: (_) {});

  /// 19. null이면 투표 취소.
  Future<void> vote(int tripId, int tp, VoteValue? value) => call(
        '/trips/$tripId/places/$tp/vote',
        method: 'PUT',
        body: {'value': value?.name},
        parse: (_) {},
      );

  /// 20. scope 'shared'|'personal'.
  Future<int> addChecklist(int tripId, String title, String scope) => call(
        '/trips/$tripId/checklist',
        method: 'POST',
        body: {'title': title, 'scope': scope},
        parse: (j) => reqInt(asMap(j), 'id'),
      );

  /// 21. 바꾸는 키만 보낸다. assigneeId: null은 '담당 지우기'(키를 넣고 값 null), 안 주면 키 없음.
  Future<void> patchChecklist(int item, {bool? done, Object? assigneeId = _unset, String? title}) => call(
        '/checklist/$item',
        method: 'PATCH',
        body: {
          'done': ?done,
          if (!identical(assigneeId, _unset)) 'assigneeId': assigneeId,
          'title': ?title,
        },
        parse: (_) {},
      );

  /// 22.
  Future<void> deleteChecklist(int item) => call('/checklist/$item', method: 'DELETE', parse: (_) {});

  // ---------- 초대(/join) ----------

  /// 23.
  Future<JoinResponse> getJoin(String token, {CancelToken? cancel}) =>
      call('/join/${_enc(token)}', cancel: cancel, parse: (j) => JoinResponse.fromJson(asMap(j)));

  /// 24.
  Future<int> joinTrip(String token) =>
      call('/join/${_enc(token)}', method: 'POST', parse: (j) => reqInt(asMap(j), 'tripId'));
}

/// 캐시 키 하나의 값을 받는다(캐시·폴러·명령형 load가 함께 씀). 폴러는 auth none.
Future<Object?> fetchResource(ApiClient api, ResKey key, {CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) {
  switch (key.kind) {
    case ResKind.saves:
      return api.getSaves(cancel: cancel, auth: auth);
    case ResKind.trips:
      return api.getTrips(cancel: cancel, auth: auth);
    case ResKind.trip:
      return api.getTrip(key.id, cancel: cancel, auth: auth);
    case ResKind.plan:
      return api.getPlan(key.id, cancel: cancel, auth: auth);
    case ResKind.session:
      return api.getSession(cancel: cancel);
  }
}
