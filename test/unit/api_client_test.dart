// ApiClient(명세 §4.2): 쿠키 가로채기(set-cookie 저장·삭제) · 오류 변환 · readonly 가드 · 오프라인 · 401 다시 로그인 · server 1회 재시도.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/config/user_agent.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/data/api/sid_store.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/offline.dart';

import '../support/fake_adapter.dart';

const sessionBody = {
  'user': {'id': 1, 'nickname': '지우'},
  'links': <Object?>[],
  'methods': <Object?>[],
  'features': {'ai': false, 'places': 'osm'},
  'providers': {'kakao': false, 'google': false},
  'account': null,
};

({ApiClient api, FakeAdapter ad, MemorySidStore sids, OfflineState off}) make(
  AdapterReply Function(RequestOptions o, Object? body) h, {
  String? sid,
  bool readonly = false,
}) {
  final ad = FakeAdapter(h);
  final sids = MemorySidStore(sid);
  final off = OfflineState();
  final api = ApiClient.create(
    sids: sids,
    offline: off,
    origin: 'http://127.0.0.1:3200',
    readonly: readonly,
    adapter: ad,
    retryDelay: Duration.zero,
    userAgent: apiUserAgent(version: '0.1.0', build: '1', platform: 'windows'),
  );
  return (api: api, ad: ad, sids: sids, off: off);
}

