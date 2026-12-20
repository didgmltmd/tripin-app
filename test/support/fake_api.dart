// 가짜 API(명세 §10.4): 고정 자료(+ 손 자료)로 답하고 쓰기는 메모리에서 흉내 낸다.
// ApiClient의 운반(send)만 바꿔 끼우므로 오류 변환·401 다시 로그인·readonly·오프라인 규칙은 진짜와 같다.
//
//   final api = FakeApi.fromFixtures();
//   ProviderScope(overrides: fakeDataOverrides(api), child: …)
//
// 실패·지연·오프라인: api.failNext('PUT', '/trips/1/places/9/vote', status: 500) · api.latency = … · api.offlineMode = true
// 순서 시험: api.gate = (method, path) async { await completer.future; }
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/api/sid_store.dart';
import 'package:tripin/data/cache/resource_cache.dart';
import 'package:tripin/data/offline.dart';
import 'package:tripin/data/poll/poller.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/platform/native_auth.dart';

import 'fake_native_auth.dart';
import 'package:tripin/util/clock.dart';
import 'package:tripin/util/prefs.dart';

export 'fake_native_auth.dart';

typedef J = Map<String, Object?>;

/// 고정 자료 파일 하나를 읽는다(cwd = 앱 뿌리).
Object? readFixture(String rel) => jsonDecode(File('test/fixtures/$rel').readAsStringSync());

J _copy(Object? v) => (jsonDecode(jsonEncode(v)) as Map).cast<String, Object?>();

class FakeCall {
  FakeCall(this.method, this.path, this.body);

  final String method;
  final String path;
  final Object? body;

  @override
  String toString() => '$method $path ${body == null ? '' : jsonEncode(body)}';
}

class _Fail {
  _Fail(this.method, this.path, this.status, this.error, this.offline);

  final String? method;
  final Pattern? path;
  final int status;
  final String? error;
  final bool offline;

  bool matches(String m, String p) =>
      (method == null || method == m) && (path == null || (path is String ? p == path : path!.allMatches(p).isNotEmpty));
}

/// 가짜 서버의 공항 표(운영 GET /airports와 같은 꼴)
const List<Map<String, Object?>> kFakeAirports = [
  {'code': 'ICN', 'nameKo': '인천', 'city': '서울', 'tz': 'Asia/Seoul'},
  {'code': 'GMP', 'nameKo': '김포', 'city': '서울', 'tz': 'Asia/Seoul'},
  {'code': 'KIX', 'nameKo': '간사이', 'city': '오사카', 'tz': 'Asia/Tokyo'},
  {'code': 'NRT', 'nameKo': '나리타', 'city': '도쿄', 'tz': 'Asia/Tokyo'},
  {'code': 'HND', 'nameKo': '하네다', 'city': '도쿄', 'tz': 'Asia/Tokyo'},
  {'code': 'FUK', 'nameKo': '후쿠오카', 'city': '후쿠오카', 'tz': 'Asia/Tokyo'},
];

class FakeApi extends ApiClient {
  FakeApi._({required J session, required List<J> saves, required List<J> trips, required Map<int, J> details, required Map<int, J> plans})
      : _session = session,
        _saves = saves,
        _trips = trips,
        _details = details,
        _plans = plans,
        super(dio: Dio(), sids: MemorySidStore(), offline: OfflineState(), readonly: false, retryDelay: Duration.zero);

  /// 시연 고정 자료(test/fixtures/api)로 시작. loggedIn false면 세션이 로그아웃이고 보호된 주소는 401.
  /// saves: 'saves.json' 대신 'hand/saves_unassigned.json' 등.
  factory FakeApi.fromFixtures({bool loggedIn = true, String saves = 'api/saves.json'}) {
    final session = _copy(readFixture(loggedIn ? 'api/session.json' : 'api/session_logged_out.json'));
    final s = (_copy(readFixture(saves))['saves']! as List).map((x) => (x as Map).cast<String, Object?>()).toList();
    final t = (_copy(readFixture('api/trips.json'))['trips']! as List).map((x) => (x as Map).cast<String, Object?>()).toList();
    final api = FakeApi._(
      session: session,
      saves: s,
      trips: t,
      details: {1: _copy(readFixture('api/trip_1.json'))},
      plans: {1: _copy(readFixture('api/plan_1.json'))},
    );
    // 손 자료의 임시 보관함 릴스 id(1·2)가 시연 계정 저장 id와 겹친다. 실제 백엔드는 주인 없는 행을 옮기므로(UPDATE saves SET user_id)
    // 겹칠 수 없다 → 여기서 +100으로 떼어 둔다(I 통합: 옮긴 뒤 격자에 같은 id 두 칸 = GlobalKey 중복이 나던 것).
    final link = _copy(readFixture('api/hand/link_valid.json'));
    for (final s in (link['saves'] as List? ?? const []).cast<Map<String, Object?>>()) {
      s['id'] = (s['id']! as int) + 100;
    }
    api._links['TEST_LINK'] = link;
    api._links['EXPIRED'] = _copy(readFixture('api/link_expired.json'));
    api._invites['TEST_INVITE'] = 1;
    return api;
  }

  // ---------- 메모리 서버 상태 ----------

  J _session;
  final List<J> _saves;
  final List<J> _trips;
  final Map<int, J> _details;
  final Map<int, J> _plans;
  final _links = <String, J>{};
  final _invites = <String, int>{};
  final _connect = <String, String>{};
  int _nextId = 1000;

  /// 보낸 요청 기록(시험이 순서·본문을 잰다).
  final calls = <FakeCall>[];

  /// 요청마다 기다림(기본 없음 — 위젯 시험에 타이머를 남기지 않는다).
  Duration latency = Duration.zero;

  /// true면 모든 요청이 연결 실패(offline).
  bool offlineMode = false;

  /// 응답 전에 부른다(순서 시험: 완료를 쥐고 있다가 풀기).
  Future<void> Function(String method, String path)? gate;

  /// 서버가 답을 '정한 뒤' 돌려주기 전에 부른다 — 그사이 서버 상태가 바뀌어도 이 응답은 낡은 값(앱 복귀 확인과 로그인이 겹침 재현).
  Future<void> Function(String method, String path)? lateGate;

  final _fails = <_Fail>[];

  /// 다음 한 번 그 요청을 실패시킨다(status 500이면 server, 400이면 badRequest, offline이면 연결 실패).
  void failNext(String? method, Pattern? path, {int status = 500, String? error, bool offline = false}) =>
      _fails.add(_Fail(method, path, status, error, offline));

  /// 지금 세션의 사용자 id(null = 로그아웃).
  int? get userId => (_session['user'] as Map?)?['id'] as int?;

  /// 시험이 서버 쪽 값을 바꾼다(폴링·다른 사람의 쓰기 흉내).
  J serverTrip(int id) => _details[id]!;

  /// 서버 쪽 일정(시험이 하루 창 등을 바꿔 넣는다).
  J serverPlan(int id) => _plans[id]!;

  // ---------- 예약 확인 글 읽기(POST·GET /trips/:id/bookings/parse) ----------
  int _bookingStep = 0;

