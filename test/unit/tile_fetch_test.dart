// 타일 받기(TileFetch) 단위 시험: 이 컴퓨터 안 HTTP 서버(127.0.0.1)와 임시 폴더로 네트워크 밖에 나가지 않는다.
// - 연결 재사용(타일마다 새 연결 아님) · User-Agent 그대로
// - 디스크 캐시: 7일 안은 요청 없음 / 7일 지나면 If-Modified-Since → 304면 받아 둔 칸 + 다시 7일 / 서버 실패면 받아 둔 칸
// - 끊기: 받는 중에 끊으면 바로 오류(실패 아님 — 공급자가 빈 그림으로 끝냄)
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
    hold?.complete();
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

  test('받는 중에 끊으면 바로 끝난다(응답을 기다리지 않음)', () async {
    hold = Completer<void>();
    final abort = Completer<void>();
    final f = TileFetch.get(url('/13/2/2.png'), ua, abort: abort.future);
    for (var i = 0; i < 100 && seen.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(seen, hasLength(1), reason: '요청이 서버에 닿음');
    final sw = Stopwatch()..start();
    abort.complete();
    await expectLater(f, throwsA(anything));
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });
}
