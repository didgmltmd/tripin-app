// 새로 들어온 키 집합(웹 useArrivals)과 '값이 바뀐 순간'(웹 useChanged).
// - Arrivals: 처음 본 키들은 새것이 아니다. 그 뒤 처음 보이는 키만 hold 동안 '새것'(폴링으로 온 새 저장에 스캔 선·핀 튐).
//   움직임 줄이기면 언제나 빈 집합.
// - ChangeWatch: 처음 값은 바뀜이 아님. 같은 값으로 다시 그려도 false(바뀐 숫자만 굴리거나 번쩍).
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'motion.dart';

class Arrivals<K> extends ChangeNotifier {
  Arrivals({this.hold = Dur.scene});

  final Duration hold;
  Set<K>? _seen;
  final Set<K> _fresh = {};
  final Set<Timer> _timers = {};

  /// 지금 '새것'인 키
  Set<K> get fresh => Set.unmodifiable(_fresh);

  bool isFresh(K key) => _fresh.contains(key);

  /// 지금 키 목록을 알림. 새로 들어온 키를 돌려준다(처음 부름은 빈 집합).
  Set<K> update(Iterable<K> keys, {bool reduce = false}) {
    final now = keys.toList();
    final seen = _seen;
    if (seen == null) {
      _seen = now.toSet();
      return const {};
    }
    final added = now.where((k) => !seen.contains(k)).toSet();
    seen.addAll(now);
    if (added.isEmpty || reduce) return added.isEmpty ? const {} : added;
    _fresh.addAll(added);
    notifyListeners();
    late final Timer t;
    t = Timer(hold, () {
      _timers.remove(t);
      _fresh.removeAll(added);
      notifyListeners();
    });
    _timers.add(t);
    return added;
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}

class ChangeWatch<V> {
  bool _has = false;
  V? _prev;

  /// 이번 값이 지난번과 다른지(처음은 false)
  bool changed(V value) {
    final c = _has && _prev != value;
    _has = true;
    _prev = value;
    return c;
  }
}