void main() {
  group('쿠키', () {
    test('요청마다 cookie: sid=<값>(값이 있을 때만)', () async {
      final c = make((o, b) => AdapterReply(200, sessionBody), sid: 'abc');
      await c.api.getSession();
      expect(c.ad.requests.single.headers['cookie'], 'sid=abc');
      final d = make((o, b) => AdapterReply(200, sessionBody));
      await d.api.getSession();
      expect(d.ad.requests.single.headers.containsKey('cookie'), isFalse);
    });

    test('set-cookie sid 저장 → 다음 요청에 붙음, 같은 값이면 다시 쓰지 않음', () async {
      final c = make((o, b) => AdapterReply(200, {'user': {'id': 9, 'nickname': '새'}}, headers: {
            'set-cookie': ['oauth_state=zzz; Path=/api/auth', 'sid=NEW1; Max-Age=2592000; Path=/; HttpOnly; SameSite=Lax'],
          }));
      await c.api.signup('새');
      expect(c.sids.value, 'NEW1');
      final writes = c.sids.writes;
      await c.api.signup('새');
      expect(c.sids.writes, writes, reason: '같은 값은 저장소에 다시 쓰지 않음');
      expect(c.ad.requests.last.headers['cookie'], 'sid=NEW1');
    });

    test('set-cookie 삭제(빈 값·Max-Age=0·지난 Expires)면 지움', () async {
      for (final h in [
        'sid=; Max-Age=0; Path=/',
        'sid=x; Max-Age=0; Path=/',
        'sid=x; Expires=Thu, 01 Jan 1970 00:00:00 GMT; Path=/',
      ]) {
        final c = make((o, b) => AdapterReply(200, {'ok': true}, headers: {'set-cookie': [h]}), sid: 'old');
        await c.api.logout();
        expect(c.sids.value, isNull, reason: h);
      }
    });

    test('parseSidCookie: Max-Age가 Expires보다 우선, 다른 쿠키는 null', () {
      expect(parseSidCookie('oauth_state=1'), isNull);
      expect(parseSidCookie('sid=a; Max-Age=10; Expires=Thu, 01 Jan 1970 00:00:00 GMT')?.expired, isFalse);
      expect(parseSidCookie('sid=a; Expires=Thu, 01 Jan 2099 00:00:00 GMT')?.expired, isFalse);
      expect(parseSidCookie('sid=a')?.value, 'a');
    });
  });

  group('머리', () {
    test('accept·user-agent(ASCII), content-type은 본문이 있을 때만', () async {
      final c = make((o, b) => AdapterReply(200, {'ok': true}));
      await c.api.logout();
      await c.api.vote(1, 2, VoteValue.like);
      final get = c.ad.requests.first;
      expect(get.headers['accept'], 'application/json');
      expect(get.headers['user-agent'], 'TripinApp/0.1.0+1 (windows)');
      expect(isAsciiHeaderValue(get.headers['user-agent'] as String), isTrue);
      expect(c.ad.requests.first.contentType, isNull);
      expect(c.ad.requests.last.contentType, startsWith('application/json'));
      expect(c.ad.bodies.last, {'value': 'like'});
    });

    test('patchChecklist는 바꾸는 키만, assigneeId: null은 키를 넣고 값 null', () async {
      final c = make((o, b) => AdapterReply(200, {'ok': true}));
      await c.api.patchChecklist(5, done: true);
      await c.api.patchChecklist(5, assigneeId: null);
      await c.api.patchChecklist(5, title: '새 이름');
      expect(c.ad.bodies, [
        {'done': true},
        {'assigneeId': null},
        {'title': '새 이름'},
      ]);
    });

    test('경로의 토큰은 encodeComponent', () async {
      final c = make((o, b) => AdapterReply(200, {'status': 'invalid'}));
      await c.api.getLink('a/b c');
      expect(c.ad.requests.single.uri.toString(), 'http://127.0.0.1:3200/api/link/a%2Fb%20c');
    });
  });

  group('오류 변환', () {
    test('401·403 → unauthorized, 404 → notFound, 400 → badRequest(한글 문구 그대로), 영어 문구는 kServerText', () async {
      Future<ApiError> err(int status, Object body) async {
        final c = make((o, b) => AdapterReply(status, body));
        try {
          await c.api.getTrips(auth: ApiAuth.none);
        } on ApiError catch (e) {
          return e;
        }
        fail('던져야 함');
      }

      expect((await err(401, {'error': '로그인이 필요해요'})).code, ApiCode.unauthorized);
      expect((await err(403, {})).code, ApiCode.unauthorized);
      expect((await err(404, {'error': '여행을 찾을 수 없어요'})).message, '여행을 찾을 수 없어요');
      final bad = await err(400, {'error': 'bad vote'});
      expect(bad.code, ApiCode.badRequest);
      expect(bad.message, kServerText);
      expect(errorText(bad), kServerText);
      final s = await err(503, {'error': 'server error'});
      expect(s.code, ApiCode.server);
    });

    test('2xx인데 JSON이 아니면 server', () async {
      final c = make((o, b) => AdapterReply(200, 'not json'));
      await expectLater(c.api.getTrips(), throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.server)));
    });

    test('연결 실패 → offline(오프라인 켬), 응답이 오면 끔', () async {
      var down = true;
      final c = make((o, b) {
        if (down) throw const SocketExceptionLike();
        return AdapterReply(200, sessionBody);
      });
      await expectLater(c.api.getSession(), throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.offline)));
      expect(c.off.isOffline, isTrue);
      down = false;
      await c.api.getSession();
      expect(c.off.isOffline, isFalse);
    });

    test('오프라인이면 GET 아닌 요청은 보내기 전에 offline', () async {
      final c = make((o, b) => AdapterReply(200, {'ok': true}));
      c.off.set(true);
      await expectLater(c.api.logout(), throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.offline)));
      expect(c.ad.requests, isEmpty);
    });

    test('readonly(시연 서버)면 GET 아닌 요청을 막고 문구는 시연 서버 안내', () async {
      final c = make((o, b) => AdapterReply(200, {'ok': true}), readonly: true);
      await expectLater(
        c.api.vote(1, 1, VoteValue.like),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.badRequest).having((e) => e.message, 'msg', kReadonlyText)),
      );
      expect(c.ad.requests, isEmpty);
      await c.api.getSession();
      expect(c.ad.requests.length, 1);
    });

    test('GET의 server 오류는 한 번만 다시, 쓰기는 다시 보내지 않음', () async {
      var n = 0;
      final c = make((o, b) {
        n += 1;
        return n == 1 ? AdapterReply(500, {'error': 'x'}) : AdapterReply(200, {'trips': <Object?>[]});
      });
      expect(await c.api.getTrips(), isEmpty);
      expect(n, 2);
      n = 0;
      final w = make((o, b) {
        n += 1;
        return AdapterReply(500, {'error': 'x'});
      });
      await expectLater(w.api.createTrip(const TripDraft(city: '도쿄', title: 't')), throwsA(isA<ApiError>()));
      expect(n, 1);
    });

    test('취소 → aborted(조용한 오류, 문구 없음)', () async {
      final c = make((o, b) => AdapterReply(200, sessionBody));
      final t = CancelToken()..cancel();
      await expectLater(
        c.api.getSession(cancel: t),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.aborted)),
      );
      expect(isQuietError(const ApiError(0, ApiCode.cancelled, '')), isTrue);
      expect(errorText(const ApiError(0, ApiCode.aborted, '')), '');
      expect(errorText(const ApiError(0, ApiCode.offline, '')), kOfflineText);
      expect(errorText(Exception('x')), kServerText);
    });
  });

  group('401 다시 로그인', () {
    test('처리기가 있으면 다시 로그인 뒤 auth none으로 한 번 다시 보냄', () async {
      var calls = 0;
      final c = make((o, b) {
        calls += 1;
        return calls == 1 ? AdapterReply(401, {'error': '로그인이 필요해요'}) : AdapterReply(200, {'trips': <Object?>[]});
      });
      var opened = 0;
      c.api.setLoginHandler((r) async {
        opened += 1;
        expect(r, LoginReason.expired);
        return const User(id: 1, nickname: '지우');
      });
      expect(await c.api.getTrips(), isEmpty);
      expect(calls, 2);
      expect(opened, 1);
    });

    test('시트를 닫으면 leave → 취소 훅 → cancelled(401)', () async {
      final c = make((o, b) => AdapterReply(401, {'error': '로그인이 필요해요'}));
      final order = <String>[];
      c.api.setLoginHandler((r) async => null, leave: () async => order.add('leave'));
      c.api.onLoginCancel(() => order.add('clear'));
      await expectLater(
        c.api.getTrips(),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.cancelled).having((e) => e.status, 'status', 401)),
      );
      expect(order, ['leave', 'clear']);
    });

    test('겹쳐도 시트는 하나(같은 Future)', () async {
      final c = make((o, b) => AdapterReply(401, {}));
      var opened = 0;
      c.api.setLoginHandler((r) async {
        opened += 1;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return null;
      });
      final a = c.api.loginAgain();
      final b = c.api.loginAgain();
      expect(identical(a, b), isTrue);
      await a;
      expect(opened, 1);
    });

    test('세션 확인(auth none)은 401이어도 시트를 열지 않음', () async {
      final c = make((o, b) => AdapterReply(401, {}));
      var opened = 0;
      c.api.setLoginHandler((r) async {
        opened += 1;
        return null;
      });
      await expectLater(c.api.getSession(), throwsA(isA<ApiError>()));
      expect(opened, 0);
    });
  });

  test('204(본문 없음)는 성공 · 그 밖의 2xx에 JSON이 없으면 서버 오류(동선 신고·숨기기)', () async {
    final c = make((o, b) => AdapterReply(204, ''));
    await c.api.reportRoute('abcd1234', 'spam');
    await c.api.blockRouteAuthor('abcd1234');
    expect(c.ad.bodies.first, {'reason': 'spam'});
    final d = make((o, b) => AdapterReply(200, ''));
    await expectLater(d.api.blockRouteAuthor('abcd1234'), throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiCode.server)));
  });

  test('claimLink: 400 {ok:false,status}는 던지지 않고 값', () async {
    final c = make((o, b) => AdapterReply(400, {'ok': false, 'status': 'used'}));
    final r = await c.api.claimLink('t');
    expect(r, isA<ClaimFail>().having((x) => x.status, 'status', 'used'));
    final d = make((o, b) => AdapterReply(400, {'error': 'x'}));
    await expectLater(d.api.claimLink('t'), throwsA(isA<ApiError>()));
  });
}

/// 어댑터가 던지는 연결 실패(dio가 DioException(connectionError)로 감쌈).
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}
