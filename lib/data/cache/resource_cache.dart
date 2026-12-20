// 서버 데이터 캐시 하나(웹 lib/query.ts, 명세 §4.6). 순수 Dart(위젯 없음).
// - 캐시가 있으면 즉시 그리고 뒤에서 다시 받는다(공급자가 처음 구독될 때마다, 웹 staleTime 0).
// - 같은 값이면 같은 객체(같은 값 공유) → 바뀐 행만 다시 그린다.
// - 비교는 언제나 모델.toJson() 와 모델.toJson()(DeepCollectionEquality). 서버 원본 바디와 비교하지 않는다.
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

import '../../util/clock.dart';
import '../api/api_client.dart';
import '../models/models.dart';
import 'resource_key.dart';

export 'resource_key.dart';

/// 키 하나의 값을 서버에서 받는 함수(endpoints.fetchResource).
typedef ResFetcher = Future<Object?> Function(ResKey key, {CancelToken? cancel, ApiAuth auth});

/// 키 하나의 상태. data가 있으면 오류는 조용히(화면은 data를 그림).
@immutable
class ResState<V> {
  const ResState({this.data, this.error, this.fetching = false, this.stamp = 0});

  final V? data;
  final ApiError? error;
  final bool fetching;

  /// 바뀔 때마다 1씩 오름(값·오류·받는 중)
  final int stamp;

  bool get hasData => data != null;

  /// 데이터도 오류도 아직 없음(불러오는 중 그림)
  bool get loading => data == null && error == null;

  /// 데이터가 없고 오류가 있음(오류 상태 그림 — 데이터가 있으면 오류는 조용히)
  bool get failed => data == null && error != null;

  ResState<V2> cast<V2>() => ResState<V2>(data: data as V2?, error: error, fetching: fetching, stamp: stamp);
}

const _deep = DeepCollectionEquality();

/// 모델(또는 모델 목록) 두 개가 toJson으로 같은지.
bool sameModel(Object? a, Object? b) => identical(a, b) || _deep.equals(encodeModel(a), encodeModel(b));

class _Entry extends ValueNotifier<ResState<Object?>> {
  _Entry(this.key) : super(const ResState<Object?>());

  final ResKey key;
  Future<Object?>? inflight;
  CancelToken? cancel;
  int pending = 0;
  int gen = 0;
  DateTime? idleSince;

  // ValueNotifier.hasListeners는 보호 멤버라 여기서만 연다.
  bool get active => hasListeners;

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) idleSince = AppClock.now();
  }
}

class ResourceCache {
  ResourceCache({
    required ResFetcher fetch,
    this.gcTime = const Duration(hours: 1),
    this.onData,
  }) : _fetch = fetch;

  final ResFetcher _fetch;

  /// 구독이 모두 풀려도 이만큼 남긴다(웹 gcTime). 타이머 없이 다음 접근 때 정리.
  final Duration gcTime;

  /// 값이 들어올 때마다(받기·put·setData) — 디스크 캐시가 붙는다.
  final void Function(ResKey key, Object? data)? onData;

  final _entries = <ResKey, _Entry>{};
  final _fetchListeners = <void Function(ResKey key, Object? data)>{};
  int _epoch = 0;

  _Entry _entry(ResKey k) => _entries.putIfAbsent(k, () => _Entry(k));

  void _sweep() {
    _entries.removeWhere((k, e) {
      final idle = e.idleSince;
      // 앱 시계로 잰다(시험은 가짜 시간). 시계가 뒤로 갔으면 수명이 끝난 것으로 본다(AppClock.within) — 다음 구독 때 다시 받는다.
      final dead = !e.active && e.inflight == null && e.pending == 0 && idle != null && !AppClock.within(idle, gcTime);
      if (dead) e.dispose();
      return dead;
    });
  }

  void _set(_Entry e, {Object? data, bool keepData = true, ApiError? error, bool clearError = false, bool? fetching}) {
    final s = e.value;
    e.value = ResState<Object?>(
      data: keepData ? s.data : data,
      error: clearError ? null : (error ?? s.error),
      fetching: fetching ?? s.fetching,
      stamp: s.stamp + 1,
    );
  }

  // ---------- 읽기 ----------

  /// 지금 상태(받지 않음).
  ResState<V> read<V>(ResKey k) => (_entries[k]?.value ?? const ResState<Object?>()).cast<V>();

  /// 지금 값(없으면 null, 받지 않음).
  V? peek<V>(ResKey k) => _entries[k]?.value.data as V?;

  /// 키 하나의 상태 구독. 구독자가 있는 키가 '보이는(active)' 키다.
  ValueListenable<ResState<Object?>> listen(ResKey k) {
    _sweep();
    return _entry(k);
  }

  /// 구독자가 있는 키들.
  Iterable<ResKey> get activeKeys => _entries.values.where((e) => e.active).map((e) => e.key);

