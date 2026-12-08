// 여행의 '할 일' 계산(웹 lib/trip-todo.ts). 여행 상세 할 일 줄(W3)이 쓴다.
import '../data/models/models.dart';

enum TodoId {
  unvoted,
  mine,
  unassigned;

  static TodoId? parse(String? v) {
    for (final t in values) {
      if (t.name == v) return t;
    }
    return null;
  }
}

class Todo {
  const Todo(this.id, this.count, this.label);

  final TodoId id;
  final int count;
  final String label;
}

/// 할 일 순서.
const kTodoIds = [TodoId.unvoted, TodoId.mine, TodoId.unassigned];

/// 할 일 칩을 누르면 갈 탭: unvoted → 장소, mine·unassigned → 준비물.
const Map<TodoId, String> kTodoTab = {TodoId.unvoted: 'places', TodoId.mine: 'check', TodoId.unassigned: 'check'};

/// 할 일 이름(숫자 없이).
const Map<TodoId, String> kTodoLabel = {
  TodoId.unvoted: '투표 안 한 곳',
  TodoId.mine: '내가 맡은 것',
  TodoId.unassigned: '담당 없는 준비물',
};

/// 칩 글자: '투표 안 한 곳 2'.
String todoLabel(TodoId id, int count) => '${kTodoLabel[id]} $count';

/// 담당을 나눌 수 있는 여행인지(멤버 2명 이상).
bool canAssign(TripDetail detail) => detail.members.length >= 2;

/// 할 일 하나의 개수.
int countTodo(TripDetail detail, User me, TodoId id) {
  switch (id) {
    case TodoId.unvoted:
      return detail.places.where((p) => p.myVote == null).length;
    case TodoId.mine:
      return detail.checklist.where((i) => i.scope == 'shared' && i.assigneeId == me.id && !i.done).length;
    case TodoId.unassigned:
      if (!canAssign(detail)) return 0;
      return detail.checklist.where((i) => i.scope == 'shared' && i.assigneeId == null && !i.done).length;
  }
}

/// count > 0인 할 일만, 위 순서로. 하나도 없으면 빈 목록(그 자리에 kTodoDoneText).
List<Todo> computeTodos(TripDetail detail, User me) => [
      for (final id in kTodoIds)
        if (countTodo(detail, me, id) case final n when n > 0) Todo(id, n, todoLabel(id, n)),
    ];

/// 할 일이 없을 때 같은 자리 문구.
const kTodoDoneText = '할 일을 모두 마쳤어요';
