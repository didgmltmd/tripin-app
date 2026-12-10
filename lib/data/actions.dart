// 데이터를 바꾸는 동작은 여기 한 곳(웹 lib/actions.ts를 줄 단위로, 명세 §4.8).
// 화면·시트는 ref.read(actionsProvider).xxx()만 부르고, 바뀐 값은 각자의 공급자 구독으로 제자리에 반영된다.
// 실패하면 낙관적 값을 되돌리고 오류를 그대로 던진다. 토스트·햅틱은 부른 화면이 낸다(runAction, F).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_client.dart';
import 'api/endpoints.dart';
import 'cache/resource_cache.dart';
import 'models/models.dart';
import 'providers.dart';
import 'relocating.dart';

/// 내 저장인지 세 갈래: saves 캐시에 그 id가 있으면 yes, 캐시가 있는데 없으면 no, 캐시가 아직 없으면 unknown.
/// 이름 고치기 권한(canEdit)은 yes일 때만, '{이름}님이 담음'은 no일 때만.
enum MySave { yes, no, unknown }

/// 담은 사람 문구(adderText)에 넘길 값: yes → true, no → false, unknown → null.
bool? mineOrUnknown(MySave s) => s == MySave.unknown ? null : s == MySave.yes;

/// saves 캐시로 본 내 저장 여부(받지 않음).
MySave mySaveStateOf(ResourceCache cache, int saveId) {
  final list = cache.peek<List<Save>>(ResKey.saves);
  if (list == null) return MySave.unknown;
  return list.any((s) => s.id == saveId) ? MySave.yes : MySave.no;
}

typedef _VoteSnap = ({Votes votes, VoteValue? myVote});

class _VoteLine {
  _VoteLine(this.want);

  /// 마지막으로 고른 값(줄이 끝날 때 서버에 이 값이 있어야 함)
  VoteValue? want;

  /// 줄이 시작될 때의 캐시 값(실패하면 여기로 되돌린다). 첫 반영 전이면 null
  _VoteSnap? base;
  late Future<void> run;
}

class TripinActions {
  TripinActions(this.api, this.cache, this.ref);

  final ApiClient api;
  final ResourceCache cache;
  final Ref<Object?> ref;

  final _voteLines = <String, _VoteLine>{};

  Relocating get _relocating => ref.read(relocatingProvider);

  // ---------- 공통 ----------

  void _patchTrip(int tripId, TripDetail Function(TripDetail d) fn) => cache.setData<TripDetail>(ResKey.trip(tripId), fn);

  TripDetail? _peekTrip(int tripId) => cache.peek<TripDetail>(ResKey.trip(tripId));

  MySave mySaveState(int saveId) => mySaveStateOf(cache, saveId);

  // ---------- 저장 ----------

  /// 이 저장을 담은 모든 캐시(saves와 열린 trip:*)에서 같은 save를 교체한다. saves 쪽 tripIds는 보존.
  Save _replaceSave(Save next) {
    var merged = next;
    cache.setData<List<Save>>(ResKey.saves, (list) {
      return List.unmodifiable([
        for (final s in list)
          if (s.id != next.id) s else (merged = next.copyWith(tripIds: next.tripIds ?? s.tripIds)),
      ]);
    });
    for (final (key, detail) in cache.tripsInCache().toList()) {
      if (!detail.places.any((p) => p.save.id == next.id)) continue;
      cache.setData<TripDetail>(
        key,
        (d) => d.copyWith(
          places: [
            for (final p in d.places)
              if (p.save.id == next.id) p.copyWith(save: next.copyWith(tripIds: p.save.tripIds)) else p,
          ],
        ),
      );
    }
    return merged;
  }

