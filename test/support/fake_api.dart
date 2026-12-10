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
      final places = (d['places']! as List).cast<Map<String, Object?>>();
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
