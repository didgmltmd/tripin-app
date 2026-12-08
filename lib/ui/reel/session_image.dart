// 프레임 이미지(명세 §6.2-3 SessionImage): ImageProvider<SessionImageKey>, 키 = (절대 주소, 디코드 폭).
// 순서: 메모리(Flutter ImageCache) → 디스크(img/<sha1>) → dio GET(쿠키는 ApiClient 가로채기가 붙임, bytes) → 디스크에 씀
// → instantiateImageCodecWithSize로 '표시 폭 × 기기 배율'로 디코드(원본 크기 디코드 금지).
// 404·401은 5분 동안 다시 받지 않음(실패 목록). 실패하면 부른 위젯이 포스터로 바꾼다. /link 프레임은 ?t= 주소 그대로.
// 앱 시작 때 SessionImage.configure(api:, disk:)를 한 번 부른다(F-c main). 설정 전이면 받지 않고 실패로 끝난다.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../config/env.dart';
import '../../data/api/api_client.dart';
import '../../data/cache/disk_cache.dart';

@immutable
class SessionImageKey {
  const SessionImageKey(this.url, this.width);
  final String url;

  /// 디코드 폭(px)
  final int width;

  @override
  bool operator ==(Object other) => other is SessionImageKey && other.url == url && other.width == width;

  @override
  int get hashCode => Object.hash(url, width);
}

class SessionImage extends ImageProvider<SessionImageKey> {
  /// rel: '/api/saves/1/frames/0' 같은 상대 경로(또는 절대 주소). width: 표시 폭(pt), dpr: 기기 배율
  SessionImage(String rel, {required double width, double dpr = 3})
      : url = frameUrl(rel),
        decodeWidth = (width * dpr).round().clamp(1, 4096);

  final String url;
  final int decodeWidth;

  static ApiClient? _api;
  static DiskCache? _disk;
  static final Map<String, DateTime> _failedUntil = {};

  /// 실패를 기억하는 시간
  static const failTtl = Duration(minutes: 5);

  static void configure({required ApiClient api, DiskCache? disk}) {
    _api = api;
    _disk = disk;
  }

  /// 시험·갤러리 전용: 있으면 디스크·네트워크 대신 이 함수가 바이트를 준다
  @visibleForTesting
  static Future<Uint8List> Function(String url)? debugFetch;

  /// 실패 목록 비우기(사용자 바뀜 등)
  static void clearFailures() => _failedUntil.clear();

  /// 이 주소가 최근 실패했는지(카드가 받기 전에 바로 포스터로)
  static bool recentlyFailed(String rel) {
    final u = _failedUntil[frameUrl(rel)];
    return u != null && DateTime.now().isBefore(u);
  }

  @override
  Future<SessionImageKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(SessionImageKey(url, decodeWidth));

  @override
  ImageStreamCompleter loadImage(SessionImageKey key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load(key), informationCollector: () => [DiagnosticsProperty<String>('url', key.url)]);

  Future<ImageInfo> _load(SessionImageKey key) async {
    final until = _failedUntil[key.url];
    if (until != null && DateTime.now().isBefore(until)) {
      throw StateError('최근 실패한 이미지: ${key.url}');
    }
    final bytes = await _bytes(key.url);
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) => w <= key.width ? ui.TargetImageSize(width: w, height: h) : ui.TargetImageSize(width: key.width),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return ImageInfo(image: frame.image);
  }

  Future<Uint8List> _bytes(String url) async {
    final fake = debugFetch;
    if (fake != null) return fake(url);
    final disk = _disk;
    File? file;
    if (disk != null) {
      try {
        final dir = await disk.imageDir();
        file = File('${dir.path}${Platform.pathSeparator}${sha1.convert(url.codeUnits)}');
        if (await file.exists()) return await file.readAsBytes();
      } catch (_) {
        file = null;
      }
    }
    final api = _api;
    if (api == null) throw StateError('SessionImage.configure 전');
    // validateStatus가 모두 통과라 상태 코드를 직접 본다.
    final res = await api.dio.get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    final status = res.statusCode ?? 0;
    if (status == 404 || status == 401) {
      _failedUntil[url] = DateTime.now().add(failTtl);
      throw StateError('이미지 $status: $url');
    }
    if (status < 200 || status >= 300) throw StateError('이미지 $status: $url');
    final data = Uint8List.fromList(res.data ?? const []);
    if (data.isEmpty) throw StateError('빈 이미지');
    final f = file;
    if (f != null) {
      unawaited(() async {
        try {
          await f.parent.create(recursive: true);
          await f.writeAsBytes(data, flush: false);
        } catch (_) {}
      }());
    }
    return data;
  }

  @override
  bool operator ==(Object other) => other is SessionImage && other.url == url && other.decodeWidth == decodeWidth;

  @override
  int get hashCode => Object.hash(url, decodeWidth);
}