  /// 이름 확정(PATCH). 응답 save로 saves와 열린 trip:* 안의 같은 save를 바꾸고, 이름이 있으면 '위치를 다시 찾는 중'을 켠다.
  /// name이 null이면 캡션에서 찾은 이름으로 되돌린다.
  Future<Save> confirmPlace(int saveId, String? name) async {
    final tripKeys = [
      for (final (k, d) in cache.tripsInCache())
        if (d.places.any((p) => p.save.id == saveId)) k,
    ];
    final done = cache.beginWrite([ResKey.saves, ...tripKeys]);
    try {
      final next = await api.patchSave(saveId, name);
      await Future.wait([cache.hold(ResKey.saves), for (final k in tripKeys) cache.hold(k)]);
      final merged = _replaceSave(next);
      if (name != null && name.isNotEmpty) {
        _relocating.start(merged);
      } else {
        _relocating.stop(saveId);
      }
      return merged;
    } finally {
      done();
    }
  }

  // ---------- 여행에 담기·빼기 ----------

  void _addTripIds(List<int> saveIds, int tripId) {
    final ids = saveIds.toSet();
    cache.setData<List<Save>>(
      ResKey.saves,
      (list) => List.unmodifiable([
        for (final s in list)
          if (ids.contains(s.id)) s.copyWith(tripIds: {...?s.tripIds, tripId}.toList()) else s,
      ]),
    );
  }

  void _bumpPlaceCount(int tripId, int by) {
    if (by == 0) return;
    cache.setData<List<Trip>>(
      ResKey.trips,
      (list) => List.unmodifiable([
        for (final t in list)
          if (t.id == tripId) t.copyWith(placeCount: (t.placeCount ?? 0) + by < 0 ? 0 : (t.placeCount ?? 0) + by) else t,
      ]),
    );
  }

  /// 장소 하나를 여행에 담는다(P5). saves.tripIds 추가, trips.placeCount += added, 그 여행 상세·일정은 무효화.
  Future<void> addToTrip(int saveId, int tripId) async {
    final done = cache.beginWrite([ResKey.saves, ResKey.trips, ResKey.trip(tripId)]);
    try {
      final added = await api.addPlaces(tripId, [saveId]);
      _addTripIds([saveId], tripId);
      _bumpPlaceCount(tripId, added);
    } finally {
      done();
    }
    unawaited(cache.invalidate(ResKey.trip(tripId)));
    unawaited(cache.invalidate(ResKey.plan(tripId)));
  }

  /// 여러 장소를 담는다(R2·F1 addSaveId). 그 여행 상세 캐시가 있으면 다시 받은 뒤 실제로 담긴 수를 돌려준다.
  Future<int> addPlacesToTrip(int tripId, List<int> saveIds) async {
    final key = ResKey.trip(tripId);
    final done = cache.beginWrite([ResKey.saves, ResKey.trips, key]);
    var added = 0;
    try {
      added = await api.addPlaces(tripId, saveIds);
      _addTripIds(saveIds, tripId);
      _bumpPlaceCount(tripId, added);
    } finally {
      done();
    }
    unawaited(cache.invalidate(ResKey.plan(tripId)));
    if (cache.peek<TripDetail>(key) != null) {
      try {
        await cache.load<TripDetail>(key, force: true);
      } on Object {
        // 다시 받기 실패는 다음 폴링이 맞춘다(담기는 이미 됨)
      }
    }
    return added;
  }

  /// 여행에서 빼기(P4 확인 뒤). 응답 뒤 trip(id)에서 그 장소를 지우고 그 저장의 tripIds·여행 장소 수를 고친다.
  Future<void> removeTripPlace(int tripId, int tp) async {
    final key = ResKey.trip(tripId);
    final done = cache.beginWrite([key, ResKey.saves, ResKey.trips]);
    try {
      await api.removePlace(tripId, tp);
      await cache.hold(key);
      int? saveId;
      for (final p in _peekTrip(tripId)?.places ?? const <TripPlace>[]) {
        if (p.tripPlaceId == tp) saveId = p.save.id;
      }
      _patchTrip(tripId, (d) => d.copyWith(places: [for (final p in d.places) if (p.tripPlaceId != tp) p]));
      if (saveId != null) {
        cache.setData<List<Save>>(
          ResKey.saves,
          (list) => List.unmodifiable([
            for (final s in list)
              if (s.id == saveId) s.copyWith(tripIds: [for (final t in s.tripIds ?? const <int>[]) if (t != tripId) t]) else s,
          ]),
        );
      }
      _bumpPlaceCount(tripId, -1);
    } finally {
      done();
    }
    unawaited(cache.invalidate(ResKey.plan(tripId)));
  }

