// 마지막 응답 디스크 보관(SWR 첫 그림, 명세 §4.10).
// - 응답: getApplicationSupportDirectory()/res/<sha1(이름)>.json = {userId, savedAt, body}. 받은 뒤 500ms 모아서 한 번 쓴다.
// - 프레임 이미지 폴더(img/)·응답 폴더 지우기는 로그아웃·사용자 바뀜 때.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'resource_key.dart';

class DiskCache {
  DiskCache({
    Future<Directory> Function()? supportDir,
    Future<Directory> Function()? cacheDir,
    this.debounce = const Duration(milliseconds: 500),
  })  : _supportDir = supportDir ?? getApplicationSupportDirectory,
        _cacheDir = cacheDir ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _supportDir;
  final Future<Directory> Function() _cacheDir;
  final Duration debounce;

  final _pending = <ResKey, ({Object? body, int userId})>{};
  Timer? _timer;

  static String fileName(ResKey k) => '${sha1.convert(utf8.encode(k.diskName))}.json';

  Future<Directory> _resDir() async => Directory('${(await _supportDir()).path}${Platform.pathSeparator}res');

  /// 프레임 이미지 디스크 캐시 폴더(SessionImage가 씀).
  Future<Directory> imageDir() async => Directory('${(await _cacheDir()).path}${Platform.pathSeparator}img');

  /// 릴스 영상 디스크 캐시 폴더(ReelVideoStore가 씀).
  Future<Directory> videoDir() async => Directory('${(await _cacheDir()).path}${Platform.pathSeparator}vid');

  /// 값 쓰기 예약(500ms 모아서 한 번). userId가 없으면(로그아웃) 쓰지 않는다.
  void scheduleWrite(ResKey k, Object? body, {required int? userId}) {
    if (userId == null) return;
    _pending[k] = (body: body, userId: userId);
    _timer ??= Timer(debounce, () => unawaited(flush()));
  }

  /// 예약된 쓰기를 지금 한다.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_pending.isEmpty) return;
    final batch = Map.of(_pending);
    _pending.clear();
    try {
      final dir = await _resDir();
      await dir.create(recursive: true);
      for (final e in batch.entries) {
        final f = File('${dir.path}${Platform.pathSeparator}${fileName(e.key)}');
        final text = jsonEncode({
          'userId': e.value.userId,
          'savedAt': DateTime.now().millisecondsSinceEpoch,
          'body': e.value.body,
        });
        await f.writeAsString(text, flush: true);
      }
    } on Object {
      // 디스크 실패는 첫 그림만 잃는다.
    }
  }

  /// 같은 사용자의 마지막 응답 본문(JSON). 없거나 다른 사용자면 null.
  Future<Object?> readBody(ResKey k, {required int userId}) async {
    try {
      final f = File('${(await _resDir()).path}${Platform.pathSeparator}${fileName(k)}');
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      if (j is! Map || j['userId'] != userId) return null;
      return j['body'];
    } on Object {
      return null;
    }
  }

  /// 첫 그림용: session·saves·trips를 모델로 읽는다(timeout 안에 끝나지 않으면 읽은 것까지만).
  Future<Map<ResKey, Object>> preload(int userId, {Duration timeout = const Duration(milliseconds: 200)}) async {
    final out = <ResKey, Object>{};
    Future<void> one(ResKey k, Object Function(Object body) parse) async {
      final b = await readBody(k, userId: userId);
      if (b == null) return;
      try {
        out[k] = parse(b);
      } on Object {
        // 모양이 바뀐 옛 파일은 버린다.
      }
    }

    try {
      await Future.wait([
        one(ResKey.session, (b) => Session.fromJson(asMap(b))),
        one(ResKey.saves, (b) => asModelList(b, Save.fromJson)),
        one(ResKey.trips, (b) => asModelList(b, Trip.fromJson)),
      ]).timeout(timeout);
    } on TimeoutException {
      // 기다리지 않는다(S1).
    }
    return Map.of(out);
  }

  /// 응답 폴더를 지운다(로그아웃·사용자 바뀜).
  Future<void> clearResponses() async {
    _timer?.cancel();
    _timer = null;
    _pending.clear();
    await _deleteDir(await _resDir());
  }

  /// 프레임 이미지 폴더를 지운다(로그아웃).
  Future<void> clearImages() async => _deleteDir(await imageDir());

  /// 릴스 영상 폴더를 지운다(로그아웃).
  Future<void> clearVideos() async => _deleteDir(await videoDir());

  Future<void> _deleteDir(Directory d) async {
    try {
      if (await d.exists()) await d.delete(recursive: true);
    } on Object {
      // 지우기 실패는 다음 실행에서 사용자 id로 걸러진다.
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