  /// 캐시에 들어 있는 여행 상세 전부(confirmPlace가 열린 trip:*를 찾을 때).
  Iterable<(ResKey, TripDetail)> tripsInCache() sync* {
    for (final e in _entries.values) {
      final d = e.value.data;
      if (e.key.kind == ResKind.trip && d is TripDetail) yield (e.key, d);
    }
  }

  // ---------- 받기 ----------

  /// 서버에서 한 번 받기(캐시에 넣지 않음 — 폴러가 씀).
  Future<Object?> fetchRaw(ResKey k, {CancelToken? cancel, ApiAuth auth = ApiAuth.retry}) =>
      _fetch(k, cancel: cancel, auth: auth);

  /// 받아서 캐시에 남긴다. 같은 키가 진행 중이면 합친다. force가 아니고 data가 있으면 바로 그 값.
  Future<V> load<V>(ResKey k, {bool force = false, ApiAuth auth = ApiAuth.retry}) async {
    final e = _entry(k);
    if (!force && e.value.data != null) return e.value.data as V;
    final running = e.inflight;
    if (running != null) return (await running) as V;
    final token = CancelToken();
    final epoch = _epoch;
    e.cancel = token;
    _set(e, fetching: true);
    final completer = Completer<Object?>();
    e.inflight = completer.future;
    // 기다리는 사람이 없을 때 생기는 '처리 안 된 오류'를 막는다(오류는 load 호출자에게 그대로 간다).
    unawaited(completer.future.then((_) {}, onError: (Object _) {}));
    try {
      final data = await _fetch(k, cancel: token, auth: auth);
      if (epoch != _epoch || token.isCancelled) throw const ApiError(0, ApiCode.aborted, '');
      final shared = _share(e.value.data, data);
      e.value = ResState<Object?>(data: shared, stamp: e.value.stamp + 1);
      onData?.call(k, shared);
      _emitFetched(k, shared);
      completer.complete(shared);
      return shared as V;
    } on ApiError catch (err) {
      if (epoch == _epoch && identical(e.inflight, completer.future)) {
        if (isQuietError(err)) {
          _set(e, fetching: false);
        } else {
          _set(e, error: err, fetching: false);
        }
      }
      completer.completeError(err);
      rethrow;
    } on Object catch (err) {
      const wrapped = ApiError(0, ApiCode.server, kServerText);
      if (epoch == _epoch && identical(e.inflight, completer.future)) _set(e, error: wrapped, fetching: false);
      completer.completeError(err);
      throw wrapped;
    } finally {
      if (identical(e.inflight, completer.future)) {
        e.inflight = null;
        e.cancel = null;
      }
    }
  }

  /// 진행 중 받기를 취소한다(웹 cancelQueries). 쓰기가 낡은 응답에 덮이지 않게.
  Future<void> hold(ResKey k) async {
    final e = _entries[k];
    final t = e?.cancel;
    if (e == null || t == null) return;
    t.cancel('hold');
    e.cancel = null;
    e.inflight = null;
    _set(e, fetching: false);
  }

  /// 묶음 무효화: 구독 중인 키는 즉시 다시 받고 기다린다(실패는 조용히). 구독 없는 키는 다음 구독 때 받는다.
  Future<void> invalidate(ResKeyPrefix p) async {
    final targets = _entries.values.where((e) => p.matches(e.key) && e.active).map((e) => e.key).toList();
    await Future.wait([
      for (final k in targets) load<Object?>(k, force: true).then<void>((_) {}, onError: (Object _) {}),
    ]);
  }

  /// 구독 중인 키를 모두 다시 받는다(다시 연결). except가 참인 키(폴러가 맡은 키)는 건너뜀.
  Future<void> refetchActive({bool Function(ResKey k)? except}) async {
    final targets = activeKeys.where((k) => !(except?.call(k) ?? false)).toList();
    await Future.wait([
      for (final k in targets) load<Object?>(k, force: true).then<void>((_) {}, onError: (Object _) {}),
    ]);
  }

  // ---------- 넣기 ----------

  /// 받은 값 넣기(같은 id의 같은 행은 이전 객체를 그대로).
  void put<V>(ResKey k, V data) {
    final e = _entry(k);
    final shared = _share(e.value.data, data);
    if (identical(shared, e.value.data)) return;
    e.value = ResState<Object?>(data: shared, fetching: e.value.fetching, stamp: e.value.stamp + 1);
    onData?.call(k, shared);
  }

  /// 캐시 값을 바꾼다(data가 없으면 아무것도 안 함). 같은 객체를 돌려주면 그리기 없음.
  void setData<V>(ResKey k, V Function(V prev) update) {
    final e = _entries[k];
    final prev = e?.value.data;
    if (e == null || prev == null) return;
    final next = update(prev as V);
    if (identical(next, prev)) return;
    e.value = ResState<Object?>(data: next, error: e.value.error, fetching: e.value.fetching, stamp: e.value.stamp + 1);
    onData?.call(k, next);
  }