  // ---------- 투표 ----------

  _VoteSnap? _snapVote(int tripId, int tp) {
    for (final p in _peekTrip(tripId)?.places ?? const <TripPlace>[]) {
      if (p.tripPlaceId == tp) return (votes: p.votes, myVote: p.myVote);
    }
    return null;
  }

  /// 그 장소 캐시에 내 투표 next를 바로 반영한다(지금 캐시의 내 표에서 next로).
  void _showVote(int tripId, int tp, VoteValue? next) {
    _patchTrip(
      tripId,
      (d) => d.copyWith(
        places: [
          for (final p in d.places)
            if (p.tripPlaceId == tp && p.myVote != next)
              p.copyWith(votes: p.votes.apply(p.myVote, next), myVote: next)
            else
              p,
        ],
      ),
    );
  }

  /// 투표(낙관적). 같은 값을 다시 누르면 화면이 next=null로 부른다(취소). 같은 장소에 줄이 돌고 있으면 그 줄의 마지막 값만
  /// 바꾸고 같은 Future를 돌려준다(줄이 앞 PUT 뒤에 그 값을 보냄). 실패하면 줄이 시작될 때 값으로 되돌리고 던진다.
  Future<void> castVote(int tripId, int tp, VoteValue? next) {
    final k = '$tripId:$tp';
    final running = _voteLines[k];
    if (running != null) {
      running.want = next;
      // 줄이 이미 캐시에 반영을 시작했으면 지금 값도 바로 보인다(아니면 줄이 시작하며 want를 반영함)
      if (running.base != null) _showVote(tripId, tp, next);
      return running.run;
    }
    final key = ResKey.trip(tripId);
    final line = _VoteLine(next);
    _voteLines[k] = line;
    line.run = () async {
      final done = cache.beginWrite([key]);
      try {
        await cache.hold(key);
        line.base = _snapVote(tripId, tp);
        _showVote(tripId, tp, line.want);
        var first = true;
        VoteValue? sent;
        while (first || sent != line.want) {
          first = false;
          sent = line.want;
          await api.vote(tripId, tp, sent);
        }
      } on Object {
        final b = line.base;
        if (b != null) {
          // 그사이 다른 받기로 바뀌지 않았을 때만(내가 보인 값 그대로일 때) 되돌린다.
          final want = line.want;
          _patchTrip(
            tripId,
            (d) => d.copyWith(
              places: [
                for (final p in d.places)
                  if (p.tripPlaceId == tp && p.myVote == want) p.copyWith(votes: b.votes, myVote: b.myVote) else p,
              ],
            ),
          );
        }
        rethrow;
      } finally {
        _voteLines.remove(k);
        done();
      }
      // 그사이 다른 받기가 덮었으면 서버 값을 다시 받는다.
      for (final p in _peekTrip(tripId)?.places ?? const <TripPlace>[]) {
        if (p.tripPlaceId == tp && p.myVote != line.want) unawaited(cache.invalidate(key));
      }
    }();
    return line.run;
  }

  // ---------- 준비물 ----------

