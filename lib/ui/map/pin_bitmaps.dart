// 핀 그림 캐시(명세 §6.3 PinBitmaps): 핀을 id·종류·사진·크기·밝기·고름 키로 한 번 그려 ui.Image로 둔다(최대 300개 LRU).
// 릴스 핀은 종류 색 핀을 먼저 그리고, 사진 핀용 프레임은 동시 4개 상한 큐로 받아 오는 대로 바꿔 끼운다(notifyListeners).
// 그리기는 toImageSync(동기) — 시험에서도 바로 그려진다.
import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../graphics/pins.dart';
import '../reel/session_image.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'map_point.dart';

class PinBitmaps extends ChangeNotifier {
  PinBitmaps({this.max = 300, this.maxPhotoLoads = 4});

  final int max;
  final int maxPhotoLoads;
  final LinkedHashMap<String, ui.Image> _lru = LinkedHashMap();
  final Map<String, ui.Image> _photos = {};
  final Set<String> _photoFailed = {};
  final Queue<(String, double)> _queue = Queue();
  final Set<String> _queued = {};
  int _loading = 0;
  bool _disposed = false;

  /// 지금 쓸 그림(사진이 아직이면 종류 색 핀). 동기.
  ui.Image imageFor(MapPoint p, {required double dpr, required bool dark, bool selected = false}) {
    final photo = p.kind == PinKind.reel ? p.photo : null;
    final ph = photo == null ? null : _photos[photo];
    if (photo != null && ph == null) _enqueue(photo, dpr);
    final key = '${p.id}|${p.kind.name}|${p.category?.name}|${p.num}|${ph == null ? '' : photo}|${p.size}|$dpr|$dark|$selected';
    final hit = _lru.remove(key);
    if (hit != null) {
      _lru[key] = hit;
      return hit;
    }
    final img = _draw(p, dpr: dpr, dark: dark, photo: ph, selected: selected);
    _lru[key] = img;
    while (_lru.length > max) {
      // 밀려난 그림은 dispose하지 않는다(그리는 중인 painter가 아직 쥐고 있을 수 있음 — GC가 거둠)
      _lru.remove(_lru.keys.first);
    }
    return img;
  }

  /// 명세 서명(비동기 꼴) — 같은 그림
  Future<ui.Image> pinFor(MapPoint p, {required double dpr, required bool dark}) async => imageFor(p, dpr: dpr, dark: dark);

  ui.Image _draw(MapPoint p, {required double dpr, required bool dark, ui.Image? photo, bool selected = false}) {
    final c = dark ? TripinColors.dark : TripinColors.light;
    final box = pinBoxSize(p.kind, p.size);
    // 고른 핀은 1.15배로 그린다(테 3)
    final k = selected ? 1.15 : 1.0;
    final w = (box.width * k * dpr).ceil() + 6, h = (box.height * k * dpr).ceil() + 6;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas
      ..translate(3, 3)
      ..scale(dpr * k);
    paintPin(
      canvas,
      Offset.zero & box,
      p.kind,
      c,
      category: p.category,
      tone: PinTone.category,
      num: p.num,
      photo: photo,
      selected: selected,
      numStyle: TripinText.tabular(TripinText.base.captionStrong.copyWith(fontWeight: FontWeight.w700)),
    );
    return rec.endRecording().toImageSync(w, h);
  }

  /// 그림 안에서 끝점 위치(논리 픽셀, 그림 왼쪽 위 기준) — 그림은 dpr배로 그려져 있다
  static Offset anchorInImage(MapPoint p, {bool selected = false}) {
    final k = selected ? 1.15 : 1.0;
    final a = pinAnchor(p.kind, p.size);
    return Offset(a.dx * k, a.dy * k);
  }

  void _enqueue(String photo, double dpr) {
    if (_queued.contains(photo) || _photoFailed.contains(photo) || SessionImage.recentlyFailed(photo)) return;
    _queued.add(photo);
    _queue.add((photo, dpr));
    _pump();
  }

  void _pump() {
    while (_loading < maxPhotoLoads && _queue.isNotEmpty) {
      final (url, dpr) = _queue.removeFirst();
      _loading++;
      unawaited(_loadPhoto(url, dpr).whenComplete(() {
        _loading--;
        if (!_disposed) _pump();
      }));
    }
  }

  Future<void> _loadPhoto(String url, double dpr) async {
    final provider = SessionImage(url, width: 40, dpr: dpr);
    final done = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image.clone());
        info.dispose();
        stream.removeListener(l);
      },
      onError: (e, st) {
        if (!done.isCompleted) done.complete(null);
        stream.removeListener(l);
      },
    );
    stream.addListener(l);
    final img = await done.future;
    if (_disposed) {
      img?.dispose();
      return;
    }
    if (img == null) {
      _photoFailed.add(url);
      return;
    }
    _photos[url] = img;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final i in _lru.values) {
      i.dispose();
    }
    for (final i in _photos.values) {
      i.dispose();
    }
    _lru.clear();
    _photos.clear();
    super.dispose();
  }
}