  /// 서버에서 받은 값을 넣는다. 지금 값과 같으면(toJson 비교) 넣지 않고 false(폴러).
  bool applyServerData<V>(ResKey k, V next) {
    final prev = _entries[k]?.value.data;
    if (prev != null && sameModel(prev, next)) return false;
    put<V>(k, next);
    return true;
  }

  // ---------- 쓰기 중 표시(폴러가 낡은 응답으로 낙관적 값을 덮지 않게) ----------

  /// 쓰기 시작. 돌려준 함수로 끝낸다. 시작·끝 모두 세대를 올린다.
  VoidCallback beginWrite(List<ResKey> ks) {
    final es = [for (final k in ks) _entry(k)];
    for (final e in es) {
      e.pending += 1;
      e.gen += 1;
    }
    var ended = false;
    return () {
      if (ended) return;
      ended = true;
      for (final e in es) {
        e.pending = e.pending > 0 ? e.pending - 1 : 0;
        e.gen += 1;
      }
    };
  }

  int writeGen(ResKey k) => _entries[k]?.gen ?? 0;

  bool isWriting(ResKey k) => (_entries[k]?.pending ?? 0) > 0;

  // ---------- 비우기 ----------

  /// 로그아웃·401 취소: 값·오류·쓰기 표시를 모두 비운다(구독은 그대로, 진행 중 받기는 버림).
  void clearAll() {
    _epoch += 1;
    for (final e in _entries.values) {
      e.cancel?.cancel('clear');
      e.cancel = null;
      e.inflight = null;
      e.pending = 0;
      e.gen += 1;
      e.value = ResState<Object?>(stamp: e.value.stamp + 1);
    }
  }

  // ---------- 받기 알림(relocating이 씀) ----------

  /// 서버에서 값을 받을 때마다(load 성공·폴러 회차 — 값이 같아도). 해제 함수를 돌려준다.
  VoidCallback addFetchListener(void Function(ResKey key, Object? data) fn) {
    _fetchListeners.add(fn);
    return () => _fetchListeners.remove(fn);
  }

  /// 폴러가 한 회차를 받았을 때(값이 같아도) 알린다.
  void emitPolled(ResKey k, Object? data) => _emitFetched(k, data);

  void _emitFetched(ResKey k, Object? data) {
    for (final fn in [..._fetchListeners]) {
      fn(k, data);
    }
  }
}

// ---------- 같은 값 공유 ----------

Object? _share(Object? prev, Object? next) {
  if (prev == null || next == null || identical(prev, next)) return next;
  if (next is List<Save> && prev is List<Save>) return _shareList<Save>(prev, next, (s) => s.id);
  if (next is List<Trip> && prev is List<Trip>) return _shareList<Trip>(prev, next, (t) => t.id);
  if (next is TripDetail && prev is TripDetail) return _shareDetail(prev, next);
  if (sameModel(prev, next)) return prev;
  return next;
}

List<M> _shareList<M extends Object>(List<M> prev, List<M> next, int Function(M x) id) {
  final byId = <int, M>{for (final p in prev) id(p): p};
  var allSame = prev.length == next.length;
  final out = <M>[];
  for (var i = 0; i < next.length; i++) {
    final n = next[i];
    final p = byId[id(n)];
    final x = (p != null && sameModel(p, n)) ? p : n;
    out.add(x);
    if (allSame && !identical(x, prev[i])) allSame = false;
  }
  return allSame ? prev : List<M>.unmodifiable(out);
}

TripDetail _shareDetail(TripDetail prev, TripDetail next) {
  final trip = sameModel(prev.trip, next.trip) ? prev.trip : next.trip;
  final members = _shareList<Member>(prev.members, next.members, (m) => m.id);
  final places = _shareList<TripPlace>(prev.places, next.places, (p) => p.tripPlaceId);
  final checklist = _shareList<ChecklistItem>(prev.checklist, next.checklist, (c) => c.id);
  final stays = _shareList<TripStay>(prev.stays, next.stays, (s) => s.id);
  // 항공편은 id가 없다 — (사람, 방향)이 열쇠다. 해시가 겹쳐도 값이 같을 때만 옛 것을 쓰므로 틀린 값이 남지 않는다.
  final flights = _shareList<MemberFlight>(prev.flights, next.flights, (f) => Object.hash(f.userId, f.direction));
  if (identical(trip, prev.trip) &&
      identical(members, prev.members) &&
      identical(places, prev.places) &&
      identical(checklist, prev.checklist) &&
      identical(stays, prev.stays) &&
      identical(flights, prev.flights) &&
      prev.inviteUrl == next.inviteUrl) {
    return prev;
  }
  return TripDetail(
    trip: trip,
    members: members,
    places: places,
    checklist: checklist,
    stays: stays,
    flights: flights,
    inviteUrl: next.inviteUrl,
  );
}