  /// 항목 추가. POST 응답 id로 그 자리(목록 끝)에 넣고 id를 돌려준다. 제목은 trim + 60자.
  Future<int> addCheckItem(int tripId, String title, String scope) async {
    final key = ResKey.trip(tripId);
    final done = cache.beginWrite([key]);
    try {
      final clean = _clip60(title.trim());
      final id = await api.addChecklist(tripId, clean, scope);
      await cache.hold(key);
      final item = ChecklistItem(id: id, title: clean, scope: scope);
      _patchTrip(tripId, (d) => d.checklist.any((i) => i.id == id) ? d : d.copyWith(checklist: [...d.checklist, item]));
      return id;
    } finally {
      done();
    }
  }

  void _patchItem(int tripId, int itemId, ChecklistItem Function(ChecklistItem i) fn) =>
      _patchTrip(tripId, (d) => d.copyWith(checklist: [for (final i in d.checklist) if (i.id == itemId) fn(i) else i]));

  /// 체크(낙관적). 챙긴 사람 = 나. 실패하면 되돌리고 던진다.
  Future<void> toggleCheck(int tripId, ChecklistItem item) async {
    final key = ResKey.trip(tripId);
    final next = !item.done;
    final me = ref.read(sessionProvider).user?.nickname;
    final done = cache.beginWrite([key]);
    ({bool done, String? doneByName})? before;
    try {
      await cache.hold(key);
      _patchItem(tripId, item.id, (i) {
        before = (done: i.done, doneByName: i.doneByName);
        return i.copyWith(done: next, doneByName: next ? me : null);
      });
      await api.patchChecklist(item.id, done: next);
    } on Object {
      final b = before;
      if (b != null) {
        _patchItem(tripId, item.id, (i) => i.done == next ? i.copyWith(done: b.done, doneByName: b.doneByName) : i);
      }
      rethrow;
    } finally {
      done();
    }
    for (final i in _peekTrip(tripId)?.checklist ?? const <ChecklistItem>[]) {
      if (i.id == item.id && i.done != next) unawaited(cache.invalidate(key));
    }
  }

  /// 담당자 정하기·지우기(member null). 응답 뒤 그 행을 바꾼다.
  Future<void> setAssignee(int tripId, int itemId, Member? member) async {
    final key = ResKey.trip(tripId);
    final done = cache.beginWrite([key]);
    try {
      await api.patchChecklist(itemId, assigneeId: member?.id);
      await cache.hold(key);
      _patchItem(tripId, itemId, (i) => i.copyWith(assigneeId: member?.id, assigneeName: member?.nickname));
    } finally {
      done();
    }
  }

  /// 항목 이름 바꾸기. 응답 뒤 그 행 제자리 교체.
  Future<void> renameCheck(int tripId, int itemId, String title) async {
    final key = ResKey.trip(tripId);
    final clean = _clip60(title.trim());
    final done = cache.beginWrite([key]);
    try {
      await api.patchChecklist(itemId, title: clean);
      await cache.hold(key);
      _patchItem(tripId, itemId, (i) => i.copyWith(title: clean));
    } finally {
      done();
    }
  }

  /// 항목 삭제(확인 없음, 낙관적). 실패하면 같은 자리에 되살리고 던진다.
  Future<void> deleteCheck(int tripId, int itemId) async {
    final key = ResKey.trip(tripId);
    final done = cache.beginWrite([key]);
    ({ChecklistItem item, int index})? removed;
    try {
      await cache.hold(key);
      _patchTrip(tripId, (d) {
        final index = d.checklist.indexWhere((i) => i.id == itemId);
        if (index < 0) return d;
        removed = (item: d.checklist[index], index: index);
        return d.copyWith(checklist: [for (final i in d.checklist) if (i.id != itemId) i]);
      });
      await api.deleteChecklist(itemId);
    } on Object {
      final r = removed;
      if (r != null) {
        _patchTrip(tripId, (d) {
          if (d.checklist.any((i) => i.id == itemId)) return d;
          final list = [...d.checklist];
          list.insert(r.index < list.length ? r.index : list.length, r.item);
          return d.copyWith(checklist: list);
        });
      }
      rethrow;
    } finally {
      done();
    }
  }

