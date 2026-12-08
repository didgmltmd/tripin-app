// 폴러(명세 §4.9, fake_async): 합치기 · 최소 간격 · 멈춤 조건 · 쓰기 중 응답 버림 · 같은 값 무시 · 401 멈춤 · 과제 루프 ·
// 회차 기록(진단 — 실기기 '장소 목록이 실시간으로 안 바뀜'의 원인을 잡으려고 키마다 마지막 회차·건너뛴 이유·마지막 오류를 남김).
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/cache/resource_cache.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/poll/poller.dart';
import 'package:tripin/util/diag_log.dart';

import '../support/fake_api.dart';

void main() {
  late FakeApi api;
  late ResourceCache cache;
  late Poller poller;
  var editing = false;

  int gets(String path) => api.calls.where((c) => c.method == 'GET' && c.path == path).length;

  void make() {
    api = FakeApi.fromFixtures();
    cache = fakeCache(api);
    editing = false;
    poller = Poller(cache: cache, loginAgain: api.loginAgain, isEditing: () => editing);
  }

  test('같은 키 둘은 하나로, 주기는 짧은 쪽, 첫 회차는 every 뒤', () {
    fakeAsync((fa) {
      make();
      final a = poller.register(ResKey.saves, const Duration(seconds: 4));
      final b = poller.register(ResKey.saves, const Duration(seconds: 2));
      fa.elapse(const Duration(milliseconds: 1999));
      expect(gets('/saves'), 0);
      fa.elapse(const Duration(milliseconds: 2));
      expect(gets('/saves'), 1);
      b();
      fa.elapse(const Duration(seconds: 2));
      expect(gets('/saves'), 1, reason: '하나 풀리면 남은 4초 주기로');
      fa.elapse(const Duration(seconds: 2));
      expect(gets('/saves'), 2);
      a();
      fa.elapse(const Duration(seconds: 20));
      expect(gets('/saves'), 2);
      expect(poller.pollingKeys, isEmpty);
    });
  });

  test('최소 간격 500ms', () {
    fakeAsync((fa) {
      make();
      poller.register(ResKey.trips, const Duration(milliseconds: 100));
      fa.elapse(const Duration(milliseconds: 499));
      expect(gets('/trips'), 0);
      fa.elapse(const Duration(milliseconds: 2));
      expect(gets('/trips'), 1);
      poller.dispose();
    });
  });

  test('멈춤: 앱이 뒤에 있음 · 글 입력 중 · when false — 앞으로 오면 즉시 한 번', () {
    fakeAsync((fa) {
      make();
      var visible = false;
      poller.register(ResKey.saves, const Duration(seconds: 4), () => visible);
      fa.elapse(const Duration(seconds: 8));
      expect(gets('/saves'), 0, reason: '안 보이는 화면');
      visible = true;
      editing = true;
      fa.elapse(const Duration(seconds: 4));
      expect(gets('/saves'), 0, reason: '글 입력 중');
      editing = false;
      poller.setForeground(false);
      fa.elapse(const Duration(seconds: 8));
      expect(gets('/saves'), 0, reason: '앱이 뒤에');
      poller.setForeground(true);
      fa.flushMicrotasks();
      expect(gets('/saves'), 1, reason: '앞으로 오면 즉시');
      poller.dispose();
    });
  });

  test('앞으로 옴·다시 연결의 즉시 1회는 글 입력 중이어도 돈다(키·과제 모두) — 정기 회차는 계속 건너뜀', () {
    fakeAsync((fa) {
      make();
      var runs = 0;
      poller.register(ResKey.saves, const Duration(seconds: 4));
      poller.addTask((c) async => runs += 1, const Duration(seconds: 2));
      editing = true;
      fa.elapse(const Duration(seconds: 8));
      expect(gets('/saves'), 0, reason: '정기 회차는 입력 중이라 건너뜀');
      expect(runs, 0);
      // 앱이 뒤로 갔다가 앞으로(입력 중 그대로)
      poller.setForeground(false);
      poller.setForeground(true);
      fa.flushMicrotasks();
      expect(gets('/saves'), 1, reason: '앞으로 온 즉시 1회');
      expect(runs, 1, reason: '과제(연결 코드 상태)도 같은 규칙');
      // 다시 연결(오프라인 → 다시 시도)도 같은 길
      poller.tickAllNow();
      fa.flushMicrotasks();
      expect(gets('/saves'), 2);
      expect(runs, 2);
      fa.elapse(const Duration(seconds: 8));
      expect(gets('/saves'), 2, reason: '즉시 1회 뒤 정기 회차는 다시 건너뜀');
      expect(runs, 2);
      // 앱이 뒤에 있으면 즉시 1회도 없음
      poller.setForeground(false);
      poller.tickAllNow();
      fa.flushMicrotasks();
      expect(gets('/saves'), 2);
      poller.dispose();
    });
  });

  test('즉시 1회도 쓰기 중 응답은 버림(입력 중이어도 규칙 그대로)', () {
    fakeAsync((fa) {
      make();
      cache.load<TripDetail>(ResKey.trip(1));
      fa.flushMicrotasks();
      final before = cache.peek<TripDetail>(ResKey.trip(1));
      poller.register(ResKey.trip(1), PollEvery.trip);
      editing = true;
      api.serverTrip(1)['inviteUrl'] = 'changed';
      final done = cache.beginWrite([ResKey.trip(1)]);
      poller.setForeground(false);
      poller.setForeground(true);
      fa.flushMicrotasks();
      expect(gets('/trips/1'), greaterThan(1), reason: '즉시 1회는 받음');
      expect(identical(cache.peek<TripDetail>(ResKey.trip(1)), before), isTrue, reason: '쓰기 중 응답은 버림');
      done();
      poller.dispose();
    });
  });

  test('응답이 같으면 캐시에 넣지 않음(다시 그리기 0), 다르면 넣음 + 받기 알림', () {
    fakeAsync((fa) {
      make();
      cache.load<List<Save>>(ResKey.saves);
      fa.flushMicrotasks();
      final first = cache.peek<List<Save>>(ResKey.saves);
      var notified = 0;
      cache.listen(ResKey.saves).addListener(() => notified += 1);
      var polled = 0;
      cache.addFetchListener((k, d) => polled += 1);
      poller.register(ResKey.saves, PollEvery.saves);
      fa.elapse(PollEvery.saves);
      expect(identical(cache.peek<List<Save>>(ResKey.saves), first), isTrue);
      expect(notified, 0);
      expect(polled, 1, reason: '같은 값이어도 회차는 알림(relocating 셈)');
      api.serverSaves.first['title'] = '서버에서 바뀜';
      fa.elapse(PollEvery.saves);
      expect(cache.peek<List<Save>>(ResKey.saves)!.first.title, '서버에서 바뀜');
      expect(identical(cache.peek<List<Save>>(ResKey.saves)![1], first![1]), isTrue);
      expect(notified, 1);
      poller.dispose();
    });
  });

  test('쓰기 중이거나 그사이 세대가 바뀐 응답은 버림', () {
    fakeAsync((fa) {
      make();
      cache.load<TripDetail>(ResKey.trip(1));
      fa.flushMicrotasks();
      final before = cache.peek<TripDetail>(ResKey.trip(1));
      poller.register(ResKey.trip(1), PollEvery.trip);
      api.serverTrip(1)['inviteUrl'] = 'changed';
      final done = cache.beginWrite([ResKey.trip(1)]);
      fa.elapse(PollEvery.trip);
      expect(identical(cache.peek<TripDetail>(ResKey.trip(1)), before), isTrue);
      done();
      fa.elapse(PollEvery.trip);
      expect(cache.peek<TripDetail>(ResKey.trip(1))!.inviteUrl, 'changed');
      poller.dispose();
    });
  });

  test('401: 모두 멈추고 다시 로그인 한 번 → 로그인되면 다시 켜고 즉시 한 번', () {
    fakeAsync((fa) {
      make();
      var opened = 0;
      api.setLoginHandler((r) async {
        opened += 1;
        return const User(id: 1, nickname: '지우');
      });
      poller.register(ResKey.saves, PollEvery.saves);
      poller.register(ResKey.trips, const Duration(seconds: 5));
      api.failNext('GET', '/saves', status: 401);
      fa.elapse(PollEvery.saves);
      fa.flushMicrotasks();
      expect(opened, 1);
      expect(poller.halted, isFalse, reason: '로그인돼서 다시 켬');
      expect(gets('/saves'), 2, reason: '실패 1 + 재개 즉시 1');
      poller.dispose();
    });
  });

  test('401에서 시트를 닫으면 멈춘 채, onSignedIn이면 다시 켬', () {
    fakeAsync((fa) {
      make();
      api.setLoginHandler((r) async => null);
      poller.register(ResKey.saves, PollEvery.saves);
      api.failNext('GET', '/saves', status: 401);
      fa.elapse(PollEvery.saves);
      fa.flushMicrotasks();
      expect(poller.halted, isTrue);
      fa.elapse(const Duration(seconds: 20));
      expect(gets('/saves'), 1);
      poller.onSignedIn();
      fa.flushMicrotasks();
      expect(gets('/saves'), 2);
      poller.dispose();
    });
  });

  test('과제 루프(연결 코드): every마다, 401이면 멈춤, 해제하면 끝', () {
    fakeAsync((fa) {
      make();
      api.setLoginHandler((r) async => null);
      var runs = 0;
      var fail = false;
      final off = poller.addTask((cancel) async {
        runs += 1;
        if (fail) throw const ApiError(401, ApiCode.unauthorized, '');
      }, PollEvery.connect);
      fa.elapse(const Duration(seconds: 6));
      expect(runs, 3);
      fail = true;
      fa.elapse(PollEvery.connect);
      fa.flushMicrotasks();
      expect(poller.halted, isTrue);
      fa.elapse(const Duration(seconds: 10));
      expect(runs, 4);
      off();
      poller.dispose();
    });
  });

  test('그 밖 오류는 조용히 다음 회차', () {
    fakeAsync((fa) {
      make();
      poller.register(ResKey.saves, PollEvery.saves);
      api.failNext('GET', '/saves', offline: true);
      fa.elapse(PollEvery.saves);
      expect(api.offline.isOffline, isTrue);
      fa.elapse(PollEvery.saves);
      expect(gets('/saves'), 2);
      expect(api.offline.isOffline, isFalse);
      poller.dispose();
    });
  });

  group('회차 기록(진단)', () {
    PollStat stat(String name) => poller.stats.firstWhere((s) => s.name == name);
    List<String> diag() => [for (final e in DiagLog.events) '${e.tag} ${e.text}'];

    setUp(() {
      DiagLog.debugEnabled = true;
      DiagLog.clear();
    });
    tearDown(() {
      DiagLog.debugEnabled = null;
      DiagLog.clear();
    });

    test('키마다 마지막 회차 결과·건너뛴 이유·받은 건수·횟수를 남기고, 결과가 바뀔 때·반영·오류는 진단 기록에도', () {
      fakeAsync((fa) {
        make();
        var visible = false;
        poller.register(ResKey.saves, PollEvery.saves, () => visible);
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.skipHidden);
        visible = true;
        editing = true;
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.skipEditing);
        editing = false;
        poller.setForeground(false);
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.skipBackground);
        poller.setForeground(true);
        fa.flushMicrotasks();
        final n = api.serverSaves.length;
        expect(stat('saves').result, PollResult.applied, reason: '앞으로 온 즉시 1회 — 캐시에 처음 넣음');
        expect(stat('saves').size, n);
        expect(stat('saves').fetchedAt, isNotNull);
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.same);
        fa.elapse(PollEvery.saves);
        expect(stat('saves').counts[PollResult.same], 2);
        api.failNext('GET', '/saves', status: 404);
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.error);
        expect(stat('saves').error, 'ApiError 404 notFound');
        expect(stat('saves').errorAt, isNotNull);
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.same, reason: '다음 회차는 다시 받음');
        expect(stat('saves').error, 'ApiError 404 notFound', reason: '마지막 오류는 남겨 둠');
        expect(stat('saves').counts[PollResult.skipHidden], 1);
        expect(stat('saves').counts[PollResult.skipEditing], 1);
        expect(stat('saves').counts[PollResult.skipBackground], 1);
        expect(diag(), [
          'poll saves ${PollResult.skipHidden.label}',
          'poll saves ${PollResult.skipEditing.label}',
          'app 앱 뒤',
          'poll saves ${PollResult.skipBackground.label}',
          'app 앱 앞',
          'poll saves ${PollResult.applied.label} $n건',
          'poll saves ${PollResult.same.label} $n건',
          'poll saves ${PollResult.error.label} · ApiError 404 notFound',
          'poll saves ${PollResult.same.label} $n건',
        ], reason: '같은 결과가 이어지면 한 번만(반영·오류는 매번)');
        poller.dispose();
      });
    });

    test('쓰기 가드로 버린 응답과 응답 해석 실패도 남김(화면에는 조용히)', () {
      fakeAsync((fa) {
        make();
        cache.load<TripDetail>(ResKey.trip(1));
        fa.flushMicrotasks();
        poller.register(ResKey.trip(1), PollEvery.trip);
        final done = cache.beginWrite([ResKey.trip(1)]);
        fa.elapse(PollEvery.trip);
        expect(stat('trip_1').result, PollResult.droppedWriting);
        done();
        poller.register(ResKey.saves, PollEvery.saves);
        api.serverSaves.add({'title': 'id 없는 저장'});
        fa.elapse(PollEvery.saves);
        expect(stat('saves').result, PollResult.error);
        expect(stat('saves').error, startsWith('ApiError 0 server · FormatException: '), reason: '해석 실패 = status 0 + 원인 문구(본문은 담지 않음)');
        expect(stat('saves').error, isNot(contains('id 없는 저장')));
        poller.dispose();
      });
    });

    test('과제(연결 코드 상태)도 이름으로 남김 · 진단이 꺼져 있으면 회차 기록만(진단 기록 0)', () {
      fakeAsync((fa) {
        DiagLog.debugEnabled = false;
        make();
        var runs = 0;
        poller.addTask((c) async => runs += 1, const Duration(seconds: 2), null, 'connect-code');
        fa.elapse(const Duration(seconds: 2));
        expect(runs, 1);
        expect(stat('connect-code').result, PollResult.ran);
        poller.addTask((c) async => throw const FormatException('모양이 달라요'), const Duration(seconds: 2), null, 'broken');
        fa.elapse(const Duration(seconds: 2));
        expect(stat('broken').result, PollResult.error);
        expect(stat('broken').error, 'FormatException: 모양이 달라요');
        expect(DiagLog.events, isEmpty);
        poller.dispose();
      });
    });
  });
}
