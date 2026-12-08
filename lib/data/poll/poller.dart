// 폴러(웹 lib/poll.ts, 명세 §4.9). 화면이 PollScope로 등록하고, 화면이 사라지면 자동 정리한다.
// - 같은 키를 두 곳이 등록하면 하나로 합친다(주기는 짧은 쪽, 최소 500ms). 첫 회차는 every 뒤(처음 값은 공급자가 받음).
// - 멈춤: 앱이 앞에 없음 · 글 입력 중(그 회차만 건너뜀) · 401로 멈춤 · 등록한 화면이 안 보임(when이 false).
//   글 입력 중 = platform/keyboard.dart userIsTyping(): 지금 보이는 현재 라우트의 입력칸에 포커스가 있고 키보드가 실제로 올라와 있을 때만.
//   (다른 라우트·숨은 탭에 포커스가 남았거나 키보드가 내려가 있으면 입력 중이 아니다.) 이 판정은 정의를 좁힌 것일 뿐,
//   실기기 TestFlight 빌드 2의 '장소 목록이 실시간으로 안 바뀜'의 원인으로 확인된 것이 아니다 — 위젯 시험에서 가입 → 연결 화면 뒤
//   글 입력 포커스는 옛 판정으로도 남지 않았다. 원인은 미확인이라 회차마다 결과를 남긴다(stats · 진단 기록 util/diag_log.dart).
// - 앞으로 올 때·다시 연결될 때(·다시 로그인된 뒤) 즉시 1회 — 이 1회는 글 입력 중이어도 돈다(앱 밖에 있던 동안의 변화를 바로 받게).
//   쓰기 중·세대가 바뀐 응답 버리기는 이 1회에도 그대로.
// - 응답이 같으면 캐시에 넣지 않는다(applyServerData false). 쓰기 중·세대가 바뀐 응답은 버린다. 그 밖 오류는 조용히 다음 회차
//   (화면에는 조용히 — 대신 stats에 마지막 오류를 남김).
// - 회차 결과(PollStat — 키·과제마다): 마지막 회차 시각·결과(반영·같음·버림·오류·건너뛴 이유)·마지막 응답 크기(목록이면 개수)·마지막 오류·
//   결과별 횟수. 결과가 바뀔 때·반영·오류는 진단 기록에도 남긴다(시험 빌드만). 설정 > 개발 > 진단이 보여 준다.
// - 401: 모두 멈추고 loginAgain() 한 번 → 로그인되면 다시 켜고 즉시 1회.
// - 폴링 결과에는 햅틱·큰 연출을 틀지 않는다(화면 몫).
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../copy/diag_copy.dart';
import '../../platform/keyboard.dart';
import '../../util/clock.dart';
import '../../util/diag_log.dart';
import '../api/api_client.dart';
import '../cache/resource_cache.dart';
import '../models/session.dart';

/// 장소(T1·T2) 4초, 여행 상세 5초, 연결 코드 상태 2초.
abstract final class PollEvery {
  static const saves = Duration(seconds: 4);
  static const trip = Duration(seconds: 5);
  static const connect = Duration(seconds: 2);
}

/// 글 입력 중인지(platform/keyboard.dart userIsTyping — 보이는 현재 라우트의 입력칸 + 키보드가 올라와 있음). 바인딩이 없으면 false.
bool defaultIsEditing() {
  try {
    return userIsTyping();
  } on Object {
    return false;
  }
}

/// 폴링 회차 하나의 결과(진단)
enum PollResult {
  applied(kPollApplied),
  same(kPollSame),
  droppedWriting(kPollDroppedWriting),
  droppedGen(kPollDroppedGen),
  error(kPollError),

  /// 과제 회차가 끝남(연결 코드 상태 — 결과는 과제가 스스로 처리)
  ran(kPollRan),
  skipHalted(kPollSkipHalted),
  skipBackground(kPollSkipBackground),
  skipEditing(kPollSkipEditing),
  skipHidden(kPollSkipHidden);