  // ---------- 만들기·참여·옮기기·가입 ----------

  /// 새 여행(F1). 성공하면 trips 무효화.
  Future<int> createTrip(TripDraft draft) async {
    final id = await api.createTrip(draft);
    unawaited(cache.invalidate(ResKey.trips));
    return id;
  }

  /// 초대 참여(F2). 성공하면 trips 무효화.
  Future<int> joinTrip(String token) async {
    final tripId = await api.joinTrip(token);
    unawaited(cache.invalidate(ResKey.trips));
    return tripId;
  }

  /// 릴스 옮기기(F3). 400 {ok:false,status}는 값으로. 성공하면 세션 다시 확인 + saves 무효화.
  Future<ClaimResult> claimLink(String token) async {
    final r = await api.claimLink(token);
    if (r is ClaimOk) {
      await ref.read(sessionProvider.notifier).refresh();
      unawaited(cache.invalidate(ResKey.saves));
    }
    return r;
  }

  /// 닉네임 가입(A2·A3). 400 문구 '닉네임은 1~20자로 입력해 주세요'는 그대로 던진다. 성공하면 세션 다시 확인.
  Future<User> signup(String nickname) async {
    final user = await api.signup(nickname.trim());
    await ref.read(sessionProvider.notifier).refresh();
    return ref.read(sessionProvider).user ?? user;
  }

  /// 소셜 로그인·연결(Apple·Google 앱 SDK 토큰 — platform/native_auth.dart). 로그아웃 상태면 그 수단의 계정으로 로그인(없으면 새로 만듦),
  /// 로그인 상태면 지금 계정에 붙인다(그 수단이 다른 계정 것이면 409 그대로 던짐). 성공하면 adoptSession.
  Future<NativeLoginResult> nativeLogin(String provider, Map<String, Object?> body) async {
    final r = await api.nativeLogin(provider, body);
    await adoptSession();
    return r;
  }

  /// 이 기기 세션이 가리키는 계정이 바뀌었을 수 있을 때(소셜 로그인·연결, 인스타 되찾기 — 서버가 세션을 예전 계정으로 옮김):
  /// 세션을 다시 확인하고, 계정이 바뀌었으면 위치 찾기를 모두 풀고 보이는 자원(저장·여행·열린 여행)을 새 계정 것으로 다시 받는다.
  /// (캐시 비우기·이미지 캐시 비우기는 SessionController.refresh가 계정이 바뀌면 함께 한다 — 옛 계정 값이 한 프레임도 남지 않게)
  Future<void> adoptSession() async {
    final before = ref.read(sessionProvider).user?.id;
    await ref.read(sessionProvider.notifier).refresh();
    final after = ref.read(sessionProvider).user?.id;
    if (before != null && after != before) {
      _relocating.stopAll();
      unawaited(cache.refetchActive());
    }
  }

  /// 로그아웃: logout → relocating 모두 풀기 → 캐시 비움 → 세션 비움 → sid 지움 → 이미지·응답 디스크 캐시 지움
  /// → 기기 설정 정리 → 화면 쪽 정리(열린 시트 닫기 → go('/onboarding') → 토스트 '로그아웃했어요', signOutUiProvider).
  Future<void> signOut() async {
    await api.logout();
    _relocating.stopAll();
    cache.clearAll();
    ref.read(sessionProvider.notifier).clearSession();
    await api.clearSid();
    final disk = ref.read(diskCacheProvider);
    if (disk != null) {
      await disk.clearResponses();
      await disk.clearImages();
    }
    await ref.read(prefsProvider).clearOnSignOut();
    await ref.read(signOutUiProvider)();
  }
}

/// 60자(글자 단위가 아니라 UTF-16 단위 — 웹 slice(0, 60)과 같게).
String _clip60(String s) => s.length > 60 ? s.substring(0, 60) : s;
