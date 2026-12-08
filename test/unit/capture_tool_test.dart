// 고정 자료 도구는 읽기(GET)만 보낸다(명세 §10.3): 소스에 쓰기 메서드 글자가 0건.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tool/capture_fixtures.dart에 POST·PUT·PATCH·DELETE가 없음', () {
    final src = File('tool/capture_fixtures.dart').readAsStringSync();
    expect(RegExp('POST|PUT|PATCH|DELETE').allMatches(src), isEmpty);
    expect(src, contains('getUrl('));
    expect(RegExp(r'\.(postUrl|putUrl|patchUrl|deleteUrl|openUrl)\(').allMatches(src), isEmpty);
    expect(src, contains('close(force: true)'));
  });

  test('고정 자료에 sid·링크 토큰이 남지 않음', () {
    final demo = File('.dev/pristine-demo.json');
    if (!demo.existsSync()) return; // 격리 백엔드 원본이 없는 기계(CI)에서는 건너뜀
    final text = demo.readAsStringSync();
    final sid = RegExp(r'"sid"\s*:\s*"([^"]+)"').firstMatch(text)?[1];
    final link = RegExp(r'"linkToken"\s*:\s*"([^"]+)"').firstMatch(text)?[1];
    for (final f in Directory('test/fixtures/api').listSync(recursive: true).whereType<File>()) {
      final body = f.readAsStringSync();
      if (sid != null) expect(body.contains(sid), isFalse, reason: f.path);
      if (link != null) expect(body.contains(link), isFalse, reason: f.path);
    }
    final trip = File('test/fixtures/api/trip_1.json').readAsStringSync();
    expect(trip, contains('t=TEST_INVITE'));
  });
}
