// T3 여행 목록의 순수 계산(웹 screens/trips.tsx 그대로): 정렬·지난 여행·안 담은 장소·제목.
// 화면(trips_screen.dart)과 단위 시험(test/unit/w3_logic_test.dart)이 함께 쓴다.
import '../../data/models/models.dart';
import '../../util/format.dart';

/// 오늘(D-day·달력 기준). W3 화면은 모두 이것을 읽는다 — 시험·골든이 고정된 날로 바꾼다(날이 바뀌어도 그림이 같게).
DateTime Function() tripClock = DateTime.now;

/// 오늘
DateTime tripToday() => tripClock();

/// 큰 제목: '여행 {n}개', 0개거나 모르면 '여행'.
String tripsTitle(int? n) => n != null && n > 0 ? '여행 $n개' : '여행';

/// 여행 중 → 다가오는 순(출발 빠른 순) → 날짜 미정 → 지난 여행(최근 순). 같은 묶음 안 그 밖은 id 큰 것이 먼저.
List<Trip> sortTrips(Iterable<Trip> trips, {DateTime? today}) {
  int rank(Trip t) => switch (dday(t.startDate, t.endDate, today: today).kind) {
        DDayKind.during => 0,
        DDayKind.before => 1,
        DDayKind.none => 2,
        DDayKind.after => 3,
      };
  final list = [...trips];
  list.sort((a, b) {
    final ra = rank(a);
    final rb = rank(b);
    if (ra != rb) return ra - rb;
    if (ra == 1) return (a.startDate ?? '').compareTo(b.startDate ?? '');
    if (ra == 3) return (b.endDate ?? b.startDate ?? '').compareTo(a.endDate ?? a.startDate ?? '');
    return b.id - a.id;
  });
  return list;
}

/// 지난 여행인지(다녀옴)
bool isPastTrip(Trip t, {DateTime? today}) => dday(t.startDate, t.endDate, today: today).kind == DDayKind.after;

/// 안 담은 장소: 장소 없는 릴스를 뺀 저장 중 어느 여행에도 없는 것, 최신이 먼저.
List<Save> unassignedOf(List<Save>? saves) {
  if (saves == null) return const [];
  final out = saves.where((s) => s.place.status != PlaceStatus.notPlace && (s.tripIds?.isEmpty ?? true)).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return out;
}

/// 목록 티켓 발 줄: '장소 {n}곳 · {m}명'(웹 TripTicket foot)
String tripFoot(Trip t) => '장소 ${t.placeCount ?? 0}곳 · ${t.memberCount ?? 1}명';

/// 여행이 적으면(2개 이하) '다음 여행' 빈 티켓 자리와 '안 담은 장소' 줄을 둔다(웹 few)
bool fewTrips(int n) => n <= 2;
