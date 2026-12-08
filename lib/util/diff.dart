// 이전 값과 비교하기(웹 lib/diff.ts). 목록은 id + 같은 객체 유지로 바뀐 행만 다시 그리므로,
// 여기 것은 '무엇이 새로 들어왔나·바뀌었나'를 알아야 하는 곳(새 저장 토스트·번쩍)에서만 쓴다.
import 'dart:convert';

import '../data/models/models.dart';

class DiffResult<E> {
  const DiffResult({required this.added, required this.removed, required this.changed, required this.same});

  final List<E> added;
  final List<E> removed;

  /// next 쪽 값
  final List<E> changed;

  /// 추가·삭제·변경·순서 변화가 하나도 없음
  final bool same;
}

/// id로 짝짓고 sig(서명)로 바뀜을 판단한다.
DiffResult<E> diffById<E>(List<E> prev, List<E> next, int Function(E x) id, String Function(E x) sig) {
  final before = <int, E>{for (final x in prev) id(x): x};
  final seen = <int>{};
  final added = <E>[];
  final changed = <E>[];
  for (final x in next) {
    final k = id(x);
    seen.add(k);
    final old = before[k];
    if (old == null) {
      added.add(x);
    } else if (!identical(old, x) && sig(old) != sig(x)) {
      changed.add(x);
    }
  }
  final removed = [for (final x in prev) if (!seen.contains(id(x))) x];
  var reordered = false;
  if (prev.length == next.length) {
    for (var i = 0; i < prev.length; i++) {
      if (id(prev[i]) != id(next[i])) {
        reordered = true;
        break;
      }
    }
  }
  return DiffResult(
    added: added,
    removed: removed,
    changed: changed,
    same: added.isEmpty && removed.isEmpty && changed.isEmpty && !reordered,
  );
}

/// 카드·행이 보여 주는 저장 필드 서명.
String saveSig(Save s) => jsonEncode([
      s.title,
      s.subtitle,
      s.placeConfirmed,
      s.place.rawStatus,
      s.place.lat,
      s.place.lng,
      s.place.source,
      s.place.name,
      s.tripIds,
    ]);

/// 여행 장소 행 서명(투표·담은 사람·장소 상태).
String tripPlaceSig(TripPlace p) =>
    jsonEncode([p.votes.like, p.votes.dislike, p.votes.must, p.myVote?.name, p.addedBy, saveSig(p.save)]);

/// 준비물 행 서명.
String checkSig(ChecklistItem c) => jsonEncode([c.title, c.done, c.doneByName, c.assigneeId, c.assigneeName]);
