// 공용 시연 백엔드에서 읽기(GET) 요청만 보내 고정 자료를 저장한다(명세 §4.5·§10.3).
//
//   dart run tool/capture_fixtures.dart --origin http://127.0.0.1:3100 \
//     --demo-json D:\orca\tripin-app\.dev\pristine-demo.json --out test/fixtures/api
//
// 규칙
// - 이 파일에는 읽기 말고 다른 메서드가 없다(test/unit/capture_tool_test.dart가 소스를 검사한다).
// - sid는 요청 머리에만 쓰고 파일에 남기지 않는다. 초대·링크 토큰은 TEST_INVITE·TEST_LINK로 바꿔 저장한다.
// - 요청마다 10초 시간 제한, 끝에는 언제나 client.close(force: true).
// - 주소는 127.0.0.1·localhost만 받는다(운영 주소 보호).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

const _timeout = Duration(seconds: 10);
const kTestInvite = 'TEST_INVITE';
const kTestLink = 'TEST_LINK';

Future<void> main(List<String> args) async {
  final opts = _parseArgs(args);
  final origin = opts['origin'] ?? 'http://127.0.0.1:3100';
  final demoPath = opts['demo-json'];
  final outDir = opts['out'] ?? 'test/fixtures/api';
  final originUri = Uri.parse(origin);
  if (originUri.scheme != 'http' || !(originUri.host == '127.0.0.1' || originUri.host == 'localhost')) {
    stderr.writeln('로컬 백엔드(127.0.0.1·localhost)만 받아요: $origin');
    exitCode = 2;
    return;
  }
  if (demoPath == null) {
    stderr.writeln('--demo-json 경로가 필요해요');
    exitCode = 2;
    return;
  }
  final demo = jsonDecode(await File(demoPath).readAsString()) as Map<String, Object?>;
  final sid = demo['sid'] as String;
  final tripId = (demo['tripId'] as num?)?.toInt() ?? 1;
  final linkToken = demo['linkToken'] as String?;

  final client = HttpClient()
    ..connectionTimeout = _timeout
    ..idleTimeout = const Duration(seconds: 1)
    ..userAgent = 'TripinFixtureTool/1.0';
  final out = Directory(outDir)..createSync(recursive: true);
  final written = <String>[];
  try {
    Future<Object?> fetch(String path, {bool withSid = true}) async {
      final uri = Uri.parse('$origin/api$path');
      final req = await client.getUrl(uri).timeout(_timeout);
      req.headers.set('accept', 'application/json');
      if (withSid) req.headers.set('cookie', 'sid=$sid');
      final res = await req.close().timeout(_timeout);
      final text = await res.transform(utf8.decoder).join().timeout(_timeout);
      if (res.statusCode != 200) {
        throw HttpException('$path → ${res.statusCode}');
      }
      return jsonDecode(text);
    }

    Future<void> save(String name, Object? body) async {
      final clean = _scrub(body, sid: sid, linkToken: linkToken);
      final f = File('${out.path}/$name');
      await f.writeAsString('${const JsonEncoder.withIndent('  ').convert(clean)}\n');
      written.add(name);
    }

    try {
      await fetch('/session', withSid: false);
    } on Object {
      stderr.writeln('${originUri.port}이 응답하지 않아요');
      exitCode = 3;
      return;
    }

    await save('session.json', await fetch('/session'));
    await save('session_logged_out.json', await fetch('/session', withSid: false));
    await save('saves.json', await fetch('/saves'));
    await save('trips.json', await fetch('/trips'));
    final trip = await fetch('/trips/$tripId');
    await save('trip_$tripId.json', trip);
    await save('plan_$tripId.json', await fetch('/trips/$tripId/plan'));
    if (linkToken != null) {
      await save('link_expired.json', await fetch('/link/${Uri.encodeComponent(linkToken)}'));
    }
    final inviteUrl = (trip as Map<String, Object?>)['inviteUrl'] as String?;
    final inviteToken = inviteUrl == null ? null : Uri.parse(inviteUrl).queryParameters['t'];
    if (inviteToken != null) {
      await save('join_valid.json', await fetch('/join/${Uri.encodeComponent(inviteToken)}'));
    }
    await save('join_invalid.json', await fetch('/join/nope'));
    await save('link_invalid.json', await fetch('/link/nope'));
    stdout.writeln('저장함(${written.length}): ${written.join(', ')}');
  } finally {
    client.close(force: true);
  }
}

/// 비밀값 지우기: sid 글자 → 없앰, inviteUrl의 t= → TEST_INVITE, 프레임 주소 ?t= → TEST_LINK.
Object? _scrub(Object? v, {required String sid, String? linkToken}) {
  if (v is Map) {
    return {
      for (final e in v.entries)
        e.key as String: e.key == 'inviteUrl' && e.value is String
            ? _replaceQueryT(e.value as String, kTestInvite)
            : _scrub(e.value, sid: sid, linkToken: linkToken),
    };
  }
  if (v is List) return [for (final x in v) _scrub(x, sid: sid, linkToken: linkToken)];
  if (v is String) {
    var s = v.replaceAll(sid, '');
    if (s.startsWith('/api/saves/') && s.contains('?t=')) s = _replaceQueryT(s, kTestLink);
    if (linkToken != null) s = s.replaceAll(linkToken, kTestLink);
    return s;
  }
  return v;
}

String _replaceQueryT(String url, String value) => url.replaceFirst(RegExp(r't=[^&#]*'), 't=$value');

Map<String, String> _parseArgs(List<String> args) {
  final m = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a.startsWith('--') && i + 1 < args.length) {
      m[a.substring(2)] = args[i + 1];
      i++;
    }
  }
  return m;
}
