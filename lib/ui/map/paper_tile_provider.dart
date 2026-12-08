// 지도 타일(명세 §6.3 PaperTileProvider, §3.6 색 행렬). 받을 때 색 행렬을 한 번 걸어 그린 ui.Image를 ImageCache에 둔다 —
// 타일마다 ColorFiltered 위젯을 쓰지 않는다. 원본 PNG 바이트는 디스크에 캐시(tiles/<sha1>), 라이트·다크·미니 네 벌의 행렬.
// User-Agent는 ASCII만(dart:io는 Latin-1 밖 글자가 든 머리를 거부 — 모든 타일이 실패함, §0.6-15): TripinApp/<버전>+<빌드> (kr.tripin.app).
// 같은 값을 headers['User-Agent']에도 넣어 flutter_map의 OSM 경고 검사를 통과한다.
// 받기(TileFetch):
// - 연결 재사용: 앱 전체가 HttpClient 하나(keep-alive, 호스트당 6)를 쓴다. 타일마다 새 연결을 만들지 않는다.
// - 화면 밖 타일 취소: flutter_map이 타일 칸을 버리면(cancelLoading) 그 타일을 기다리는 칸 수를 줄이고, 0이 되면 끊는다
//   (같은 타일을 두 지도가 함께 기다리면 마지막 칸이 떠날 때까지 끊지 않음). 끊으면 이미지 흐름은 바로 빈 그림으로 끝내고 캐시에서 뺀다.
//   네트워크 쪽은 연결을 부수지 않는다: dart:io HttpClientRequest.abort는 응답 전이면 그 연결을 destroy해서(http_impl.dart abort)
//   keep-alive 연결을 버리고 새 TLS 연결을 맺게 한다. 그래서
//   · 연결 자리(호스트당 6)는 TileFetch가 직접 줄 세운다. 자리를 기다리는 동안 끊긴 받기는 연결을 잡지 않고 빠진다.
//   · 연결을 잡은 받기는 끊지 않고 작은 타일 응답을 끝까지 받아 디스크 캐시에 쓴다(되돌아오면 바로 보임). 결과는 이미지 쪽이 버린다.
// - 디스크 캐시: OSM 타일 정책대로 7일은 네트워크 없이 쓴다. 7일 지난 칸은 If-Modified-Since로 다시 묻고(304면 그대로),
//   망이 끊겼으면 받아 둔 칸을 그대로 보인다. 30일 넘게 묻지 않은 칸은 앱을 켠 뒤 한 번 치운다.
// - 실패한 타일은 ImageCache에 남기지 않는다 → 다시 보이거나 [다시 시도]하면 새로 받는다.
// 상태(TileHealth): 첫 묶음이 모두 실패 = failed(지도 전체 실패 상자) / 받은 뒤 일부 칸 실패 = partial(지도는 그대로, 작은 알약).
import 'dart:async';
import 'dart:collection';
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

/// 타일 받기 상태(지도 하나). 칸(slot) = flutter_map의 타일 칸 하나(cancelLoading 미래로 구분).
class TileHealth extends ChangeNotifier {
  int _epoch = 0;
  int _ok = 0;
  int _pending = 0;
  int _failures = 0;
  final Map<Object, TileTicket> _latest = {};
  final Set<Object> _failedLive = {};
  bool _queued = false;
  bool _disposed = false;

  /// 타일을 하나라도 받았는지(불러오는 중 끝)
  bool get loaded => _ok > 0;

  /// 첫 묶음이 모두 실패(받은 칸 0 · 기다리는 칸 0 · 실패 ≥ 1) → 지도 전체 실패 상자
  bool get failed => _ok == 0 && _pending == 0 && _failures > 0;

  /// 받은 뒤 실패한 채 지도에 남은 칸이 있음 → 지도는 그대로 두고 작은 알약
  bool get partial => _ok > 0 && _failedLive.isNotEmpty;

  /// 지금 실패한 채 남은 칸 수
  int get failedTiles => _failedLive.length;

  /// 칸 하나 받기 시작
  TileTicket begin(Object slot) {
    final t = TileTicket._(this, _epoch, slot);
    _pending++;
    _latest[slot] = t;
    if (_failedLive.remove(slot)) _changed();
    return t;
  }

  /// [다시 시도]: 셈을 처음부터(앞 받기의 늦은 결과는 무시)
  void reset() {
    _epoch++;
    _ok = 0;
    _pending = 0;
    _failures = 0;
    _latest.clear();
    _failedLive.clear();
    _changed();
  }

  void _settle(TileTicket t, bool? ok) {
    if (t._epoch != _epoch) return;
    _pending--;
    final latest = identical(_latest[t._slot], t);
    if (ok == true) {
      _ok++;
      if (latest) _failedLive.remove(t._slot);
    } else if (ok == false) {
      _failures++;
      if (latest) _failedLive.add(t._slot);
    }
    _changed();
  }