  const PollResult(this.label);

  /// 진단 글
  final String label;

  bool get skipped => name.startsWith('skip');
}

/// 키·과제 하나의 회차 기록(진단). 키가 풀렸다 다시 등록돼도(화면이 다시 붙음) 이어서 센다.
class PollStat {
  PollStat(this.name);

  /// 'saves' · 'trip_3' · 과제 이름
  final String name;

  /// 마지막 회차 시각(건너뜀 포함)과 결과
  DateTime? at;
  PollResult? result;

  /// 마지막으로 서버 응답을 받은 시각과 그 응답 크기(목록이면 개수, 아니면 null)
  DateTime? fetchedAt;
  int? size;

  /// 마지막 오류와 그 시각
  DateTime? errorAt;
  String? error;

  /// 결과별 횟수
  final Map<PollResult, int> counts = {};
}

/// 회차 오류의 진단 글(ApiError는 상태·종류와 해석 실패 문구, 그 밖은 앞 120자)
String pollErrorText(Object e) {
  if (e is ApiError) {
    final parse = e.data['parse'];
    return 'ApiError ${e.status} ${e.code.name}${parse is String ? ' · $parse' : ''}';
  }
  return parseFailureText(e);
}

class _Reg {
  _Reg(this.every, this.when);

  final Duration every;
  final bool Function() when;
}

class _Entry {
  _Entry(this.key);

  final ResKey key;
  final regs = <_Reg>{};
  Timer? timer;
  bool running = false;
  CancelToken cancel = CancelToken();
}

class _Task {
  _Task(this.run, this.every, this.when, this.name);

  final String name;
  final Future<void> Function(CancelToken cancel) run;
  final Duration every;
  final bool Function() when;
  final cancel = CancelToken();
  Timer? timer;
  bool busy = false;
  bool alive = true;
}

class Poller {
  Poller({
    required this.cache,
    Future<User?> Function()? loginAgain,
    bool Function()? isEditing,
    this.minInterval = const Duration(milliseconds: 500),
  })  : _loginAgain = loginAgain,
        _isEditing = isEditing ?? defaultIsEditing;

  final ResourceCache cache;
  final Future<User?> Function()? _loginAgain;
  final bool Function() _isEditing;
  final Duration minInterval;

  final _entries = <ResKey, _Entry>{};
  final _tasks = <_Task>{};
  final _stats = <String, PollStat>{};
  bool _halted = false;
  bool _foreground = true;

  /// 키·과제마다 회차 기록(진단 — 처음 등록된 순서)
  List<PollStat> get stats => List.unmodifiable(_stats.values);

  /// 이 회차의 결과를 남긴다. 결과가 바뀔 때·반영·오류는 진단 기록에도(시험 빌드만).
  void _note(String name, PollResult r, {Object? data, bool fetched = false, Object? error}) {
    final s = _stats.putIfAbsent(name, () => PollStat(name));
    final now = AppClock.now();
    final changed = s.result != r;
    s.at = now;
    s.result = r;
    s.counts[r] = (s.counts[r] ?? 0) + 1;
    if (fetched) {
      s.fetchedAt = now;
      s.size = data is List ? data.length : (data is Map ? data.length : null);
    }
    String? err;
    if (error != null) {
      err = pollErrorText(error);
      s.error = err;
      s.errorAt = now;
    }
    if (DiagLog.enabled && (changed || r == PollResult.applied || r == PollResult.error)) {
      DiagLog.add('poll', '$name ${r.label}${s.size != null && fetched ? ' ${s.size}건' : ''}${err != null ? ' · $err' : ''}');
    }
  }

  /// 건너뛴 이유(건너뛰지 않으면 null). now(즉시 1회)면 입력 중이어도 돈다.
  PollResult? _skipReason({required bool now}) {
    if (_halted) return PollResult.skipHalted;
    if (!_foreground) return PollResult.skipBackground;
    if (!now && _isEditing()) return PollResult.skipEditing;
    return null;
  }

