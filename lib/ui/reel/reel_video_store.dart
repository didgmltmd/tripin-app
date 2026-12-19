// 릴스 영상 받아 두기(서버 Save.videoUrl → 기기 파일). 몰입 보기가 열자마자 재생하려고 쓴다.
// - 순서: 디스크(vid/<sha1>.mp4) → dio로 내려받기(쿠키는 ApiClient 가로채기가 붙임, <이름>.part에 쓰고 끝나면 이름 바꿈).
//   파일로 재생하는 까닭: 플레이어(AVPlayer·ExoPlayer)에 쿠키를 따로 넘기지 않아도 되고, 다시 볼 때 바로 뜨고, 넘길 때 다음 것을 미리 받아 둘 수 있다.
// - 같은 주소를 동시에 달라고 해도 한 번만 받는다. 받는 동안의 진행(0~1)은 progressOf(rel)로 본다.
// - 404·401은 5분 동안 다시 받지 않는다(그사이 몰입 보기는 프레임 사진으로 보여 준다).
// - 폴더가 kMaxBytes를 넘으면 오래 안 본 것부터 지운다(본 파일은 수정 시각을 지금으로 올려 둔다).
// - 앱 시작 때 ReelVideoStore.configure(api:, disk:)를 한 번 부른다(main). 로그아웃이면 DiskCache.clearVideos + clearFailures.
import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../config/env.dart';
import '../../data/api/api_client.dart';
import '../../data/cache/disk_cache.dart';
import '../../util/clock.dart';

class ReelVideoStore {
  ReelVideoStore._();

  /// 영상 폴더 크기 상한(넘으면 오래 안 본 것부터 지움). 릴스 하나가 5~8MB라 40~60개쯤.
  static const int kMaxBytes = 320 * 1024 * 1024;

  /// 실패를 기억하는 시간
  static const failTtl = Duration(minutes: 5);

  static ApiClient? _api;
  static DiskCache? _disk;
  static final Map<String, Future<File>> _inflight = {};
  static final Map<String, ValueNotifier<double>> _progress = {};
  static final Map<String, DateTime> _failedAt = {};

  static void configure({required ApiClient api, DiskCache? disk}) {
    _api = api;
    _disk = disk;
  }

  /// 시험 전용: 있으면 디스크·네트워크 대신 이 함수가 파일을 준다
  @visibleForTesting
  static Future<File> Function(String url)? debugFetch;

  /// 실패 목록 비우기(사용자 바뀜 등)
  static void clearFailures() => _failedAt.clear();

  /// 이 주소가 최근 실패했는지(몰입 보기가 받기 전에 바로 프레임 사진으로)
  static bool recentlyFailed(String rel) => AppClock.within(_failedAt[frameUrl(rel)], failTtl);

  /// 받는 중이면 진행(0~1), 아니면 null
  static ValueListenable<double>? progressOf(String rel) => _progress[frameUrl(rel)];

  /// 영상 파일. 이미 있으면 바로, 없으면 받아서 준다. 실패하면 던진다.
  static Future<File> file(String rel) {
    final url = frameUrl(rel);
    final fake = debugFetch;
    if (fake != null) return fake(url);
    if (AppClock.within(_failedAt[url], failTtl)) return Future.error(StateError('최근 실패한 영상: $url'));
    return _inflight[url] ??= _get(url).whenComplete(() {
      _inflight.remove(url);
      _progress.remove(url); // 듣는 위젯이 남아 있을 수 있어 dispose하지 않는다
    });
  }

  /// 미리 받아 둔다(다음 릴스). 실패는 조용히 넘긴다.
  static void prefetch(String? rel) {
    if (rel == null || rel.isEmpty) return;
    unawaited(file(rel).then<void>((_) {}, onError: (Object _) {}));
  }

  static Future<File> _get(String url) async {
    final api = _api;
    final disk = _disk;
    if (api == null || disk == null) throw StateError('ReelVideoStore.configure 전');
    final dir = await disk.videoDir();
    final out = File('${dir.path}${Platform.pathSeparator}${sha1.convert(url.codeUnits)}.mp4');
    if (await out.exists() && await out.length() > 0) {
      unawaited(_touch(out));
      return out;
    }
    await dir.create(recursive: true);
    final part = File('${out.path}.part');
    final progress = _progress[url] = ValueNotifier<double>(0);
    try {
      // validateStatus가 모두 통과라 상태 코드를 직접 본다(오류 본문이 파일로 남지 않게 .part에 받는다).
      final res = await api.dio.download(
        url,
        part.path,
        options: Options(receiveTimeout: const Duration(seconds: 60)),
        onReceiveProgress: (got, total) {
          if (total > 0) progress.value = (got / total).clamp(0.0, 1.0);
        },
      );
      final status = res.statusCode ?? 0;
      if (status == 404 || status == 401) _failedAt[url] = AppClock.now();
      if (status != 200) throw StateError('영상 $status: $url');
      if (await part.length() == 0) throw StateError('빈 영상');
      final done = await part.rename(out.path);
      unawaited(_trim(dir, keep: done.path));
      return done;
    } on Object {
      try {
        if (await part.exists()) await part.delete();
      } on Object {
        // 남은 .part는 다음에 덮어쓴다.
      }
      rethrow;
    }
  }

  static Future<void> _touch(File f) async {
    try {
      await f.setLastModified(AppClock.now());
    } on Object {
      // 못 올려도 재생에는 지장 없다.
    }
  }

  /// 폴더가 상한을 넘으면 오래 안 본 것부터 지운다(방금 받은 것은 남김).
  static Future<void> _trim(Directory dir, {required String keep}) async {
    try {
      final files = <(File, FileStat)>[];
      await for (final e in dir.list()) {
        if (e is File && e.path.endsWith('.mp4')) files.add((e, await e.stat()));
      }
      var total = files.fold<int>(0, (sum, f) => sum + f.$2.size);
      if (total <= kMaxBytes) return;
      files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final (f, st) in files) {
        if (total <= kMaxBytes) break;
        if (f.path == keep) continue;
        await f.delete();
        total -= st.size;
      }
    } on Object {
      // 정리 실패는 다음 받기 때 다시 한다.
    }
  }
}