  void _gone(TileTicket t) {
    if (t._epoch != _epoch || !identical(_latest[t._slot], t)) return;
    _latest.remove(t._slot);
    if (_failedLive.remove(t._slot)) _changed();
  }

  // 그리는 중(TileLayer 빌드)에 불릴 수 있어 알림은 마이크로태스크로 모은다
  void _changed() {
    if (_queued) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 칸 하나의 받기 한 번
class TileTicket {
  TileTicket._(this._health, this._epoch, this._slot);
  final TileHealth _health;
  final int _epoch;
  final Object _slot;
  bool _done = false;

  /// ok: true 받음 · false 실패 · null 취소(화면 밖으로 나감)
  void settle(bool? ok) {
    if (_done) return;
    _done = true;
    _health._settle(this, ok);
  }

  /// 칸이 지도에서 빠짐
  void gone() => _health._gone(this);
}

class PaperTileProvider extends TileProvider {
  PaperTileProvider({required this.dark, required this.mini, TileHealth? health})
      : health = health ?? TileHealth(),
        super(headers: {'User-Agent': userAgent});

  final bool dark;
  final bool mini;
  final TileHealth health;

  /// 앱 시작 때 PackageInfo로 바꾼다(F-c): PaperTileProvider.userAgent = tileUserAgent(version:, build:)
  static String userAgent = tileUserAgent(version: '0.1.0', build: '1');

  /// 디스크 캐시 폴더(앱 시작 때 설정 — 없으면 메모리만)
  static Future<Directory> Function()? cacheDir;

  /// 시험·갤러리 전용: 있으면 네트워크 대신 이 함수가 PNG 바이트를 준다
  @visibleForTesting
  static Future<Uint8List> Function(String url)? debugFetch;

  @override
  bool get supportsCancelLoading => true;

  @override
  ImageProvider getImageWithCancelLoadingSupport(TileCoordinates coordinates, TileLayer options, Future<void> cancelLoading) {
    final img = PaperTileImage(getTileUrl(coordinates, options), tileMatrix(dark: dark, mini: mini), headers);
    _watch(img, cancelLoading);
    return img;
  }

  // 이 지도의 칸 하나가 이 타일을 기다린다: 결과로 상태를 갱신하고, 칸이 먼저 떠나면 기다림을 풀어 준다.
  // (캐시에 이미 있거나 다른 지도가 받는 중이면 받기는 다시 불리지 않으므로, 받기 안이 아니라 흐름의 결과로 센다)
  void _watch(PaperTileImage img, Future<void> gone) {
    final ticket = health.begin(gone);
    final stream = img.resolve(ImageConfiguration.empty);
    final joined = PaperTileImage._join(img);
    var settled = false;
    late final ImageStreamListener l;
    void settle(bool? ok) {
      if (settled) return;
      settled = true;
      stream.removeListener(l);
      ticket.settle(ok);
    }

    l = ImageStreamListener(
      (info, _) {
        info.dispose();
        settle(true);
      },
      onError: (_, _) => settle(false),
    );
    stream.addListener(l);
    unawaited(gone.then((_) {
      if (!settled) {
        settle(null);
        if (joined) PaperTileImage._leave(img);
      }
      ticket.gone();
    }));
  }
}

/// 화면 밖으로 나가 끊긴 타일 받기(실패가 아님 — 오류로 알리지 않는다)
class TileCancelled implements Exception {
  const TileCancelled();
}

/// 받는 중인 타일 하나: 기다리는 칸 수와 끊기 신호
class _Flight {
  int waiters = 0;
  final Completer<void> abort = Completer<void>();
}

@immutable
class PaperTileImage extends ImageProvider<PaperTileImage> {
  const PaperTileImage(this.url, this.matrix, this.headers);

  final String url;
  final List<double> matrix;
  final Map<String, String> headers;

  static final Map<PaperTileImage, _Flight> _flights = {};

  /// 시험: 화면 밖으로 나가 끊은 받기 수
  @visibleForTesting
  static int debugCancelled = 0;

  /// 지금 받는 중인 타일 수
  @visibleForTesting
  static int get debugInFlight => _flights.length;

  static bool _join(PaperTileImage key) {
    final f = _flights[key];
    if (f == null) return false;
    f.waiters++;
    return true;
  }

  static void _leave(PaperTileImage key) {
    final f = _flights[key];
    if (f == null || f.abort.isCompleted) return;
    if (--f.waiters > 0) return;
    f.abort.complete();
    // 끊긴 받기에 새 요청이 붙지 않게 바로 뺀다(다시 보이면 새로 받음)
    PaintingBinding.instance.imageCache.evict(key);
    debugCancelled++;
  }

  @override
  Future<PaperTileImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PaperTileImage key, ImageDecoderCallback decode) {
    final image = _load();
    final c = OneFrameImageStreamCompleter(image, informationCollector: () => [DiagnosticsProperty<String>('url', url)]);
    // 받는 동안은 흐름을 붙잡아 둔다: 칸이 모두 떠나고(취소) 캐시에서도 빠지면 흐름이 먼저 버려져,
    // 늦게 온 결과를 넣을 때 'Stream has been disposed'가 난다. 결과를 넣은 뒤(같은 미래에 나중에 단 콜백)에 놓는다.
    final hold = c.keepAlive();
    image.then<void>((_) => hold.dispose(), onError: (Object _, StackTrace _) => hold.dispose());
    return c;
  }

  Future<ImageInfo> _load() async {
    final flight = _Flight();
    _flights[this] = flight;
    try {
      // 끊기면 받기를 기다리지 않고 바로 끝낸다(받기는 연결을 지키며 제 속도로 끝나고 디스크 캐시에 남는다 — TileFetch.get)
      final bytes = await Future.any<Uint8List>([
        _bytes(() => flight.abort.isCompleted),
        flight.abort.future.then<Uint8List>((_) => throw const TileCancelled()),
      ]);
      if (flight.abort.isCompleted) throw const TileCancelled();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final src = frame.image;
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawImage(src, Offset.zero, Paint()..colorFilter = ColorFilter.matrix(matrix));
      final out = rec.endRecording().toImageSync(src.width, src.height);
      src.dispose();
      return ImageInfo(image: out);
    } on TileCancelled {
      // 기다리는 칸이 없다(캐시에서도 이미 뺐다) — 오류를 알리지 않고 빈 그림으로 끝낸다
      final rec = ui.PictureRecorder();
      ui.Canvas(rec);
      return ImageInfo(image: rec.endRecording().toImageSync(1, 1));
    } catch (_) {
      // 실패는 캐시에 남기지 않는다(NetworkImage와 같음) → 다시 보이거나 [다시 시도]하면 새로 받음
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    } finally {
      if (identical(_flights[this], flight)) _flights.remove(this);
    }
  }

  Future<Uint8List> _bytes(bool Function() cancelled) {
    final fake = PaperTileProvider.debugFetch;
    if (fake != null) return fake(url);
    return TileFetch.get(url, headers, cancelled: cancelled);
  }

  @override
  bool operator ==(Object other) => other is PaperTileImage && other.url == url && listEquals(other.matrix, matrix);

  @override
  int get hashCode => Object.hash(url, Object.hashAll(matrix));
}

/// 타일 바이트 받기: 디스크 캐시(7일 신선 · 지나면 조건부 요청 · 망이 끊기면 받아 둔 것) + 연결 하나 재사용.
abstract final class TileFetch {
  /// 네트워크 없이 쓰는 기간(OSM 타일 정책: 최소 7일)
  static const fresh = Duration(days: 7);

