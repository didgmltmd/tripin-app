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

  /// 66. 공유 시트(인스타 → 공유 → 트리핀)로 받은 글 속 릴스 주소를 저장. 같은 게시물이면 있던 저장을 돌려준다(created false).
  Future<SharedSaveResult> createSave(String url) =>
      call('/saves', method: 'POST', body: {'url': url}, parse: (j) => SharedSaveResult.fromJson(asMap(j)));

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
  /// 추천 줄에서 담으면 recIds(저장 id → 추천 번호)와 surface 'suggest'를 함께 보낸다(서버가 추천 품질을 잰다). 없으면 그 키를 보내지 않는다.
  Future<int> addPlaces(int tripId, List<int> saveIds, {Map<int, String>? recIds, String? surface}) => call(
        '/trips/$tripId/places',
        method: 'POST',
        body: {
          'saveIds': saveIds,
          if (recIds != null && recIds.isNotEmpty) 'recIds': {for (final e in recIds.entries) '${e.key}': e.value},
          'surface': ?surface,
        },
        parse: (j) => asInt(asMap(j)['added']),
      );

  /// 34. 내 저장에서 이 여행에 어울리는 곳(이미 담은 곳 제외, 같은 도시 → 도시 모름 → 다른 도시, 묶음 안은 추천 순).
  /// 서버 기본 20곳까지 온다.
  Future<List<Suggestion>> getSuggestions(int tripId, {CancelToken? cancel}) => call(
        '/trips/$tripId/suggestions',
        cancel: cancel,
        parse: (j) => asModelList(asMap(j)['items'], Suggestion.fromJson),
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

  // ---------- 항공편·숙소(여행의 정해진 사실) ----------

  /// 26. 공항 표(코드·한국어 이름·도시·시간대). 로그인 없이 받는다.
  Future<List<Airport>> getAirports({CancelToken? cancel}) => call(
        '/airports',
        cancel: cancel,
        auth: ApiAuth.none,
        parse: (j) => asModelList(asMap(j)['airports'], Airport.fromJson),
      );

  /// 27. 내 항공편 저장(같은 방향이면 덮어씀). 400 code: missing_time·bad_flight_no·bad_airport·bad_time.
  Future<MemberFlight> putMyFlight(int tripId, FlightDir dir, FlightInput input) => call(
        '/trips/$tripId/flights/me/${dir.name}',
        method: 'PUT',
        body: input.toJson(),
        parse: (j) => MemberFlight.fromJson(reqMap(asMap(j), 'flight')),
      );

  /// 28. 내 항공편 지우기(없어도 성공).
  Future<void> deleteMyFlight(int tripId, FlightDir dir) =>
      call('/trips/$tripId/flights/me/${dir.name}', method: 'DELETE', parse: (_) {});

  /// 29. 숙소 추가. 409 code stay_overlap(같은 밤이 겹침).
  Future<TripStay> addStay(int tripId, StayInput input) => call(
        '/trips/$tripId/stays',
        method: 'POST',
        body: input.toJson(),
        parse: (j) => TripStay.fromJson(reqMap(asMap(j), 'stay')),
      );

  /// 30. 숙소 고치기(만든 사람·방장).
  Future<TripStay> patchStay(int tripId, int stayId, StayInput input) => call(
        '/trips/$tripId/stays/$stayId',
        method: 'PATCH',
        body: input.toJson(),
        parse: (j) => TripStay.fromJson(reqMap(asMap(j), 'stay')),
      );

  /// 31. 숙소 지우기(만든 사람·방장).
  Future<void> deleteStay(int tripId, int stayId) =>
      call('/trips/$tripId/stays/$stayId', method: 'DELETE', parse: (_) {});

  /// 32. 예약 확인 글 읽기 시작(저장하지 않음). 202 {parseId, status: running}. 409 busy면 진행 중인 parseId가 오류 data에 있다.
  Future<BookingParse> startBookingParse(int tripId, String text) => call(
        '/trips/$tripId/bookings/parse',
        method: 'POST',
        body: {'text': text},
        parse: (j) => BookingParse.fromJson(asMap(j)),
      );

  /// 33. 읽기 진행·결과(1초 간격으로 묻는다). 10분이 지나면 404.
  Future<BookingParse> getBookingParse(int tripId, String parseId, {CancelToken? cancel}) => call(
        '/trips/$tripId/bookings/parse/${_enc(parseId)}',
        cancel: cancel,
        parse: (j) => BookingParse.fromJson(asMap(j)),
      );

  // ---------- 여행 고치기 · 취향 · 조건 · 경비 · 묵을 동네 · 달력 ----------

  /// 35. 여행 정보 고치기(방장만). 보낸 키만 바뀐다 — 날짜는 null을 보내면 지워진다.
  Future<void> patchTrip(int tripId, Map<String, Object?> changes) =>
      call('/trips/$tripId', method: 'PATCH', body: changes, parse: (_) {});

  /// 36. 취향 문항(제목·선택지는 서버가 준다).
  Future<List<PrefQuestion>> getPrefQuestions({CancelToken? cancel}) => call(
        '/me/prefs',
        cancel: cancel,
        parse: (j) => asModelList(asMap(j)['questions'], PrefQuestion.fromJson),
      );

  /// 37. 이 여행에 적용되는 내 취향.
  Future<TripPrefs> getTripPrefs(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/prefs/me', cancel: cancel, parse: (j) => TripPrefs.fromJson(asMap(j)));

  /// 38. 이 여행의 내 취향 저장. saveToProfile이면 내 취향(다음 여행의 처음 값)에도 저장한다.
  Future<TripPrefs> putTripPrefs(int tripId, Map<String, String?> answers, {bool saveToProfile = true}) => call(
        '/trips/$tripId/prefs/me',
        method: 'PUT',
        body: {'answers': answers, 'saveToProfile': saveToProfile},
        parse: (j) => TripPrefs.fromJson(asMap(j)),
      );

  /// 39. 동행 조건(내 것 + 답한 사람들의 숫자 요약).
  Future<ConditionsView> getConditions(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/conditions', cancel: cancel, parse: (j) => ConditionsView.fromJson(asMap(j)));

  /// 40. 내 조건 저장(덮어쓰기). 식이·알레르기가 있으면 consent true가 있어야 한다(400 consent_required).
  Future<void> putMyConditions(int tripId, MemberConditions c, {required bool consent}) =>
      call('/trips/$tripId/conditions/me', method: 'PUT', body: c.toBody(consent: consent), parse: (_) {});

  /// 41. 내 조건 지우기(동의 철회).
  Future<void> deleteMyConditions(int tripId) =>
      call('/trips/$tripId/conditions/me', method: 'DELETE', parse: (_) {});

  /// 42. 경비 목록과 합계.
  Future<ExpenseList> getExpenses(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/expenses', cancel: cancel, parse: (j) => ExpenseList.fromJson(asMap(j)));

  /// 43. 지출 넣기.
  Future<int> addExpense(int tripId, ExpenseInput input) =>
      call('/trips/$tripId/expenses', method: 'POST', body: input.toJson(), parse: (j) => reqInt(asMap(j), 'id'));

  /// 44. 지출 지우기(낸 사람·만든 사람·방장).
  Future<void> deleteExpense(int tripId, int expenseId) =>
      call('/trips/$tripId/expenses/$expenseId', method: 'DELETE', parse: (_) {});

  /// 45. 정산(누가 누구에게 얼마).
  Future<Settlement> getSettlement(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/settlement', cancel: cancel, parse: (j) => Settlement.fromJson(asMap(j)));

  /// 46. '보냈어요' 기록(보낸 사람·받는 사람·방장).
  Future<void> addPayment(int tripId, {required int fromUserId, required int toUserId, required int amount}) => call(
        '/trips/$tripId/settlement/payments',
        method: 'POST',
        body: {'fromUserId': fromUserId, 'toUserId': toUserId, 'amount': amount},
        parse: (_) {},
      );

  /// 47. 1인 예산 어림과 지금까지 쓴 돈.
  Future<Budget> getBudget(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/budget', cancel: cancel, parse: (j) => Budget.fromJson(asMap(j)));

  /// 48. 묵을 동네 추천(담은 장소 기준)과 숙소 찾기 링크.
  Future<StayAreas> getStayAreas(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/stay-areas', cancel: cancel, parse: (j) => StayAreas.fromJson(asMap(j)));

  /// 49. 그 기간의 공휴일·혼잡 시기(일본·한국). 로그인 없이 받는다.
  Future<CalendarInfo> getCalendar(String from, String to, {CancelToken? cancel}) => call(
        '/calendar?from=${_enc(from)}&to=${_enc(to)}&countries=JP,KR',
        cancel: cancel,
        auth: ApiAuth.none,
        parse: (j) => CalendarInfo.fromJson(asMap(j)),
      );

  // ---------- 방장 결정 · 방문 체크 · 준비물 자동 채우기 ----------

  /// 63. 방장 결정('include'|'exclude'|null = 지움).
  Future<void> decidePlace(int tripId, int tp, String? decision) =>
      call('/trips/$tripId/places/$tp/decision', method: 'PUT', body: {'decision': decision}, parse: (_) {});

  /// 64. 여러 장소 방문 체크 한 번에(status 'visited'|'skipped'|null). 돌려주는 값: 저장한 수.
  Future<int> setVisits(int tripId, Map<int, String?> statuses) => call(
        '/trips/$tripId/visits',
        method: 'POST',
        body: {
          'items': [for (final e in statuses.entries) {'tripPlaceId': e.key, 'status': e.value}],
        },
        parse: (j) => asInt(asMap(j)['updated']),
      );

  /// 65. 목적지 규칙으로 준비물 채우기(더하기만). 돌려주는 값: 새로 넣은 수.
  Future<int> autoChecklist(int tripId) =>
      call('/trips/$tripId/checklist/auto', method: 'POST', parse: (j) => asInt(asMap(j)['added']));

  // ---------- 여행 기록 영상 ----------

  /// 67. 기록 영상 상태.
  Future<RecapInfo> getRecap(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/recap', cancel: cancel, parse: (j) => RecapInfo.fromJson(asMap(j)));

  /// 68. 기록 영상 만들기 시작(같은 재료로 이미 만들었으면 그대로). 409 = 영상이 모자람.
  Future<RecapInfo> startRecap(int tripId) =>
      call('/trips/$tripId/recap', method: 'POST', parse: (j) => RecapInfo.fromJson(asMap(j)));

  // ---------- 따로 다니는 시간 ----------

  /// 50. 저장한 블록과 도착·출발 시각에 따른 제안.
  Future<SplitsView> getSplits(int tripId, {CancelToken? cancel}) =>
      call('/trips/$tripId/splits', cancel: cancel, parse: (j) => SplitsView.fromJson(asMap(j)));

  /// 51. 블록 만들기. 409 = 같은 날 겹치는 시간에 이미 있음.
  Future<TripSplit> addSplit(int tripId, SplitInput input) => call(
        '/trips/$tripId/splits',
        method: 'POST',
        body: input.toJson(),
        parse: (j) => TripSplit.fromJson(reqMap(asMap(j), 'split')),
      );

  /// 52. 블록 지우기(만든 멤버·방장).
  Future<void> deleteSplit(int tripId, int splitId) =>
      call('/trips/$tripId/splits/$splitId', method: 'DELETE', parse: (_) {});

  // ---------- 동선 공유 ----------

  /// 53. 이 여행의 공유 상태(없으면 null).
  Future<RouteShare?> getShare(int tripId, {CancelToken? cancel}) => call(
        '/trips/$tripId/share',
        cancel: cancel,
        parse: (j) {
          final s = asMapOrNull(asMap(j)['share']);
          return s == null ? null : RouteShare.fromJson(s);
        },
      );

  /// 54. 방장이 지금 일정을 공유하거나 다시 찍는다(visibility 'link'|'public' — public은 멤버가 모두 동의해야 열린다).
  Future<RouteShare> shareRoute(int tripId, String visibility) =>
      call('/trips/$tripId/share', method: 'POST', body: {'visibility': visibility}, parse: (j) => RouteShare.fromJson(asMap(j)));

  /// 55. 공개 공유에 동의하거나 거절.
  Future<void> consentShare(int tripId, bool agree) =>
      call('/trips/$tripId/share/consent', method: 'PUT', body: {'agree': agree}, parse: (_) {});

  /// 56. 공유 범위를 링크 받은 사람만으로 줄이기.
  Future<void> lowerShare(String slug) =>
      call('/routes/${_enc(slug)}', method: 'PATCH', body: {'visibility': 'link'}, parse: (_) {});

  /// 57. 공유 끊기.
  Future<void> revokeShare(String slug) => call('/routes/${_enc(slug)}', method: 'DELETE', parse: (_) {});

  /// 58. 공유 동선 미리 보기(로그인 없이도).
  Future<SharedRouteResult> getSharedRoute(String slug, {CancelToken? cancel}) => call(
        '/routes/${_enc(slug)}',
        cancel: cancel,
        auth: ApiAuth.none,
        parse: (j) => SharedRouteResult.fromJson(asMap(j)),
      );

  /// 59. 공유 동선을 내 여행에 가져오기(tripId 없으면 새 여행). 돌려주는 값: 그 여행 id와 더한 곳 수.
  Future<({int tripId, int added, int skipped})> cloneRoute(String slug, {int? tripId, int? recId}) => call(
        '/routes/${_enc(slug)}/clone',
        method: 'POST',
        body: {'tripId': ?tripId, 'recId': ?recId},
        parse: (j) {
          final m = asMap(j);
          return (tripId: reqInt(m, 'tripId'), added: asInt(m['added']), skipped: asInt(m['skipped']));
        },
      );

  /// 60. 공개 동선 신고(wrong·spam·inappropriate·other).
  Future<void> reportRoute(String slug, String reason) =>
      call('/routes/${_enc(slug)}/report', method: 'POST', body: {'reason': reason}, parse: (_) {});

  /// 61. 이 공유자의 동선을 숨기기.
  Future<void> blockRouteAuthor(String slug) => call('/routes/${_enc(slug)}/block', method: 'POST', parse: (_) {});

  /// 62. 같은 도시의 공개 동선 추천(내 여행 장소와 겹치는 순).
  Future<RouteSuggestions> getRouteSuggestions(int tripId, {CancelToken? cancel}) => call(
        '/trips/$tripId/route-suggestions',
        cancel: cancel,
        parse: (j) => RouteSuggestions.fromJson(asMap(j)),
      );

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