  /// 401로 모두 멈췄는지.
  bool get halted => _halted;

  /// 앱이 앞에 있는지(lifecycle.dart가 넣음).
  bool get foreground => _foreground;

  /// 지금 폴러가 맡은 키(다시 연결 때 캐시의 '보이는 키 다시 받기'에서 뺌).
  Set<ResKey> get pollingKeys => _entries.keys.toSet();

  /// 정기 회차를 건너뛸지(401 멈춤 · 앱이 뒤 · 글 입력 중).
  bool get paused => _skipReason(now: false) != null;

  Duration _interval(_Entry e) {
    Duration? ms;
    for (final r in e.regs) {
      if (ms == null || r.every < ms) ms = r.every;
    }
    final v = ms ?? PollEvery.saves;
    return v < minInterval ? minInterval : v;
  }

  void _schedule(_Entry e) {
    e.timer?.cancel();
    e.timer = null;
    if (_halted || !identical(_entries[e.key], e)) return;
    e.timer = Timer(_interval(e), () {
      e.timer = null;
      unawaited(_tick(e).whenComplete(() => _schedule(e)));
    });
  }

  Future<void> _tick(_Entry e, {bool now = false}) async {
    if (e.running || !identical(_entries[e.key], e)) return;
    final name = e.key.diskName;
    final skip = _skipReason(now: now) ?? (e.regs.any((r) => r.when()) ? null : PollResult.skipHidden);
    if (skip != null) {
      _note(name, skip);
      return;
    }
    e.running = true;
    final gen = cache.writeGen(e.key);
    try {
      final data = await cache.fetchRaw(e.key, cancel: e.cancel, auth: ApiAuth.none);
      if (!identical(_entries[e.key], e) || _halted) return;
      // 그사이 이 키에 쓰기가 있었으면 낡은 응답이라 버린다(낙관적 값을 덮지 않음). 다음 회차가 맞춘다.
      if (cache.isWriting(e.key) || cache.writeGen(e.key) != gen) {
        _note(name, cache.isWriting(e.key) ? PollResult.droppedWriting : PollResult.droppedGen, data: data, fetched: true);
        return;
      }
      final changed = cache.applyServerData<Object?>(e.key, data);
      _note(name, changed ? PollResult.applied : PollResult.same, data: data, fetched: true);
      cache.emitPolled(e.key, data);
    } on ApiError catch (err) {
      if (err.code != ApiCode.aborted) _note(name, PollResult.error, error: err);
      // 기다리지 않는다: 이 회차가 끝나야(running=false) 로그인 뒤 재개 회차가 바로 돈다.
      if (err.code == ApiCode.unauthorized) unawaited(_halt());
    } on Object catch (err) {
      // 그 밖의 오류는 조용히 다음 회차(오프라인 띠는 ApiClient가 켬) — 진단에는 남긴다
      _note(name, PollResult.error, error: err);
    } finally {
      e.running = false;
    }
  }

  /// 등록된 키·과제를 즉시 한 번(앞으로 옴·다시 연결·다시 로그인). 글 입력 중이어도 돈다(등록한 화면이 안 보이면 건너뜀).
  void tickAllNow() {
    if (_halted) return;
    for (final e in _entries.values.toList()) {
      unawaited(_tick(e, now: true).whenComplete(() => _schedule(e)));
    }
    for (final t in _tasks.toList()) {
      unawaited(_runTask(t, now: true));
    }
  }

  Future<void> _halt() async {
    if (_halted) return;
    _halted = true;
    DiagLog.add('poll', kDiagHalted);
    for (final e in _entries.values) {
      e.timer?.cancel();
      e.timer = null;
    }
    for (final t in _tasks) {
      t.timer?.cancel();
      t.timer = null;
    }
    final login = _loginAgain;
    final user = login == null ? null : await login();
    if (user != null) _resume();
    // 닫았으면 세션이 비고 온보딩으로 간다. 다시 로그인되면 onSignedIn()으로 켠다.
  }

