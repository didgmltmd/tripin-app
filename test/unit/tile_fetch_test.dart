// 타일 받기(TileFetch) 단위 시험: 이 컴퓨터 안 HTTP 서버(127.0.0.1)와 임시 폴더로 네트워크 밖에 나가지 않는다.
// - 연결 재사용(타일마다 새 연결 아님) · User-Agent 그대로
// - 디스크 캐시: 7일 안은 요청 없음 / 7일 지나면 If-Modified-Since → 304면 받아 둔 칸 + 다시 7일 / 서버 실패면 받아 둔 칸
// - 끊기: 연결을 부수지 않는다 — 보낸 뒤에 끊기면 끝까지 받아 캐시에 쓰고 같은 연결을 다시 씀,
//   이미 끊겼거나 연결 자리를 기다리는 중에 끊기면 연결을 잡지 않음(TileCancelled). 이미지 쪽은 끊기는 순간 빈 그림으로 끝냄(map_gestures_test).
// 바인딩을 초기화하지 않는다(flutter_test 바인딩은 HttpClient를 가짜로 바꾼다).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';

void main() {
  late HttpServer server;
  late Directory tmp;
  final ports = <int>{};
  final seen = <HttpHeaders>[];
  var status = 200;
  Completer<void>? hold;

  setUp(() async {
    TileFetch.debugReset();
    ports.clear();
    seen.clear();
    status = 200;
    hold = null;
    tmp = await Directory.systemTemp.createTemp('tripin_tiles_');
    PaperTileProvider.cacheDir = () async => tmp;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      ports.add(req.connectionInfo!.remotePort);
      seen.add(req.headers);
      final h = hold;
      if (h != null) await h.future;
      if (status == 304) {
        req.response.statusCode = 304;
      } else {
        req.response.statusCode = status;
        if (status == 200) req.response.add(Uint8List.fromList(req.uri.path.codeUnits));
      }
      await req.response.close();
    });
  });

  tearDown(() async {
    final h = hold;
    if (h != null && !h.isCompleted) h.complete();
    TileFetch.debugReset();
    PaperTileProvider.cacheDir = null;
    await server.close(force: true);
    await tmp.delete(recursive: true);
  });

  String url(String p) => 'http://127.0.0.1:${server.port}$p';
  const ua = {'User-Agent': 'TripinApp/0.1.0+1 (kr.tripin.app)'};

  test('연결 하나를 다시 쓴다(keep-alive) · User-Agent 그대로', () async {
    PaperTileProvider.cacheDir = null; // 디스크 없이 매번 요청
    for (var i = 0; i < 5; i++) {
      final b = await TileFetch.get(url('/13/$i/1.png'), ua);
      expect(String.fromCharCodes(b), '/13/$i/1.png');
    }
    expect(seen, hasLength(5));
    expect(ports, hasLength(1), reason: '다섯 장이 한 연결로');
    expect(seen.every((h) => h.value('user-agent') == ua['User-Agent']), isTrue);
  });

  test('디스크 캐시: 7일 안은 요청 없음 → 7일 지나면 조건부 요청(304면 받아 둔 칸, 다시 7일) → 서버 실패면 받아 둔 칸', () async {
    final u = url('/13/7/7.png');
    final first = await TileFetch.get(u, ua);
    expect(seen, hasLength(1));
    final file = (await TileFetch.fileFor(u))!;
    // 디스크 쓰기는 응답 뒤에 따로 한다(기다리지 않음) — 바쁜 PC에서도 넉넉히 5초까지
    for (var i = 0; i < 250 && !file.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(file.existsSync(), isTrue);
    // 6일 뒤: 요청 없음
    TileFetch.clock = () => DateTime.now().add(const Duration(days: 6));
    expect(await TileFetch.get(u, ua), first);
    expect(seen, hasLength(1));
    // 8일 뒤: If-Modified-Since로 묻고 304 → 받아 둔 칸
    TileFetch.clock = () => DateTime.now().add(const Duration(days: 8));
    status = 304;
    expect(await TileFetch.get(u, ua), first);
    expect(seen, hasLength(2));
    expect(seen.last.ifModifiedSince, isNotNull);
    // 304로 다시 7일: 같은 '8일 뒤'에 또 물어도 요청 없음
    for (var i = 0; i < 250 && file.lastModifiedSync().isBefore(DateTime.now().add(const Duration(days: 7))); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(await TileFetch.get(u, ua), first);
    expect(seen, hasLength(2));
    // 한참 뒤 서버가 실패해도 받아 둔 칸을 보인다
    TileFetch.clock = () => DateTime.now().add(const Duration(days: 20));
    status = 503;
    expect(await TileFetch.get(u, ua), first);
    expect(seen, hasLength(3));
  });

  test('받아 둔 칸이 없으면 서버 실패는 오류', () async {
    status = 500;
    await expectLater(TileFetch.get(url('/13/1/1.png'), ua), throwsA(isA<HttpException>()));
  });

  /// 서버가 n번째 요청까지 받을 때까지(바쁜 PC에서도 넉넉히 5초)
  Future<void> seenAtLeast(int n) async {
    for (var i = 0; i < 500 && seen.length < n; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(seen.length, greaterThanOrEqualTo(n));
  }

  test('보낸 뒤에 끊겨도 연결을 부수지 않는다: 끝까지 받아 디스크 캐시에 쓰고, 다음 요청이 같은 연결을 쓴다', () async {
    final u = url('/13/2/2.png');
    hold = Completer<void>();
    var gone = false;
    final f = TileFetch.get(u, ua, cancelled: () => gone);
    await seenAtLeast(1);
    gone = true; // 화면 밖으로 나감
    hold!.complete();
    expect(String.fromCharCodes(await f), '/13/2/2.png', reason: '응답을 끝까지 받음(이미지 쪽이 결과를 버림)');
    final file = (await TileFetch.fileFor(u))!;
    for (var i = 0; i < 250 && !file.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(file.existsSync(), isTrue, reason: '다시 보이면 네트워크 없이');
    PaperTileProvider.cacheDir = null; // 다음 칸은 디스크에 쓰지 않음(임시 폴더를 지울 때 쓰는 중이지 않게)
    await TileFetch.get(url('/13/3/3.png'), ua);
    expect(ports, hasLength(1), reason: '끊긴 요청의 연결을 다음 요청이 그대로 씀(dart:io abort는 응답 전이면 연결을 부숨)');
  });

  test('이미 끊긴 받기는 연결을 잡지 않는다(서버에 닿지 않음) · 연결은 그대로', () async {
    PaperTileProvider.cacheDir = null;
    await TileFetch.get(url('/13/0/0.png'), ua);
    await expectLater(TileFetch.get(url('/13/4/4.png'), ua, cancelled: () => true), throwsA(isA<TileCancelled>()));
    await TileFetch.get(url('/13/5/5.png'), ua);
    expect(seen, hasLength(2), reason: '끊긴 받기는 요청을 보내지 않음');
    expect(ports, hasLength(1));
  });

  test('연결 자리(호스트당 6)를 기다리는 중에 끊긴 받기는 연결을 잡지 않고 빠진다 · 연결 6개를 그대로 다시 씀', () async {
    PaperTileProvider.cacheDir = null;
    hold = Completer<void>();
    final busy = [for (var i = 0; i < TileFetch.perHost; i++) TileFetch.get(url('/13/$i/9.png'), ua)];
    await seenAtLeast(TileFetch.perHost);
    var gone = false;
    final waiting = TileFetch.get(url('/13/7/9.png'), ua, cancelled: () => gone);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(seen, hasLength(TileFetch.perHost), reason: '일곱 번째는 자리를 기다림');
    final dropped = expectLater(waiting, throwsA(isA<TileCancelled>()));
    gone = true;
    hold!.complete();
    await Future.wait(busy);
    await dropped;
    await TileFetch.get(url('/13/8/9.png'), ua);
    expect(seen, hasLength(TileFetch.perHost + 1), reason: '끊긴 일곱 번째는 서버에 닿지 않음');
    expect(ports, hasLength(TileFetch.perHost), reason: '연결을 부수지 않아 새 연결이 생기지 않음');
  });
}