  /// 읽기가 끝났을 때 줄 결과(flights·stays). 칸은 서버처럼 `{value, source, span}`.
  J bookingResult = {
    'flights': [
      {
        'flightNo': {'value': 'OZ102', 'source': 'rule', 'span': null},
        'depIata': {'value': 'ICN', 'source': 'rule', 'span': null},
        'arrIata': {'value': 'NRT', 'source': 'rule', 'span': null},
        'depLocal': {'value': '2027-01-15T09:00', 'source': 'rule', 'span': null},
        'arrLocal': {'value': '2027-01-15T11:20', 'source': 'rule', 'span': null},
        'refLast4': null,
        'forMembers': <Object?>[],
        'warnings': <Object?>[],
      },
      {
        'flightNo': {'value': 'OZ101', 'source': 'ai', 'span': null},
        'depIata': {'value': 'NRT', 'source': 'rule', 'span': null},
        'arrIata': {'value': 'ICN', 'source': 'rule', 'span': null},
        'depLocal': {'value': '2027-01-18T13:20', 'source': 'rule', 'span': null},
        'arrLocal': {'value': '2027-01-18T16:00', 'source': 'rule', 'span': null},
        'refLast4': null,
        'forMembers': <Object?>[],
        'warnings': ['year_guessed'],
      },
    ],
    'stays': [
      {
        'name': {'value': '호텔 그레이서리 신주쿠', 'source': 'rule', 'span': null},
        'address': null,
        'checkIn': {'value': '2027-01-15', 'source': 'rule', 'span': null},
        'checkOut': {'value': '2027-01-18', 'source': 'rule', 'span': null},
        'refLast4': null,
        'forMembers': <Object?>[],
        'warnings': <Object?>[],
      },
    ],
    'missing': <Object?>[],
  };

  /// true면 읽기가 실패로 끝난다(status failed).
  bool bookingFails = false;

  // ---------- 여행 고치기·취향·조건·경비·묵을 동네·달력 ----------

  /// 이 여행에 적용되는 내 취향 답(문항 id → 값)
  final Map<String, String?> tripPrefs = {'dayStart': 'normal', 'walk': null, 'food': 'focus', 'sightShop': null, 'budget': null, 'transport': null, 'rest': null, 'photo': null};

  /// 내 동행 조건(null = 답 없음)
  J? myConditions;

  /// 다른 멤버들이 낸 조건 요약에 더할 사람 수(답한 사람)
  int otherAnswered = 1;

  /// 지출(서버 꼴). 정산은 이 목록과 보낸 기록으로 계산한다.
  final List<J> expenses = [];
  final List<J> payments = [];

  /// GET /calendar 응답(기본은 비어 있음 — 기존 일정 화면에 줄이 생기지 않게)
  J calendar = {'holidays': <Object?>[], 'periods': <Object?>[]};

  /// GET /trips/:id/stay-areas 응답
  J stayAreas = {
    'status': 'ok',
    'algoVersion': 'stay-areas-1',
    'cityKey': 'tokyo',
    'booked': false,
    'basis': {'located': 9, 'farAway': 1, 'analyzing': 0},
    'areas': [
      {
        'key': 'tokyo-shibuya',
        'name': '시부야',
        'nameLocal': '渋谷',
        'lat': 35.658,
        'lng': 139.7016,
        'avgMin': 18,
        'within30': {'count': 7, 'total': 8},
        'reason': '저장한 곳 8곳 중 7곳이 30분 안이에요 (멀리 있는 1곳은 빼고 셌어요)',
        'links': [
          {'provider': 'map', 'label': '시부야 숙소 지도에서 보기', 'url': 'https://www.google.com/maps/search/hotel+shibuya', 'sponsored': false},
        ],
      },
      {
        'key': 'tokyo-shinjuku',
        'name': '신주쿠',
        'nameLocal': '新宿',
        'lat': 35.6909,
        'lng': 139.7003,
        'avgMin': 22,
        'within30': {'count': 6, 'total': 8},
        'reason': '저장한 곳 8곳 중 6곳이 30분 안이에요',
        'links': [
          {'provider': 'map', 'label': '신주쿠 숙소 지도에서 보기', 'url': 'https://www.google.com/maps/search/hotel+shinjuku', 'sponsored': false},
        ],
      },
    ],
    'split': null,
    'cityLinks': <Object?>[],
    'disclosure': null,
  };

  J _settlement(J d) {
    final members = (d['members']! as List).cast<Map<String, Object?>>();
    final name = {for (final m in members) m['id']: m['nickname']};
    final net = <Object?, int>{for (final m in members) m['id']: 0};
    for (final e in expenses) {
      final krw = e['amountKrw']! as int;
      net[e['payerId']] = (net[e['payerId']] ?? 0) + krw;
      final each = krw ~/ members.length;
      for (final m in members) {
        net[m['id']] = net[m['id']]! - each;
      }
    }
    for (final p in payments) {
      net[p['fromUserId']] = (net[p['fromUserId']] ?? 0) + (p['amount']! as int);
      net[p['toUserId']] = (net[p['toUserId']] ?? 0) - (p['amount']! as int);
    }
    final pay = [for (final e in net.entries) if (e.value < 0) [e.key, -e.value]];
    final get = [for (final e in net.entries) if (e.value > 0) [e.key, e.value]];
    final transfers = <Object?>[];
    var i = 0, j = 0;
    while (i < pay.length && j < get.length) {
      final amt = (pay[i][1]! as int) < (get[j][1]! as int) ? pay[i][1]! as int : get[j][1]! as int;
      if (amt > 0) {
        transfers.add({'fromUserId': pay[i][0], 'fromName': name[pay[i][0]], 'toUserId': get[j][0], 'toName': name[get[j][0]], 'amount': amt});
      }
      pay[i][1] = (pay[i][1]! as int) - amt;
      get[j][1] = (get[j][1]! as int) - amt;
      if (pay[i][1] == 0) i++;
      if (get[j][1] == 0) j++;
    }
    return {'currency': 'KRW', 'balances': <Object?>[], 'transfers': transfers, 'method': 'greedy', 'settled': transfers.isEmpty};
  }

  // ---------- 따로 다니는 시간 · 동선 공유 ----------

  final List<J> splits = [];

  /// GET /trips/:id/splits의 제안
  List<J> splitSuggestions = [];

  /// 이 여행의 공유(null = 없음)
  J? share;

