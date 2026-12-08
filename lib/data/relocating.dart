// '위치를 다시 찾는 중이에요' 보류 표시(웹 lib/actions.ts relocating, 명세 §4.8).
// PATCH(이름 있음) 뒤, 다음 받기에서 place.lat·lng·status·source가 바뀌거나 받기 3회(약 12초)가 지나면 풀린다.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'cache/resource_key.dart';
import 'models/models.dart';

class _Relocation {
  _Relocation(this.base, this.timer);

  final String base;
  int seen = 0;
  final Timer timer;
}

class Relocating extends ChangeNotifier {
  Relocating({this.timeout = const Duration(seconds: 12)});

  final Duration timeout;
  final _m = <int, _Relocation>{};

  static String placeSig(Save s) =>
      [s.place.lat, s.place.lng, s.place.rawStatus, s.place.source].map((x) => x?.toString() ?? '').join('|');

  /// 보류 표시 중인지(장소 시트 위치 블록·카드 배지).
  bool isRelocating(int saveId) => _m.containsKey(saveId);

  /// 보류 중인 저장 id들.
  Set<int> get ids => _m.keys.toSet();

  void start(Save s) {
    _m.remove(s.id)?.timer.cancel();
    _m[s.id] = _Relocation(placeSig(s), Timer(timeout, () => stop(s.id)));
    notifyListeners();
  }

  void stop(int saveId) {
    final r = _m.remove(saveId);
    if (r == null) return;
    r.timer.cancel();
    notifyListeners();
  }

  void stopAll() {
    if (_m.isEmpty) return;
    for (final r in _m.values) {
      r.timer.cancel();
    }
    _m.clear();
    notifyListeners();
  }

  /// 받기 한 번(폴러 회차·화면 받기). 값이 같아도 한 번으로 센다.
  void check(ResKey key, Object? data) {
    if (_m.isEmpty) return;
    final saves = switch (data) {
      final List<Save> l when key.kind == ResKind.saves => l,
      final TripDetail d when key.kind == ResKind.trip => [for (final p in d.places) p.save],
      _ => const <Save>[],
    };
    if (saves.isEmpty) return;
    for (final id in _m.keys.toList()) {
      final r = _m[id]!;
      Save? s;
      for (final x in saves) {
        if (x.id == id) {
          s = x;
          break;
        }
      }
      if (s == null) continue;
      if (placeSig(s) != r.base) {
        stop(id);
      } else if ((r.seen += 1) >= 3) {
        stop(id);
      }
    }
  }

  @override
  void dispose() {
    for (final r in _m.values) {
      r.timer.cancel();
    }
    _m.clear();
    super.dispose();
  }
}
