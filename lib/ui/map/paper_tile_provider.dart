// 지도 타일(명세 §6.3 PaperTileProvider, §3.6 색 행렬). 받을 때 색 행렬을 한 번 걸어 그린 ui.Image를 ImageCache에 둔다 —
// 타일마다 ColorFiltered 위젯을 쓰지 않는다. 원본 PNG 바이트는 디스크에 캐시(tiles/<sha1>), 라이트·다크·미니 네 벌의 행렬.
// User-Agent는 ASCII만(dart:io는 Latin-1 밖 글자가 든 머리를 거부 — 모든 타일이 실패함, §0.6-15): TripinApp/<버전>+<빌드> (kr.tripin.app).
// 같은 값을 headers['User-Agent']에도 넣어 flutter_map의 OSM 경고 검사를 통과한다.
// 상태(첫 묶음 받음·연속 실패 수)는 health로 알린다(PaperMap이 불러오는 중·실패 상태를 그림).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../config/user_agent.dart';

// grayscale(.92) sepia(.14) contrast(.88) brightness(1.05)
const kMapLight = <double>[0.2572, 0.6458, 0.0663, 0, 16.07, 0.1895, 0.6959, 0.0649, 0, 16.07, 0.1819, 0.6081, 0.1258, 0, 16.07, 0, 0, 0, 1, 0];
// grayscale(.95) sepia(.14) contrast(.82) brightness(1.08) — 작은 지도(위치 블록·지도 띠·하루 지도)
const kMiniLight = <double>[0.2282, 0.6360, 0.0649, 0, 24.79, 0.1861, 0.6611, 0.0635, 0, 24.79, 0.1790, 0.5997, 0.0991, 0, 24.79, 0, 0, 0, 1, 0];
// invert(1) hue-rotate(180deg) grayscale(.85) brightness(.88) contrast(.92)
const kMapDark = <double>[-0.0771, -0.6656, -0.0669, 0, 216.65, -0.1986, -0.5441, -0.0669, 0, 216.65, -0.1986, -0.6656, 0.0545, 0, 216.65, 0, 0, 0, 1, 0];
// invert(1) hue-rotate(180deg) grayscale(.9) brightness(.82) contrast(.88)
const kMiniDark = <double>[-0.0972, -0.5674, -0.0570, 0, 199.31, -0.1693, -0.4952, -0.0570, 0, 199.31, -0.1693, -0.5674, 0.0151, 0, 199.31, 0, 0, 0, 1, 0];

List<double> tileMatrix({required bool dark, required bool mini}) =>
    dark ? (mini ? kMiniDark : kMapDark) : (mini ? kMiniLight : kMapLight);

/// 타일 받기 상태
class TileHealth extends ChangeNotifier {
  int _ok = 0;
  int _failStreak = 0;
  bool _firstFailed = false;

  /// 첫 타일을 하나라도 받았는지(불러오는 중 끝)
  bool get loaded => _ok > 0;

  /// 실패 상태: 첫 묶음이 모두 실패했거나 3장 연속 실패
  bool get failed => _failStreak >= 3 || (_ok == 0 && _firstFailed);

  void ok() {
    final was = failed || !loaded;
    _ok++;
    _failStreak = 0;
    if (was) notifyListeners();
  }

  void fail() {
    final was = failed;
    _failStreak++;
    if (_ok == 0) _firstFailed = true;
    if (failed != was) notifyListeners();
  }

  /// [다시 시도]
  void reset() {
    _ok = 0;
    _failStreak = 0;
    _firstFailed = false;
    notifyListeners();
  }
}

class PaperTileProvider extends TileProvider {
  PaperTileProvider({required this.dark, required this.mini, TileHealth? health, this.generation = 0})
      : health = health ?? TileHealth(),
        super(headers: {'User-Agent': userAgent});

  final bool dark;
  final bool mini;
  final TileHealth health;

  /// [다시 시도]마다 늘림 — 실패한 타일이 캐시(살아 있는 이미지)에 남아 같은 오류를 돌려주지 않게 키를 바꾼다
  final int generation;

  /// 앱 시작 때 PackageInfo로 바꾼다(F-c): PaperTileProvider.userAgent = tileUserAgent(version:, build:)
  static String userAgent = tileUserAgent(version: '0.1.0', build: '1');

  /// 디스크 캐시 폴더(앱 시작 때 설정 — 없으면 메모리만)
  static Future<Directory> Function()? cacheDir;

  /// 시험·갤러리 전용: 있으면 네트워크 대신 이 함수가 PNG 바이트를 준다
  @visibleForTesting
  static Future<Uint8List> Function(String url)? debugFetch;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final img = PaperTileImage(getTileUrl(coordinates, options), tileMatrix(dark: dark, mini: mini), headers, health, generation);
    // 이미 캐시에 있거나(다른 지도가 먼저 받음) 받는 중이면 _load가 다시 불리지 않는다 → 그 흐름의 결과로 이 지도 상태를 갱신
    if (PaintingBinding.instance.imageCache.containsKey(img)) {
      final stream = img.resolve(ImageConfiguration.empty);
      late final ImageStreamListener l;
      l = ImageStreamListener(
        (_, _) {
          scheduleMicrotask(health.ok);
          stream.removeListener(l);
        },
        onError: (_, _) {
          scheduleMicrotask(health.fail);
          stream.removeListener(l);
        },
      );
      stream.addListener(l);
    }
    return img;
  }
}

@immutable
class PaperTileImage extends ImageProvider<PaperTileImage> {
  const PaperTileImage(this.url, this.matrix, this.headers, this.health, [this.generation = 0]);

  final String url;
  final int generation;
  final List<double> matrix;
  final Map<String, String> headers;
  final TileHealth health;

  @override
  Future<PaperTileImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PaperTileImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load(), informationCollector: () => [DiagnosticsProperty<String>('url', url)]);

  Future<ImageInfo> _load() async {
    try {
      final bytes = await _bytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final src = frame.image;
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawImage(src, Offset.zero, Paint()..colorFilter = ColorFilter.matrix(matrix));
      final out = rec.endRecording().toImageSync(src.width, src.height);
      src.dispose();
      health.ok();
      return ImageInfo(image: out);
    } catch (_) {
      health.fail();
      rethrow;
    }
  }

  Future<Uint8List> _bytes() async {
    final fake = PaperTileProvider.debugFetch;
    if (fake != null) return fake(url);
    File? file;
    final dirFn = PaperTileProvider.cacheDir;
    if (dirFn != null) {
      try {
        final dir = await dirFn();
        file = File('${dir.path}${Platform.pathSeparator}tiles${Platform.pathSeparator}${sha1.convert(url.codeUnits)}');
        if (await file.exists()) return await file.readAsBytes();
      } catch (_) {
        file = null;
      }
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 10));
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw HttpException('타일 ${res.statusCode}', uri: Uri.parse(url));
      }
      final b = await consolidateHttpClientResponseBytes(res);
      final f = file;
      if (f != null) {
        unawaited(() async {
          try {
            await f.parent.create(recursive: true);
            await f.writeAsBytes(b, flush: false);
          } catch (_) {}
        }());
      }
      return b;
    } finally {
      client.close(force: true);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PaperTileImage && other.url == url && other.generation == generation && listEquals(other.matrix, matrix);

  @override
  int get hashCode => Object.hash(url, generation, Object.hashAll(matrix));
}