  /// GET /routes/:slug 응답들(slug → 응답)
  final Map<String, J> sharedRoutes = {
    'abcd1234': {
      'status': 'valid',
      'route': {
        'slug': 'abcd1234',
        'routeId': 7,
        'title': '도쿄 2일 동선 · 4곳',
        'city': '도쿄',
        'month': '2026-11',
        'dayCount': 2,
        'pace': 'normal',
        'stopCount': 4,
        'unplacedCount': 0,
        'visibility': 'public',
        'visited': true,
        'cloneCount': 12,
        'isMine': false,
        'days': [
          {'index': 0, 'area': '시부야', 'totalKm': 2.4, 'stops': [
            {'placeId': 1, 'name': '츠타야 시부야', 'nameLocal': null, 'category': 'shopping', 'area': '시부야', 'lat': 35.66, 'lng': 139.7, 'stayMin': 80, 'travelMin': null, 'distanceKm': null, 'mode': null, 'reelUrl': null, 'embedUrl': null},
            {'placeId': 2, 'name': '이치란 시부야', 'nameLocal': '一蘭 渋谷', 'category': 'restaurant', 'area': '시부야', 'lat': 35.661, 'lng': 139.701, 'stayMin': 75, 'travelMin': 8, 'distanceKm': 0.5, 'mode': 'walk', 'reelUrl': null, 'embedUrl': null},
          ]},
          {'index': 1, 'area': '아사쿠사', 'totalKm': 1.1, 'stops': [
            {'placeId': 3, 'name': '센소지', 'nameLocal': '浅草寺', 'category': 'sight', 'area': '아사쿠사', 'lat': 35.71, 'lng': 139.79, 'stayMin': 90, 'travelMin': null, 'distanceKm': null, 'mode': null, 'reelUrl': null, 'embedUrl': null},
            {'placeId': 4, 'name': '아사쿠사 멘치', 'nameLocal': null, 'category': 'restaurant', 'area': '아사쿠사', 'lat': 35.712, 'lng': 139.795, 'stayMin': 75, 'travelMin': 18, 'distanceKm': 4.2, 'mode': 'transit', 'reelUrl': null, 'embedUrl': null},
          ]},
        ],
      },
    },
  };

  /// GET /trips/:id/route-suggestions의 routes(기본은 비어 있음 — 기존 일정 화면에 줄이 생기지 않게)
  List<J> routeSuggestions = [];

  // ---------- 여행 기록 영상(GET/POST /trips/:id/recap) ----------

  /// 지금 상태(시험이 바꿔 끼움). POST하면 'making', 그 뒤 recapMakingGets번째 GET부터 'ready'(첫 GET은 POST 뒤 바로 다시 받는 것).
  J recap = {'status': 'none', 'clips': 3, 'minClips': 2, 'usedClips': 0, 'seconds': null, 'videoUrl': null, 'stale': false, 'updatedAt': null};
  int recapMakingGets = 2;
  int _recapGets = 0;

  /// POST /saves로 받은 글(차례대로)
  final List<String> sharedSaves = [];

  // ---------- 추천(GET /trips/:id/suggestions) ----------

  /// true면 내 저장 가운데 그 여행에 안 담은 장소를 추천으로 준다(기본은 빈 목록).
  bool suggestOn = false;

  /// 추천 까닭 글자(차례로 돌려 씀)
  List<String> suggestReasons = const ['취향에 맞는 맛집', '숙소에서 가까워요', '자주 저장한 종류예요'];
  List<J> get serverSaves => _saves;
  /// 서버 쪽 세션(읽기 전용 — 바꾸려면 signup·logout 요청으로).
  J get serverSession => _session;
  void addLink(String token, J body) => _links[token] = body;
  void setConnectStatus(String code, String status) => _connect[code] = status;

  // ---------- 소셜 로그인(POST /auth/:provider/native) ----------
  // 가짜 토큰: 'ok:<subject>'만 통과(그 밖은 401). apple은 nonce가 비면 401. 설정 안 된 공급자는 503(서버 문구 그대로).

  /// 서버에 설정된 공급자(운영 2026-12-10처럼 Apple이 아직 없으면 remove('apple'))
  final nativeConfigured = <String>{'google', 'apple'};
  final _identities = <String, J>{};
  final _userLinks = <int, List<Object?>>{};

  /// 그 로그인이 이미 붙은 계정을 둔다(409·예전 계정으로 로그인 시험). links: 그 계정의 인스타 연결
  void addIdentity(String provider, String subject, J user, {List<Object?> links = const []}) {
    _identities['$provider:$subject'] = user;
    _userLinks[user['id']! as int] = links;
  }

  List<String> _methodsOf(Object? userId) => [
        for (final e in _identities.entries)
          if (e.value['id'] == userId) e.key.split(':').first,
      ];

  // ---------- 인스타 되찾기(백엔드 #86) ----------
  final _recoveries = <String, ({J user, String? username, List<Object?> links, List<J>? saves})>{};

  /// 이 코드 상태를 물으면 서버가 세션을 예전 계정(user)으로 옮긴 것처럼 linked + recovered를 준다(saves를 주면 서버 저장 목록도 그 계정 것으로).
  void recoverOnStatus(String code, J user, {String? username, List<Object?> links = const [], List<J>? saves}) =>
      _recoveries[code] = (user: user, username: username, links: links, saves: saves);

  @override
  Future<RawResponse> send(String path, {required String method, Object? body, CancelToken? cancel}) async {
    calls.add(FakeCall(method, path, body));
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final g = gate;
    if (g != null) await g(method, path);
    if (cancel?.isCancelled ?? false) throw const ApiError(0, ApiCode.aborted, '');
    if (offlineMode) throw const ApiError(0, ApiCode.offline, kOfflineText);
    for (final f in _fails) {
      if (f.matches(method, path)) {
        _fails.remove(f);
        if (f.offline) throw const ApiError(0, ApiCode.offline, kOfflineText);
        return RawResponse(f.status, {'error': f.error ?? 'server error'});
      }
    }
    final r = _route(method, path, body is Map ? body.cast<String, Object?>() : null);
    final snapshot = jsonDecode(jsonEncode(r.$2));
    final lg = lateGate;
    if (lg != null) await lg(method, path);
    return RawResponse(r.$1, snapshot);
  }

  (int, Object?) _err(int status, String msg) => (status, {'error': msg});

