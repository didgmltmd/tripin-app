// 프레임 이미지(명세 §6.2-3 SessionImage): ImageProvider<SessionImageKey>, 키 = (절대 주소, 디코드 폭).
// 순서: 메모리(Flutter ImageCache) → 디스크(img/<sha1>) → dio GET(쿠키는 ApiClient 가로채기가 붙임, bytes) → 디스크에 씀
// → instantiateImageCodecWithSize로 '표시 폭 × 기기 배율'을 버킷(240·480·720·1080·1440)으로 올림한 폭으로 디코드(원본 크기 디코드 금지).
//   버킷이라 키가 표시 폭마다(특히 Hero 비행 중 매 프레임) 바뀌지 않고, 같은 사진이 캐시에 많아야 버킷 수만큼만 쌓인다.
// SessionPhoto: 사진 한 장 위젯(gapless) — 목표 버킷이 아직이면 같은 사진의 이미 디코드된 다른 버킷을 먼저 그리고, 오면 그 자리에서 바꾼다.
// 404·401은 5분 동안 다시 받지 않음(실패 목록). 실패하면 부른 위젯이 포스터로 바꾼다. /link 프레임은 ?t= 주소 그대로.
// 앱 시작 때 SessionImage.configure(api:, disk:)를 한 번 부른다(F-c main). 설정 전이면 받지 않고 실패로 끝난다.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../config/env.dart';
import '../../data/api/api_client.dart';
import '../../data/cache/disk_cache.dart';
import '../../util/clock.dart';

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

/// 디코드 폭 버킷(px). 표시 폭 × 기기 배율을 이 중 처음으로 같거나 큰 값으로 올림한다(넘으면 마지막 값).
const List<int> kDecodeBuckets = [240, 480, 720, 1080, 1440];

/// 표시 픽셀 폭 → 디코드 버킷
int decodeBucket(double px) {
  for (final b in kDecodeBuckets) {
    if (px <= b) return b;
  }
  return kDecodeBuckets.last;
}

class SessionImage extends ImageProvider<SessionImageKey> {
  /// rel: '/api/saves/1/frames/0' 같은 상대 경로(또는 절대 주소). width: 표시 폭(pt), dpr: 기기 배율
  SessionImage(String rel, {required double width, double dpr = 3})
      : url = frameUrl(rel),
        decodeWidth = decodeBucket(width * dpr);

  SessionImage._exact(this.url, this.decodeWidth);

  final String url;

  /// 디코드 폭(px) — 언제나 [kDecodeBuckets] 중 하나
  final int decodeWidth;

  /// 같은 사진(rel)의 버킷 가운데 이미 디코드돼 메모리 캐시에 있는 것(목표 이상에서 가장 작은 것 → 없으면 목표 미만에서 가장 큰 것).
  /// 없으면 null. 목표 버킷이 오기 전 자리를 비우지 않으려고 쓴다(SessionPhoto).
  static SessionImage? cachedNear(String rel, {required double width, double dpr = 3}) {
    final url = frameUrl(rel);
    final want = decodeBucket(width * dpr);
    final cache = PaintingBinding.instance.imageCache;
    bool ready(int b) {
      final st = cache.statusForKey(SessionImageKey(url, b));
      return st.keepAlive || (st.live && !st.pending);
    }

    for (final b in kDecodeBuckets) {
      if (b >= want && ready(b)) return SessionImage._exact(url, b);
    }
    for (final b in kDecodeBuckets.reversed) {
      if (b < want && ready(b)) return SessionImage._exact(url, b);
    }
    return null;
  }

  static ApiClient? _api;
  static DiskCache? _disk;
  /// 404·401로 실패한 주소 → 실패한 시각(앱 시계 — failTtl 창은 AppClock.within으로 잰다)
  static final Map<String, DateTime> _failedAt = {};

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
  static void clearFailures() => _failedAt.clear();

  /// 이 주소가 최근 실패했는지(카드가 받기 전에 바로 포스터로)
  static bool recentlyFailed(String rel) {
    return AppClock.within(_failedAt[frameUrl(rel)], failTtl);
  }

  @override
  Future<SessionImageKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(SessionImageKey(url, decodeWidth));

  @override
  ImageStreamCompleter loadImage(SessionImageKey key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load(key), informationCollector: () => [DiagnosticsProperty<String>('url', key.url)]);

  Future<ImageInfo> _load(SessionImageKey key) async {
    if (AppClock.within(_failedAt[key.url], failTtl)) {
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
      _failedAt[url] = AppClock.now();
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

/// 프레임 사진 한 장(명세 §6.2-3, gapless). 목표 버킷(표시 폭 × 배율)이 아직 메모리에 없으면 같은 사진의 이미 디코드된 다른 버킷을
/// 먼저 그리고, 목표가 오면 그 자리에서 바꾼다 — 그사이 빈 칸(아래 포스터가 비침)이 생기지 않는다.
/// - width: 표시 폭(pt). Hero 비행처럼 크기가 매 프레임 바뀌는 곳은 고정값(목적지 폭)을 준다.
/// - 사진이 바뀌면(rel) 그 사진의 것만 그린다(다른 사진을 붙잡아 두지 않음).
/// - 실패: 그릴 것이 없으면 빈 칸(부른 쪽 아래 층이 보임) + onError(다음 프레임에 한 번).
class SessionPhoto extends StatefulWidget {
  const SessionPhoto(this.rel, {super.key, required this.width, this.fit = BoxFit.cover, this.onError});

  final String rel;
  final double width;
  final BoxFit fit;
  final VoidCallback? onError;

  @override
  State<SessionPhoto> createState() => _SessionPhotoState();
}

class _SessionPhotoState extends State<SessionPhoto> {
  /// 지금 그리는 공급자(목표 또는 같은 사진의 다른 버킷)
  SessionImage? _shown;
  SessionImage? _target;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _errorSent = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SessionPhoto old) {
    super.didUpdateWidget(old);
    if (old.rel != widget.rel) {
      _shown = null;
      _errorSent = false;
    }
    _sync();
  }

  void _sync() {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final target = SessionImage(widget.rel, width: widget.width, dpr: dpr);
    if (target == _target && _shown != null) return;
    _target = target;
    _shown ??= SessionImage.cachedNear(widget.rel, width: widget.width, dpr: dpr) ?? target;
    _unlisten();
    if (_shown == target) return;
    // 목표 버킷을 받아 두었다가 오면 바꾼다(이미 캐시에 있으면 바로 — 동기 호출)
    final stream = target.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (info, sync) {
        info.dispose();
        _unlisten();
        if (!mounted || _target != target) return;
        if (sync) {
          _shown = target;
        } else {
          setState(() => _shown = target);
        }
      },
      // 목표가 실패해도 이미 그리는 다른 버킷은 그대로 둔다
      onError: (_, _) => _unlisten(),
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _unlisten() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _unlisten();
    super.dispose();
  }

  void _failed() {
    if (_errorSent) return;
    _errorSent = true;
    final cb = widget.onError;
    if (cb == null) return;
    // 그리는 중에 불릴 수 있다 → 다음 프레임에(부른 쪽이 setState 해도 되게)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cb();
    });
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const SizedBox.expand();
    return Image(
      image: shown,
      fit: widget.fit,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stack) {
        _failed();
        return const SizedBox.expand();
      },
    );
  }
}