  void _resume() {
    if (!_halted) return;
    _halted = false;
    tickAllNow();
  }

  /// 그 키만 즉시 한 번(등록한 화면이 다시 보일 때).
  void tickNow(ResKey key) {
    final e = _entries[key];
    if (e == null || _halted) return;
    unawaited(_tick(e).whenComplete(() => _schedule(e)));
  }

  /// 세션에 사용자가 생겼을 때(가입·다시 로그인): 401로 멈춰 있었으면 다시 켠다.
  void onSignedIn() => _resume();

  /// 앱 앞/뒤(lifecycle). 앞으로 오면 즉시 한 번.
  void setForeground(bool on) {
    if (_foreground == on) return;
    _foreground = on;
    DiagLog.add('app', on ? kDiagForeground : kDiagBackground);
    if (on) tickAllNow();
  }

  /// 키를 every마다 다시 받는다. when()이 false면 그 회차를 건너뜀(등록한 화면이 안 보임). 해제 함수를 돌려준다.
  VoidCallback register(ResKey key, Duration every, [bool Function()? when]) {
    final e = _entries.putIfAbsent(key, () => _Entry(key));
    final reg = _Reg(every, when ?? () => true);
    e.regs.add(reg);
    _schedule(e);
    return () {
      e.regs.remove(reg);
      if (e.regs.isNotEmpty) {
        _schedule(e);
        return;
      }
      e.timer?.cancel();
      e.timer = null;
      e.cancel.cancel('unregister');
      if (identical(_entries[key], e)) _entries.remove(key);
    };
  }

  /// 캐시 밖 루프(연결 코드 상태 2초)에 같은 규칙: 멈춤 회차 건너뜀, 앞으로 옴·다시 연결 즉시 1회,
  /// 401이면 모든 폴러와 함께 멈추고 다시 로그인 한 번. run이 던지는 그 밖 오류는 조용히 다음 회차.
  /// run은 CancelToken을 받는다(해제하면 취소). name은 진단 기록의 이름. 해제 함수를 돌려준다.
  VoidCallback addTask(Future<void> Function(CancelToken cancel) run, Duration every, [bool Function()? when, String name = 'task']) {
    final t = _Task(run, every, when ?? () => true, name);
    _tasks.add(t);
    _nextTask(t);
    return () {
      t.alive = false;
      _tasks.remove(t);
      t.timer?.cancel();
      t.timer = null;
      t.cancel.cancel('unregister');
    };
  }

  void _nextTask(_Task t) {
    t.timer?.cancel();
    t.timer = null;
    if (!t.alive || _halted) return;
    final every = t.every < minInterval ? minInterval : t.every;
    t.timer = Timer(every, () => unawaited(_runTask(t)));
  }

  Future<void> _runTask(_Task t, {bool now = false}) async {
    if (!t.alive || t.busy) return;
    final skip = _skipReason(now: now) ?? (t.when() ? null : PollResult.skipHidden);
    if (skip != null) {
      _note(t.name, skip);
      return _nextTask(t);
    }
    t.busy = true;
    try {
      await t.run(t.cancel);
      _note(t.name, PollResult.ran);
    } on ApiError catch (err) {
      if (err.code != ApiCode.aborted) _note(t.name, PollResult.error, error: err);
      if (err.code == ApiCode.unauthorized) unawaited(_halt());
    } on Object catch (err) {
      // 조용히 다음 회차(진단에는 남김)
      _note(t.name, PollResult.error, error: err);
    } finally {
      t.busy = false;
      _nextTask(t);
    }
  }

  /// 모두 멈춘다(앱 종료·시험 정리).
  void dispose() {
    for (final e in _entries.values) {
      e.timer?.cancel();
      e.cancel.cancel('dispose');
    }
    _entries.clear();
    for (final t in _tasks) {
      t.alive = false;
      t.timer?.cancel();
      t.cancel.cancel('dispose');
    }
    _tasks.clear();
  }
}