  (int, Object?) _route(String method, String path, J? body) {
    final seg = path.split('/').where((s) => s.isNotEmpty).toList();
    final me = _session['user'] as Map?;
    (int, Object?)? needUser() => me == null ? _err(401, '로그인이 필요해요') : null;

    // 세션·계정
    // providers: 서버가 켠 로그인(운영 /api/session과 같은 키) — 이 가짜 서버의 nativeConfigured를 따른다
    if (method == 'GET' && path == '/session') {
      final p = (_session['providers'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
      return (200, {
        ..._session,
        'providers': {...p, for (final x in const ['google', 'apple']) x: nativeConfigured.contains(x)},
      });
    }
    if (method == 'POST' && path == '/signup') {
      final nick = ((body?['nickname'] as String?) ?? '').trim();
      if (nick.isEmpty || nick.length > 20) return _err(400, '닉네임은 1~20자로 입력해 주세요');
      final user = {'id': _nextId++, 'nickname': nick};
      _session = {..._session, 'user': user, 'links': <Object?>[], 'methods': <Object?>[]};
      return (200, {'user': user});
    }
    if (method == 'POST' && seg.length == 3 && seg[0] == 'auth' && seg[2] == 'native') {
      final p = seg[1];
      const names = {'google': '구글', 'kakao': '카카오', 'apple': 'Apple'};
      if (!names.containsKey(p)) return _err(404, '지원하지 않는 로그인이에요');
      if (!nativeConfigured.contains(p)) return _err(503, '${names[p]} 로그인이 아직 설정되지 않았어요');
      final b = body ?? const <String, Object?>{};
      final token = b[p == 'google' ? 'idToken' : 'identityToken'] as String?;
      final nonceOk = p != 'apple' || ((body?['nonce'] as String?) ?? '').isNotEmpty;
      if (token == null || !token.startsWith('ok:') || !nonceOk) return _err(401, '로그인을 확인하지 못했어요');
      final key = '$p:${token.substring(3)}';
      final owner = _identities[key];
      if (me != null && owner != null && owner['id'] != me['id']) return _err(409, '이미 다른 계정에 연결된 로그인이에요');
      final J user = owner ?? (me != null ? me.cast<String, Object?>() : {'id': _nextId++, 'nickname': (body?['name'] as String?) ?? '여행자'});
      _identities[key] = {'id': user['id'], 'nickname': user['nickname']};
      if (me != null) {
        _session = {..._session, 'methods': _methodsOf(me['id'])};
        return (200, {'user': user, 'linked': true});
      }
      _session = {..._session, 'user': user, 'links': _userLinks[user['id']] ?? <Object?>[], 'methods': _methodsOf(user['id'])};
      return (200, {'user': user, 'linked': false});
    }
    if (method == 'POST' && path == '/logout') {
      _session = {..._session, 'user': null, 'links': <Object?>[], 'methods': <Object?>[]};
      return (200, {'ok': true});
    }

    // 링크
    if (seg.length >= 2 && seg[0] == 'link') {
      final token = Uri.decodeComponent(seg[1]);
      final info = _links[token];
      if (method == 'GET' && seg.length == 2) return (200, info ?? {'status': 'invalid'});
      if (method == 'POST' && seg.length == 3 && seg[2] == 'claim') {
        if (needUser() case final e?) return e;
        if (info == null) return (400, {'ok': false, 'status': 'invalid'});
        if (info['status'] != 'valid') return (400, {'ok': false, 'status': info['status']});
        final moved = (info['saves']! as List).length;
        for (final s in (info['saves']! as List).cast<Map<String, Object?>>()) {
          final frames = [for (final f in (s['frames']! as List)) (f as String).replaceAll(RegExp(r'\?t=.*$'), '')];
          _saves.insert(0, {...s, 'frames': frames, 'tripIds': <Object?>[]});
        }
        _links[token] = {'status': 'used', 'username': info['username']};
        return (200, {'ok': true, 'moved': moved, 'username': info['username']});
      }
    }

    // 연결 코드
    if (method == 'POST' && path == '/connect-code') {
      if (needUser() case final e?) return e;
      final code = 'C${_nextId++}';
      _connect[code] = 'pending';
      return (200, {'code': code, 'expiresAt': AppClock.nowMs() + 600000, 'account': null, 'deepLink': null});
    }
    if (method == 'GET' && seg.length == 2 && seg[0] == 'connect-code') {
      if (needUser() case final e?) return e;
      final rec = _recoveries.remove(Uri.decodeComponent(seg[1]));
      if (rec != null) {
        _session = {..._session, 'user': rec.user, 'links': rec.links, 'methods': _methodsOf(rec.user['id'])};
        if (rec.saves != null) {
          _saves
            ..clear()
            ..addAll(rec.saves!);
        }
        return (200, {'status': 'linked', 'username': rec.username, 'recovered': true, 'recoveredUserId': rec.user['id']});
      }
      return (200, {'status': _connect[Uri.decodeComponent(seg[1])] ?? 'invalid', 'username': null});
    }

    // 저장
    if (method == 'GET' && path == '/saves') {
      if (needUser() case final e?) return e;
      return (200, {'saves': _saves});
    }
    // 공유 시트로 저장: 글 속 인스타 게시물 주소 → 새 저장(같은 게시물이면 있던 것, created false)
    if (method == 'POST' && path == '/saves') {
      if (needUser() case final e?) return e;
      final text = (body?['url'] as String?) ?? '';
      final m = RegExp(r'https://(?:www\.)?instagram\.com/(?:reel|reels|p|tv)/([\w-]{5,})').firstMatch(text);
      if (m == null) return (400, {'error': '인스타그램 릴스나 게시물 주소만 저장할 수 있어요', 'code': 'bad_url'});
      sharedSaves.add(text);
      final reelUrl = 'https://www.instagram.com/reel/${m[1]}/';
      final had = _saves.where((x) => x['reelUrl'] == reelUrl).firstOrNull;
      if (had != null) return (200, {'created': false, 'save': had});
      final save = {
        ..._copy(_saves.first),
        'id': _nextId++,
        'title': '',
        'placeGuess': null,
        'placeConfirmed': null,
        'caption': null,
        'frames': <Object?>[],
        'videoUrl': null,
        'reelUrl': reelUrl,
        'embedUrl': '${reelUrl}embed/',
        'tripIds': <Object?>[],
      };
      _saves.insert(0, save);
      return (201, {'created': true, 'save': save});
    }
    if (method == 'PATCH' && seg.length == 2 && seg[0] == 'saves') {
      if (needUser() case final e?) return e;
      final id = int.parse(seg[1]);
      final i = _saves.indexWhere((s) => s['id'] == id);
      if (i < 0) return _err(404, '저장을 찾을 수 없어요');
      final name = body?['placeConfirmed'] as String?;
      final s = {..._saves[i], 'placeConfirmed': name};
      if (name != null) s['title'] = name;
      _saves[i] = s;
      final out = {...s}..remove('tripIds');
      return (200, out);
    }

    // 취향 문항(운영 src/prefs.ts에서 앞 세 문항)
    if (method == 'GET' && path == '/me/prefs') {
      if (needUser() case final e?) return e;
      return (200, {
        'version': 1,
        'answers': tripPrefs,
        'answered': 2,
        'total': 8,
        'consentIg': false,
        'updatedAt': null,
        'questions': [
          {'id': 'dayStart', 'where': ['newTrip', 'settings'], 'title': '하루를 몇 시쯤 시작할까요?', 'options': [
            {'value': 'early', 'label': '일찍', 'hint': '8:30부터'},
            {'value': 'normal', 'label': '보통', 'hint': '10:00부터'},
            {'value': 'late', 'label': '느긋하게', 'hint': '11:30부터'},
          ]},
          {'id': 'walk', 'where': ['newTrip', 'settings'], 'title': '얼마나 걸어도 괜찮아요?', 'options': [
            {'value': 'lots', 'label': '많이 걸어도 좋아요', 'hint': null},
            {'value': 'some', 'label': '적당히', 'hint': null},
            {'value': 'little', 'label': '되도록 조금', 'hint': null},
          ]},
          {'id': 'food', 'where': ['settings'], 'title': '여행에서 먹는 건 얼마나 중요해요?', 'options': [
            {'value': 'focus', 'label': '먹으러 가는 여행', 'hint': null},
            {'value': 'normal', 'label': '끼니는 제대로', 'hint': null},
            {'value': 'light', 'label': '간단히 때워도 돼요', 'hint': null},
          ]},
        ],
      });
    }
    // 공휴일·혼잡 시기(로그인 없이)
    if (method == 'GET' && path.startsWith('/calendar?')) {
      return (200, {'from': '', 'to': '', ...calendar, 'coverage': {'JP': {'until': '2027-12-31'}, 'KR': null}});
    }

    // 공유 동선
    if (seg.isNotEmpty && seg[0] == 'routes' && seg.length >= 2) {
      final slug = seg[1];
      final r = sharedRoutes[slug];
      if (method == 'GET' && seg.length == 2) return (200, r ?? {'status': 'invalid'});
      if (needUser() case final e?) return e;
      if (r == null && share?['slug'] != slug) return (404, {'error': '동선을 찾을 수 없어요'});
      if (method == 'POST' && seg.length == 3 && seg[2] == 'clone') {
        var tripId = body?['tripId'] as int?;
        if (tripId == null) {
          tripId = _nextId++;
          _trips.insert(0, {'id': tripId, 'title': '도쿄 여행', 'city': '도쿄', 'startDate': null, 'endDate': null, 'pace': null, 'tastes': <Object?>[], 'budget': null, 'lodging': null, 'memberCount': 1, 'placeCount': 4});
          _details[tripId] = {
            'trip': {'id': tripId, 'title': '도쿄 여행', 'city': '도쿄', 'startDate': null, 'endDate': null, 'pace': null, 'tastes': <Object?>[], 'budget': null, 'lodging': null, 'isOwner': true},
            'members': [{'id': me!['id'], 'nickname': me['nickname'], 'role': 'owner'}],
            'places': <Object?>[],
            'checklist': <Object?>[],
            'stays': <Object?>[],
            'flights': <Object?>[],
            'inviteUrl': 'http://127.0.0.1:3200/join?t=INV$tripId',
          };
        }
        return (200, {'tripId': tripId, 'added': 4, 'skipped': 0});
      }
      if (method == 'POST' && seg.length == 3 && seg[2] == 'report') return (204, null);
      if (method == 'POST' && seg.length == 3 && seg[2] == 'block') return (204, null);
      if (method == 'PATCH' && seg.length == 2) {
        share?['visibility'] = 'link';
        share?['wantsPublic'] = false;
        return (200, {'visibility': 'link'});
      }
      if (method == 'DELETE' && seg.length == 2) {
        share = null;
        return (200, {'ok': true});
      }
    }
    // 공항 표(로그인 없이)
    if (method == 'GET' && path == '/airports') return (200, {'airports': kFakeAirports});

    // 여행
    if (method == 'GET' && path == '/trips') {
      if (needUser() case final e?) return e;
      return (200, {'trips': _trips});
    }
    if (method == 'POST' && path == '/trips') {
      if (needUser() case final e?) return e;
      final city = ((body?['city'] as String?) ?? '').trim();
      if (city.isEmpty) return _err(400, '도시를 골라주세요');
      final id = _nextId++;
      final trip = {
        'id': id,
        'title': ((body?['title'] as String?) ?? '').trim().isEmpty ? '$city 여행' : body!['title'],
        'city': city,
        'startDate': body?['startDate'],
        'endDate': body?['endDate'],
        'pace': body?['pace'],
        'tastes': body?['tastes'] ?? <Object?>[],
        'budget': body?['budget'],
        'lodging': body?['lodging'],
      };
      _trips.insert(0, {...trip, 'memberCount': 1, 'placeCount': 0});
      _details[id] = {
        'trip': {...trip, 'isOwner': true},
        'members': [
          {'id': me!['id'], 'nickname': me['nickname'], 'role': 'owner'},
        ],
        'places': <Object?>[],
        'checklist': <Object?>[],
        'stays': <Object?>[],
        'flights': <Object?>[],
        'inviteUrl': 'http://127.0.0.1:3200/join?t=INV$id',
      };
      _invites['INV$id'] = id;
      return (200, {'id': id});
    }
    if (seg.length >= 2 && seg[0] == 'trips') {
      if (needUser() case final e?) return e;
      final id = int.tryParse(seg[1]) ?? -1;
      final d = _details[id];
      if (d == null) return _err(404, '여행을 찾을 수 없어요');
      if (method == 'GET' && seg.length == 2) return (200, d);
      if (method == 'GET' && seg.length == 3 && seg[2] == 'plan') {
        return (200, _plans[id] ?? {'days': <Object?>[], 'unplaced': <Object?>[], 'start': null, 'lodging': null});
      }
      // 항공편(내 것만): PUT·DELETE /trips/:id/flights/me/:direction
      if (seg.length == 5 && seg[2] == 'flights' && seg[3] == 'me') {
        final dir = seg[4];
        if (dir != 'arrive' && dir != 'depart') return (400, {'error': '방향이 올바르지 않아요', 'code': 'bad_direction'});
        final flights = (d['flights'] ??= <Object?>[]) as List;
        void drop() => flights.removeWhere((f) => (f as Map)['userId'] == me!['id'] && f['direction'] == dir);
        if (method == 'DELETE') {
          drop();
          return (200, {'ok': true});
        }
        if (method == 'PUT') {
          final b = body ?? const <String, Object?>{};
          final need = dir == 'arrive' ? b['arrLocal'] : b['depLocal'];
          if (need is! String || need.isEmpty) return (400, {'error': '시각을 넣어 주세요', 'code': 'missing_time'});
          drop();
          final flight = {
            'userId': me!['id'],
            'direction': dir,
            'flightNo': body?['flightNo'],
            'depAirport': body?['depAirport'],
            'depLocal': body?['depLocal'],
            'depTz': dir == 'arrive' ? 'Asia/Seoul' : 'Asia/Tokyo',
            'arrAirport': body?['arrAirport'],
            'arrLocal': body?['arrLocal'],
            'arrTz': dir == 'arrive' ? 'Asia/Tokyo' : 'Asia/Seoul',
            'outsideTrip': false,
            'updatedAt': AppClock.nowMs(),
          };
          flights.add(flight);
          return (200, {'flight': flight});
        }
      }
      // 숙소: POST /trips/:id/stays · PATCH·DELETE /trips/:id/stays/:sid
      if (seg.length >= 3 && seg[2] == 'stays') {
        final stays = ((d['stays'] ??= <Object?>[]) as List).cast<Map<String, Object?>>();
        void lodging() => (d['trip']! as Map)['lodging'] = stays.isEmpty ? null : stays.first['name'];
        (int, Object?)? bad() {
          final name = ((body?['name'] as String?) ?? '').trim();
          if (name.isEmpty) return (400, {'error': '숙소 이름을 넣어 주세요', 'code': 'bad_name'});
          if ((body?['checkInDate'] == null) != (body?['checkOutDate'] == null)) return (400, {'error': '날짜를 확인해 주세요', 'code': 'bad_dates'});
          return null;
        }

        if (method == 'POST' && seg.length == 3) {
          if (bad() case final e?) return e;
          final stay = <String, Object?>{
            'id': _nextId++,
            'name': (body!['name']! as String).trim(),
            'saveId': null,
            'address': body['address'],
            'lat': null,
            'lng': null,
            'located': false,
            'geoStatus': 'pending',
            'checkInDate': body['checkInDate'],
            'checkOutDate': body['checkOutDate'],
            'checkInTime': '15:00',
            'checkOutTime': '10:00',
            'everyone': true,
            'memberIds': <Object?>[],
            'source': 'manual',
            'createdBy': me!['id'],
            'outsideTrip': false,
          };
          stays.add(stay);
          lodging();
          return (200, {'stay': stay});
        }
        if (seg.length == 4) {
          final sid = int.tryParse(seg[3]);
          final i = stays.indexWhere((s) => s['id'] == sid);
          if (i < 0) return (404, {'error': '숙소를 찾을 수 없어요', 'code': 'stay_not_found'});
          if (method == 'DELETE') {
            stays.removeAt(i);
            lodging();
            return (200, {'ok': true});
          }
          if (method == 'PATCH') {
            if (bad() case final e?) return e;
            stays[i] = {
              ...stays[i],
              'name': (body!['name']! as String).trim(),
              'address': body['address'],
              'checkInDate': body['checkInDate'],
              'checkOutDate': body['checkOutDate'],
            };
            lodging();
            return (200, {'stay': stays[i]});
          }
        }
      }
      // 예약 확인 글 읽기: POST → 202 running, GET을 부를 때마다 한 단계씩(masking → rules → ai → checking → done)
      if (seg.length >= 4 && seg[2] == 'bookings' && seg[3] == 'parse') {
        if (method == 'POST' && seg.length == 4) {
          final text = ((body?['text'] as String?) ?? '').trim();
          if (text.length < 20) return (400, {'error': '예약 확인 글을 붙여 넣어 주세요', 'code': 'too_short'});
          _bookingStep = 0;
          return (202, {'parseId': 'p_test', 'status': 'running', 'stage': 'masking'});
        }
        if (method == 'GET' && seg.length == 5) {
          if (seg[4] != 'p_test') return (404, {'error': '읽은 결과를 찾을 수 없어요', 'code': 'not_found'});
          _bookingStep++;
          const stages = ['masking', 'rules', 'ai', 'checking'];
          if (_bookingStep < stages.length) {
            return (200, {'parseId': 'p_test', 'status': 'running', 'stage': stages[_bookingStep], if (stages[_bookingStep] == 'ai') 'aiRun': 1});
          }
          if (bookingFails) return (200, {'parseId': 'p_test', 'status': 'failed', 'stage': 'done'});
          return (200, {'parseId': 'p_test', 'status': 'done', 'stage': 'done', 'ai': 'used', ...bookingResult});
        }
      }
      final places = (d['places']! as List).cast<Map<String, Object?>>();
      final members = (d['members']! as List).cast<Map<String, Object?>>();
      // 여행 고치기(방장만)
      if (method == 'PATCH' && seg.length == 2) {
        final trip = d['trip']! as Map<String, Object?>;
        if (trip['isOwner'] != true) return (403, {'error': '방장만 고칠 수 있어요'});
        for (final k in ['title', 'startDate', 'endDate', 'pace']) {
          if (body?.containsKey(k) ?? false) trip[k] = body![k];
        }
        for (final t in _trips.where((x) => x['id'] == id)) {
          for (final k in ['title', 'startDate', 'endDate', 'pace']) {
            if (body?.containsKey(k) ?? false) t[k] = body![k];
          }
        }
        return (200, {...trip}..remove('isOwner'));
      }
      // 이 여행의 내 취향
      if (seg.length == 4 && seg[2] == 'prefs' && seg[3] == 'me') {
        if (method == 'PUT') {
          tripPrefs.addAll(((body?['answers'] as Map?) ?? const {}).cast<String, String?>());
        }
        return (200, {'answers': tripPrefs, 'source': 'trip', 'confirmedAt': AppClock.nowMs()});
      }
      // 동행 조건
      if (seg.length == 3 && seg[2] == 'conditions' && method == 'GET') {
        final mine = myConditions;
        final answered = otherAnswered + (mine == null ? 0 : 1);
        return (200, {
          'mine': mine,
          'summary': {
            'members': members.length,
            'answered': answered,
            'diet': {'vegetarian': 0, 'vegan': 0, 'no_pork': (mine?['diet'] as List? ?? const []).contains('no_pork') ? 1 : 0, 'no_beef': 0, 'halal': 0, 'no_alcohol': 0},
            'allergyPeople': 1 + ((mine?['allergies'] as List? ?? const []).isEmpty ? 0 : 1),
            'walkLimitKm': mine?['walkLimitKm'] ?? 8,
            'esimNo': 0,
          },
          'named': <Object?>[],
        });
      }
      if (seg.length == 4 && seg[2] == 'conditions' && seg[3] == 'me') {
        if (method == 'DELETE') {
          myConditions = null;
          return (200, {'ok': true});
        }
        if (method == 'PUT') {
          final sensitive = ((body?['diet'] as List?) ?? const []).isNotEmpty || ((body?['allergies'] as List?) ?? const []).isNotEmpty;
          if (sensitive && body?['consent'] != true) return (400, {'error': '민감한 정보라 동의가 필요해요', 'code': 'consent_required'});
          myConditions = {
            'diet': body?['diet'] ?? <Object?>[],
            'allergies': body?['allergies'] ?? <Object?>[],
            'walkLimitKm': body?['walkLimitKm'],
            'esim': body?['esim'] ?? 'unknown',
            'shareNames': body?['shareNames'] ?? false,
            'updatedAt': AppClock.nowMs(),
          };
          return (200, {'ok': true});
        }
      }
      // 경비
      if (seg.length == 3 && seg[2] == 'expenses') {
        if (method == 'GET') {
          final total = expenses.fold<int>(0, (a, e) => a + (e['amountKrw']! as int));
          return (200, {'expenses': expenses.reversed.toList(), 'totals': {'krw': total, 'byCategory': <String, Object?>{}, 'byCurrency': <String, Object?>{}}});
        }
        if (method == 'POST') {
          final amount = body?['amount'];
          if (amount is! num || amount <= 0) return (400, {'error': '금액을 확인해 주세요', 'code': 'bad_amount'});
          final cur = (body?['currency'] as String?) ?? 'KRW';
          final rate = cur == 'JPY' ? 9.1 : 1.0;
          final payer = (body?['payerId'] as int?) ?? me!['id'];
          final eid = _nextId++;
          expenses.add({
            'id': eid,
            'payerId': payer,
            'payerName': members.where((m) => m['id'] == payer).firstOrNull?['nickname'] ?? '',
            'amount': amount,
            'currency': cur,
            'amountKrw': (amount * rate).round(),
            'fxRate': rate,
            'fxSource': cur == 'KRW' ? 'same' : 'koreaexim',
            'fxAsOf': null,
            'category': body?['category'] ?? 'etc',
            'memo': body?['memo'],
            'spentOn': '2027-01-15',
            'shares': <Object?>[],
            'createdBy': me!['id'],
            'canEdit': true,
          });
          return (200, {'id': eid});
        }
      }
      if (seg.length == 4 && seg[2] == 'expenses' && method == 'DELETE') {
        final eid = int.tryParse(seg[3]);
        final before = expenses.length;
        expenses.removeWhere((e) => e['id'] == eid);
        return expenses.length == before ? (404, {'error': '지출을 찾을 수 없어요'}) : (200, {'ok': true});
      }
      if (seg.length == 3 && seg[2] == 'settlement' && method == 'GET') return (200, _settlement(d));
      if (seg.length == 4 && seg[2] == 'settlement' && seg[3] == 'payments' && method == 'POST') {
        payments.add({'fromUserId': body?['fromUserId'], 'toUserId': body?['toUserId'], 'amount': body?['amount']});
        return (200, {'id': _nextId++});
      }
      if (seg.length == 3 && seg[2] == 'budget' && method == 'GET') {
        final total = expenses.fold<int>(0, (a, e) => a + (e['amountKrw']! as int));
        return (200, {
          'days': 4,
          'members': members.length,
          'perPerson': {
            'items': [
              {'kind': 'food', 'label': '식비', 'amount': 40000, 'currency': 'JPY', 'amountKrw': 364000, 'basis': '1일 1만엔 × 4일', 'inTotal': true},
              {'kind': 'transit', 'label': '시내 교통', 'amount': 6000, 'currency': 'JPY', 'amountKrw': 54600, 'basis': '1일 1,500엔 × 4일', 'inTotal': true},
              {'kind': 'departure_tax', 'label': '출국세', 'amount': 1000, 'currency': 'JPY', 'amountKrw': 9100, 'basis': '1인 1,000엔', 'inTotal': true},
            ],
            'unknown': ['stay', 'flight'],
            'totalKrw': 427700,
          },
          'spent': {'totalKrw': total, 'perPersonKrw': members.isEmpty ? total : total ~/ members.length},
          'fx': {'currency': 'JPY', 'rate': 9.1, 'asOf': '2026-12-08', 'source': 'koreaexim', 'stale': false},
        });
      }
      if (seg.length == 3 && seg[2] == 'stay-areas' && method == 'GET') return (200, stayAreas);
      // 방장 결정
      if (seg.length == 5 && seg[2] == 'places' && seg[4] == 'decision' && method == 'PUT') {
        if ((d['trip']! as Map)['isOwner'] != true) return (403, {'error': '방장만 할 수 있어요'});
        final tp = int.tryParse(seg[3]);
        for (final p in places0(d)) {
          if (p['tripPlaceId'] == tp) p['decision'] = body?['decision'];
        }
        return (200, {'ok': true, 'places': <Object?>[]});
      }
      // 방문 체크 묶음
      if (seg.length == 3 && seg[2] == 'visits' && method == 'POST') {
        final items = ((body?['items'] as List?) ?? const []).cast<Map<String, Object?>>();
        for (final it in items) {
          for (final p in places0(d)) {
            if (p['tripPlaceId'] == it['tripPlaceId']) p['myVisit'] = it['status'];
          }
        }
        return (200, {'updated': items.length, 'failed': <Object?>[]});
      }
      // 준비물 자동 채우기(두 번째부터는 0)
      if (seg.length == 4 && seg[2] == 'checklist' && seg[3] == 'auto' && method == 'POST') {
        final list = d['checklist']! as List;
        final had = list.any((x) => (x as Map)['title'] == '비지트 재팬 웹 등록');
        if (!had) {
          list.add({'id': _nextId++, 'title': '비지트 재팬 웹 등록', 'scope': 'shared', 'assigneeId': null, 'assigneeName': null, 'done': false, 'doneByName': null});
        }
        return (200, {'added': had ? 0 : 1, 'exists': list.length, 'dismissed': 0});
      }
      // 따로 다니는 시간
      if (seg.length == 3 && seg[2] == 'splits') {
        if (method == 'GET') return (200, {'splits': splits, 'suggestions': splitSuggestions});
        if (method == 'POST') {
          final groups = ((body?['groups'] as List?) ?? const []).cast<List<Object?>>();
          final meet = (body?['meet'] as Map?) ?? const {};
          final tp = meet['tripPlaceId'];
          final place = tp == null ? null : places0(d).where((p) => p['tripPlaceId'] == tp).firstOrNull;
          final split = {
            'id': _nextId++,
            'date': body?['date'],
            'start': body?['start'],
            'end': body?['end'],
            'meet': {'name': place == null ? (meet['name'] ?? '') : ((place['save']! as Map)['title']), 'lat': 35.66, 'lng': 139.7, 'tripPlaceId': tp},
            'groups': [
              for (var i = 0; i < groups.length; i++)
                {'no': i + 1, 'members': [for (final id in groups[i]) {'id': id, 'nickname': members.where((m) => m['id'] == id).firstOrNull?['nickname'] ?? ''}], 'pins': <Object?>[]},
            ],
            'source': body?['source'] ?? 'user',
            'createdBy': me!['nickname'],
            'stale': false,
            'staleReason': null,
          };
          splits.add(split);
          return (201, {'split': split});
        }
      }
      if (seg.length == 4 && seg[2] == 'splits' && method == 'DELETE') {
        splits.removeWhere((x) => x['id'] == int.tryParse(seg[3]));
        return (200, {'ok': true});
      }
      // 동선 공유
      if (seg.length == 3 && seg[2] == 'share') {
        if (method == 'GET') return (200, {'share': share});
        if (method == 'POST') {
          final trip = d['trip']! as Map;
          if (trip['isOwner'] != true) return (403, {'error': '방장만 공유할 수 있어요'});
          final wants = body?['visibility'] == 'public';
          share = {
            'slug': share?['slug'] ?? 'trip${id}slug',
            'url': 'https://tripin.example/r/${share?['slug'] ?? 'trip${id}slug'}',
            'visibility': 'link',
            'wantsPublic': wants,
            'consents': {'pending': wants ? members.length - 1 : 0, 'agreed': 0, 'declined': 0},
            'myConsent': null,
            'cloneCount': null,
          };
          return (200, share);
        }
      }
      if (seg.length == 4 && seg[2] == 'share' && seg[3] == 'consent' && method == 'PUT') {
        share?['myConsent'] = body?['agree'] == true ? 'agree' : 'decline';
        return (200, {'visibility': share?['visibility'] ?? 'link'});
      }
      if (seg.length == 3 && seg[2] == 'recap' && method == 'GET') {
        if (recap['status'] == 'making' && ++_recapGets >= recapMakingGets) {
          recap = {...recap, 'status': 'ready', 'usedClips': recap['clips'], 'seconds': (recap['clips']! as int) * 3.0, 'videoUrl': '/api/trips/${seg[1]}/recap/video?v=abc123', 'stale': false};
        }
        return (200, recap);
      }
      if (seg.length == 3 && seg[2] == 'recap' && method == 'POST') {
        if ((recap['clips']! as int) < (recap['minClips']! as int)) return (409, {'error': '릴스 영상이 2개 이상 있어야 만들 수 있어요', 'code': 'not_enough_clips'});
        _recapGets = 0;
        recap = {...recap, 'status': 'making'};
        return (202, recap);
      }
      if (seg.length == 3 && seg[2] == 'route-suggestions' && method == 'GET') {
        return (200, {'recId': routeSuggestions.isEmpty ? null : 31, 'algoVersion': 'route-1', 'routes': routeSuggestions, 'emptyReason': routeSuggestions.isEmpty ? 'not_enough_routes' : null});
      }
      // 추천: 내 저장 가운데 아직 안 담은 장소(suggestOn일 때만 — 기본은 빈 목록이라 기존 화면 시험에 줄이 생기지 않는다)
      if (method == 'GET' && seg.length == 3 && seg[2] == 'suggestions') {
        final inTrip = {for (final p in places) (p['save']! as Map)['id']};
        final items = <Object?>[];
        if (suggestOn) {
          for (final s in _saves) {
            if (inTrip.contains(s['id']) || ((s['place'] as Map?)?['status']) == 'not_place') continue;
            items.add({
              'recId': 'r_${'${s['id']}'.padLeft(12, '0')}',
              'rank': items.length + 1,
              'saveId': s['id'],
              'cityMatch': 'same',
              'score': 1.0 - items.length * 0.1,
              'reason': suggestReasons[items.length % suggestReasons.length],
              'contributions': <Object?>[],
              'notes': <Object?>[],
              'save': {...s}..remove('tripIds'),
            });
          }
        }
        return (200, {'algoVersion': 'sugg-1', 'generatedAt': AppClock.nowMs(), 'total': items.length, 'items': items});
      }
      if (method == 'POST' && seg.length == 3 && seg[2] == 'places') {
        var added = 0;
        for (final sid in ((body?['saveIds'] as List?) ?? const []).cast<num>()) {
          final s = _saves.where((x) => x['id'] == sid.toInt()).firstOrNull;
          if (s == null || places.any((p) => (p['save']! as Map)['id'] == s['id'])) continue;
          places.add({
            'tripPlaceId': _nextId++,
            'addedBy': me!['nickname'],
            'addedAt': AppClock.nowMs(),
            'votes': {'like': 0, 'dislike': 0, 'must': 0},
            'myVote': null,
            'save': {...s}..remove('tripIds'),
          });
          s['tripIds'] = [...((s['tripIds'] as List?) ?? const []), id];
          added += 1;
        }
        _bumpTrip(id, added);
        return (200, {'added': added});
      }
      if (method == 'DELETE' && seg.length == 4 && seg[2] == 'places') {
        final tp = int.parse(seg[3]);
        final i = places.indexWhere((p) => p['tripPlaceId'] == tp);
        if (i < 0) return _err(404, '장소를 찾을 수 없어요');
        final saveId = (places[i]['save']! as Map)['id'];
        places.removeAt(i);
        for (final s in _saves.where((x) => x['id'] == saveId)) {
          s['tripIds'] = [for (final t in (s['tripIds'] as List? ?? const [])) if (t != id) t];
        }
        _bumpTrip(id, -1);
        return (200, {'ok': true});
      }
      if (method == 'PUT' && seg.length == 5 && seg[4] == 'vote') {
        final tp = int.parse(seg[3]);
        final p = places.where((x) => x['tripPlaceId'] == tp).firstOrNull;
        if (p == null) return _err(404, '장소를 찾을 수 없어요');
        final v = body?['value'];
        if (v != null && !['like', 'dislike', 'must'].contains(v)) return _err(400, 'bad vote');
        final votes = (p['votes']! as Map).cast<String, Object?>();
        final prev = p['myVote'] as String?;
        if (prev != null) votes[prev] = ((votes[prev]! as int) - 1).clamp(0, 1 << 30);
        if (v != null) votes[v as String] = (votes[v]! as int) + 1;
        p['votes'] = votes;
        p['myVote'] = v;
        return (200, {'ok': true});
      }
      if (method == 'POST' && seg.length == 3 && seg[2] == 'checklist') {
        final title = ((body?['title'] as String?) ?? '').trim();
        if (title.isEmpty) return _err(400, '항목을 입력해 주세요');
        final itemId = _nextId++;
        (d['checklist']! as List).add({
          'id': itemId,
          'title': title.length > 60 ? title.substring(0, 60) : title,
          'scope': body?['scope'] == 'personal' ? 'personal' : 'shared',
          'assigneeId': null,
          'assigneeName': null,
          'done': false,
          'doneByName': null,
        });
        return (200, {'id': itemId});
      }
    }
    if (seg.length == 2 && seg[0] == 'checklist') {
      if (needUser() case final e?) return e;
      final itemId = int.parse(seg[1]);
      for (final d in _details.values) {
        final list = (d['checklist']! as List).cast<Map<String, Object?>>();
        final i = list.indexWhere((x) => x['id'] == itemId);
        if (i < 0) continue;
        if (method == 'DELETE') {
          list.removeAt(i);
          return (200, {'ok': true});
        }
        if (method == 'PATCH') {
          final item = list[i];
          if (body?['done'] is bool) {
            item['done'] = body!['done'];
            item['doneByName'] = body['done'] == true ? me!['nickname'] : null;
          }
          if (body?.containsKey('assigneeId') ?? false) {
            final aid = body!['assigneeId'] as int?;
            item['assigneeId'] = aid;
            final m = (d['members']! as List).cast<Map<String, Object?>>().where((x) => x['id'] == aid).firstOrNull;
            item['assigneeName'] = m?['nickname'];
          }
          if (body?['title'] is String) item['title'] = body!['title'];
          return (200, {'ok': true});
        }
      }
      return _err(404, '항목을 찾을 수 없어요');
    }

    // 초대
    if (seg.length == 2 && seg[0] == 'join') {
      final token = Uri.decodeComponent(seg[1]);
      final tripId = _invites[token];
      final d = tripId == null ? null : _details[tripId];
      if (method == 'GET') {
        if (d == null) return (200, {'status': 'invalid'});
        final members = (d['members']! as List).cast<Map<String, Object?>>();
        return (200, {
          'status': 'valid',
          'trip': {...(d['trip']! as Map)}..remove('isOwner'),
          'owner': members.where((m) => m['role'] == 'owner').firstOrNull?['nickname'],
          'members': [for (final m in members) m['nickname']],
          'alreadyMember': me != null && members.any((m) => m['id'] == me['id']),
        });
      }
      if (method == 'POST') {
        if (needUser() case final e?) return e;
        if (d == null) return _err(404, '초대 링크가 올바르지 않아요');
        final members = (d['members']! as List).cast<Map<String, Object?>>();
        if (!members.any((m) => m['id'] == me!['id'])) {
          members.add({'id': me!['id'], 'nickname': me['nickname'], 'role': 'member'});
        }
        return (200, {'tripId': tripId});
      }
    }
    return _err(404, 'not found');
  }

  List<Map<String, Object?>> places0(J d) => (d['places']! as List).cast<Map<String, Object?>>();

  void _bumpTrip(int id, int by) {
    for (final t in _trips.where((x) => x['id'] == id)) {
      final n = ((t['placeCount'] as int?) ?? 0) + by;
      t['placeCount'] = n < 0 ? 0 : n;
    }
  }
}

/// FakeApi 하나로 데이터 계층 공급자를 모두 채운다(위젯 시험 공통). poller는 isEditing 없이(바인딩 무관).
/// liveTyping이면 앱과 같은 '입력 중' 판정(platform/keyboard.dart userIsTyping)을 쓴다(키보드·포커스 시험).
List<Override> fakeDataOverrides(
  FakeApi api, {
  Prefs? prefs,
  Poller? poller,
  ResourceCache? cache,
  bool liveTyping = false,
  NativeAuth? nativeAuth,
}) {
  final c = cache ?? fakeCache(api);
  return [
    // 기기 로그인 SDK는 위젯 시험에 없다 — 늘 가짜(시험이 FakeNativeAuth로 결과를 정함)
    nativeAuthProvider.overrideWithValue(nativeAuth ?? FakeNativeAuth()),
    apiProvider.overrideWithValue(api),
    cacheProvider.overrideWithValue(c),
    pollerProvider.overrideWithValue(
      poller ?? Poller(cache: c, loginAgain: api.loginAgain, isEditing: liveTyping ? null : () => false),
    ),
    offlineProvider.overrideWithValue(api.offline),
    prefsProvider.overrideWithValue(prefs ?? Prefs.memory()),
  ];
}

/// API 하나에 묶인 캐시.
ResourceCache fakeCache(ApiClient api) =>
    ResourceCache(fetch: (k, {cancel, auth = ApiAuth.retry}) => fetchResource(api, k, cancel: cancel, auth: auth));