  /// 이 기간 넘게 다시 묻지 않은 칸은 치운다
  static const keep = Duration(days: 30);

  static const _connectTimeout = Duration(seconds: 10);
  static const _responseTimeout = Duration(seconds: 15);
  static const _bodyTimeout = Duration(seconds: 20);

  /// 시험: 지금 시각
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// 호스트당 연결 수 = 동시에 받는 수
  static const perHost = 6;

  static HttpClient? _client;
  static Future<void>? _swept;
  static final Map<String, _Gate> _gates = {};

  /// 앱 전체가 쓰는 연결 하나(keep-alive)
  static HttpClient get client => _client ??= HttpClient()
    ..connectionTimeout = _connectTimeout
    ..idleTimeout = const Duration(seconds: 30)
    ..maxConnectionsPerHost = perHost;

  /// 시험: 연결·청소·자리 상태를 처음으로
  @visibleForTesting
  static void debugReset() {
    _client?.close(force: true);
    _client = null;
    _swept = null;
    _gates.clear();
    clock = DateTime.now;
  }

  /// 디스크 캐시 파일(폴더가 없으면 null)
  static Future<File?> fileFor(String url) async {
    final dirFn = PaperTileProvider.cacheDir;
    if (dirFn == null) return null;
    try {
      final dir = await dirFn();
      final tiles = Directory('${dir.path}${Platform.pathSeparator}tiles');
      _swept ??= _sweep(tiles);
      return File('${tiles.path}${Platform.pathSeparator}${sha1.convert(url.codeUnits)}');
    } catch (_) {
      return null;
    }
  }

