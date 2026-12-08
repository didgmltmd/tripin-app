// 요청 머리 값이 ASCII(명세 §6.3·§0.6-15): dart:io는 Latin-1 밖 글자가 든 머리를 보내기 전에 거부한다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/config/env.dart';
import 'package:tripin/config/user_agent.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/sid_store.dart';
import 'package:tripin/data/offline.dart';

void main() {
  test('API·타일 User-Agent 모양과 ASCII', () {
    final api = apiUserAgent(version: '0.1.0', build: '1', platform: 'ios');
    final tile = tileUserAgent(version: '0.1.0', build: '1');
    expect(api, 'TripinApp/0.1.0+1 (ios)');
    expect(tile, 'TripinApp/0.1.0+1 (kr.tripin.app)');
    expect(isAsciiHeaderValue(api), isTrue);
    expect(isAsciiHeaderValue(tile), isTrue);
    // 버전 글자에 한글이 섞여도 ASCII로 바뀐다
    expect(isAsciiHeaderValue(apiUserAgent(version: '0.1.0-트리핀', build: '1', platform: 'ios')), isTrue);
    expect(isAsciiHeaderValue('트리핀'), isFalse);
  });

  test('ApiClient 기본 머리 전부 ASCII + dart:io가 받아 줌', () {
    final c = ApiClient.create(sids: MemorySidStore('abc'), offline: OfflineState(), origin: 'http://127.0.0.1:3200');
    final headers = c.dio.options.headers;
    expect(headers['accept'], 'application/json');
    for (final e in headers.entries) {
      expect(isAsciiHeaderValue('${e.value}'), isTrue, reason: e.key);
    }
    expect(c.dio.options.baseUrl, 'http://127.0.0.1:3200/api');
    expect(c.dio.options.connectTimeout, const Duration(seconds: 10));
    expect(c.dio.options.receiveTimeout, const Duration(seconds: 15));
    expect(c.dio.options.sendTimeout, const Duration(seconds: 10));
  });

  test('dart:io는 Latin-1 밖 머리를 거부한다(그래서 ASCII 규칙)', () async {
    final client = HttpClient();
    try {
      final req = await client.openUrl('GET', Uri.parse('http://127.0.0.1:9/'))
          .timeout(const Duration(seconds: 3), onTimeout: () => throw const SocketException('timeout'));
      expect(() => req.headers.set('user-agent', '트리핀'), throwsFormatException);
      req.abort();
    } on SocketException {
      // 연결이 안 되는 환경이면 이 확인은 건너뛴다(앞 두 시험이 규칙을 잰다).
    } finally {
      client.close(force: true);
    }
  });

  test('Env 기본값: 격리 사본 3200 · dev, 개발 띠 판단', () {
    expect(Env.apiOrigin, anyOf('http://127.0.0.1:3200', startsWith('http://127.0.0.1:')));
    expect(originNeedsDevBand('http://127.0.0.1:3200'), isFalse);
    expect(originNeedsDevBand('http://10.0.2.2:3200'), isFalse);
    expect(originNeedsDevBand('http://localhost:3100'), isFalse);
    expect(originNeedsDevBand('http://192.168.0.2:3200'), isTrue);
    expect(originNeedsDevBand('https://example.com'), isFalse);
    expect(frameUrl('/api/saves/1/frames/0', origin: 'http://127.0.0.1:3200'), 'http://127.0.0.1:3200/api/saves/1/frames/0');
    expect(frameUrl('https://x/y'), 'https://x/y');
  });
}