  /// 타일 바이트. [cancelled]는 이 받기가 더는 필요 없는지(화면 밖으로 나감)를 그때그때 읽는다:
  /// 연결을 잡기 전에 끊겼으면 연결을 잡지 않고 [TileCancelled]. 연결을 잡은 뒤에는 끊지 않고 끝까지 받아 디스크 캐시에 쓴다.
  static Future<Uint8List> get(String url, Map<String, String> headers, {bool Function()? cancelled}) async {
    final file = await fileFor(url);
    Uint8List? stale;
    DateTime? at;
    if (file != null) {
      try {
        final stat = await file.stat();
        if (stat.type == FileSystemEntityType.file) {
          at = stat.modified;
          final bytes = await file.readAsBytes();
          if (clock().difference(at) < fresh) return bytes;
          stale = bytes;
        }
      } catch (_) {
        stale = null;
      }
    }
    try {
      final body = await _request(url, headers, since: stale == null ? null : at, cancelled: cancelled);
      if (body == null) {
        // 304: 받아 둔 칸이 아직 맞다 → 다시 7일
        unawaited(_touch(file));
        return stale!;
      }
      if (file != null) unawaited(_write(file, body));
      return body;
    } on TileCancelled {
      rethrow;
    } catch (_) {
      // 망이 끊겨도 받아 둔 칸은 보인다(오래됐어도)
      if (stale != null) return stale;
      rethrow;
    }
  }

  /// 본문(304면 null). 연결 자리를 받은 뒤에만 연결을 잡고, 잡은 연결은 끊지 않는다(시간 초과로 멈춘 연결만 부숨).
  static Future<Uint8List?> _request(String url, Map<String, String> headers, {DateTime? since, bool Function()? cancelled}) async {
    final uri = Uri.parse(url);
    final gate = _gates.putIfAbsent('${uri.scheme}://${uri.host}:${uri.port}', () => _Gate(perHost));
    await gate.acquire(cancelled);
    try {
      // 자리를 받은 순간 이미 끊겼으면 연결을 잡지 않는다
      if (cancelled?.call() ?? false) throw const TileCancelled();
      final req = await client.getUrl(uri);
      headers.forEach(req.headers.set);
      if (since != null) req.headers.ifModifiedSince = since;
      final res = await req.close().timeout(_responseTimeout, onTimeout: () {
        req.abort();
        throw TimeoutException('타일 응답 없음', _responseTimeout);
      });
      if (res.statusCode == HttpStatus.notModified && since != null) {
        await res.drain<void>();
        return null;
      }
      if (res.statusCode != HttpStatus.ok) {
        await res.drain<void>();
        throw HttpException('타일 ${res.statusCode}', uri: uri);
      }
      return await consolidateHttpClientResponseBytes(res).timeout(_bodyTimeout, onTimeout: () {
        req.abort();
        throw TimeoutException('타일 본문 멈춤', _bodyTimeout);
      });
    } finally {
      gate.release();
    }
  }

  // 반쯤 쓴 파일을 읽지 않게: 임시 파일에 쓰고 이름을 바꾼다
  static Future<void> _write(File f, Uint8List bytes) async {
    try {
      await f.parent.create(recursive: true);
      final part = File('${f.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(f.path);
    } catch (_) {}
  }

  static Future<void> _touch(File? f) async {
    if (f == null) return;
    try {
      await f.setLastModified(clock());
    } catch (_) {}
  }

  static Future<void> _sweep(Directory dir) async {
    try {
      if (!await dir.exists()) return;
      final now = clock();
      await for (final e in dir.list()) {
        if (e is! File) continue;
        final age = now.difference((await e.stat()).modified);
        if (age > keep || (e.path.endsWith('.part') && age > const Duration(hours: 1))) await e.delete();
      }
    } catch (_) {}
  }
}

/// 호스트 하나의 연결 자리(연결 수만큼). dart:io 안에서 연결을 기다리면 끊을 수 없고(받은 연결을 abort하면 부서짐),
/// 여기서 기다리면 끊긴 받기를 연결 없이 뺄 수 있다. 자리가 나면 앞에서부터 넘기되, 그사이 끊긴 받기는 [TileCancelled]로 건너뛴다.
class _Gate {
  _Gate(this.size);
  final int size;
  int _busy = 0;
  final Queue<(Completer<void>, bool Function()?)> _waiting = Queue();

  Future<void> acquire(bool Function()? cancelled) {
    if (cancelled?.call() ?? false) return Future.error(const TileCancelled());
    if (_busy < size) {
      _busy++;
      return Future.value();
    }
    final c = Completer<void>();
    _waiting.add((c, cancelled));
    return c.future;
  }

  void release() {
    while (_waiting.isNotEmpty) {
      final (c, cancelled) = _waiting.removeFirst();
      if (cancelled?.call() ?? false) {
        c.completeError(const TileCancelled());
        continue;
      }
      c.complete(); // 자리를 그대로 넘긴다(_busy 그대로)
      return;
    }
    _busy--;
  }
}
