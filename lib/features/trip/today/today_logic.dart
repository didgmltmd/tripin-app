// 여행 중 모드(일정 탭 맨 위 '오늘' 카드)의 계산. 화면 없이 시험한다.
// - 오늘이 여행 날짜 안이고 일정에 오늘 날짜의 날이 있으면 그 날을 쓴다(todayIndex).
// - 다음 정류장: 내가 아직 체크하지 않은(다녀왔어요·못 갔어요 둘 다 아닌) 정류장 가운데
//   지금 머무를 시간인 곳 → 아직 안 온 곳 → (시간이 다 지났으면) 첫 미체크 곳. 모두 체크했으면 null(오늘 끝).
// - 다시 만날 시각 알림: 오늘 따로 다니는 구간마다 끝 시각 15분 전(이미 지났으면 걸지 않음).
import '../../../data/models/models.dart';

/// 만날 시각 알림을 얼마나 먼저 울릴지
const kMeetAlarmLead = Duration(minutes: 15);

/// '오늘' 카드 제목 앞 글자
const kTodayLabel = '여행 중';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 'HH:MM' → 하루의 분. 알아볼 수 없으면 null.
int? hhmmToMin(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 47 || min > 59) return null;
  return h * 60 + min;
}

/// 하루의 분 → 'HH:MM'(24시를 넘으면 다음 날 시각으로 접음)
String minToHhmm(int m) {
  final x = ((m % 1440) + 1440) % 1440;
  return '${(x ~/ 60).toString().padLeft(2, '0')}:${(x % 60).toString().padLeft(2, '0')}';
}

/// 오늘이 여행 중인 날이면 그 날의 일정 번호(0부터). 일정의 날짜가 없거나 오늘이 여행 밖이면 null.
int? todayIndex(Plan plan, DateTime now) {
  final today = _iso(now);
  for (var i = 0; i < plan.days.length; i++) {
    if (plan.days[i].date == today) return i;
  }
  return null;
}

/// 여행이 끝났는지(마지막 날 다음 날부터). 날짜 없는 여행은 false.
bool tripEnded(Trip trip, DateTime now) {
  final end = trip.endDate ?? trip.startDate;
  if (end == null) return false;
  return _iso(now).compareTo(end) > 0;
}

enum NextKind {
  /// 지금 머무를 시간(도착 ≤ 지금 < 떠날 시각)
  here,

  /// 아직 오기 전 — 지금 출발하면 됨(출발 시각이 지났거나 지금)
  goNow,

  /// 아직 오기 전 — 출발까지 여유
  later,

  /// 시간은 지났는데 체크하지 않음
  overdue,
}

/// 다음 정류장 한 곳과 안내 글
class NextStop {
  const NextStop({required this.stop, required this.index, required this.kind, required this.text});

  final PlanStop stop;

  /// 그날 정류장 번호(0부터)
  final int index;
  final NextKind kind;

  /// 카드 둘째 줄(예: '13:30 도착 · 12:58에 출발하면 돼요')
  final String text;
}

String _modeLabel(String mode) => mode == 'transit' ? '대중교통' : '걸어서';

/// 지금 시각(now)과 내 체크(myVisits: tripPlaceId → 'visited'|'skipped')로 다음 정류장을 고른다. 모두 체크했으면 null.
NextStop? nextStop(PlanDay day, Map<int, String?> myVisits, DateTime now) {
  final nowMin = now.hour * 60 + now.minute;
  final open = <int>[
    for (var i = 0; i < day.stops.length; i++)
      if (myVisits[day.stops[i].id] == null) i,
  ];
  if (open.isEmpty) return null;
  for (final i in open) {
    final s = day.stops[i];
    final a = hhmmToMin(s.arrive);
    final l = hhmmToMin(s.leave);
    if (a != null && l != null && a <= nowMin && nowMin < l) {
      return NextStop(stop: s, index: i, kind: NextKind.here, text: '지금 머무를 시간이에요 · ${s.leave}까지');
    }
  }
  for (final i in open) {
    final s = day.stops[i];
    final a = hhmmToMin(s.arrive);
    if (a == null || a <= nowMin) continue;
    final leaveBy = a - s.travelMin;
    final how = s.travelMin > 0 ? ' · ${_modeLabel(s.mode)} ${s.travelMin}분' : '';
    if (leaveBy <= nowMin) return NextStop(stop: s, index: i, kind: NextKind.goNow, text: '${s.arrive} 도착 · 지금 출발하면 돼요$how');
    final wait = leaveBy - nowMin;
    final waitText = wait >= 60 ? '${wait ~/ 60}시간${wait % 60 == 0 ? '' : ' ${wait % 60}분'}' : '$wait분';
    return NextStop(stop: s, index: i, kind: NextKind.later, text: '${s.arrive} 도착 · ${minToHhmm(leaveBy)}에 출발하면 돼요($waitText 뒤)$how');
  }
  final i = open.first;
  final s = day.stops[i];
  return NextStop(stop: s, index: i, kind: NextKind.overdue, text: '${s.arrive} 예정이었어요 · 다녀왔으면 체크해 주세요');
}

/// 오늘 체크한 수와 전체 수(카드 머리 '3곳 중 1곳 다녀왔어요')
({int done, int total}) dayProgress(PlanDay day, Map<int, String?> myVisits) =>
    (done: day.stops.where((s) => myVisits[s.id] != null).length, total: day.stops.length);

/// 길찾기 주소: 서버가 준 directionsUrl, 없으면 Google 지도 길찾기(그 정류장까지, 이동 수단 맞춤)
String directionsTo(PlanStop s) =>
    s.directionsUrl ??
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${s.lat},${s.lng}',
      'travelmode': s.mode == 'transit' ? 'transit' : 'walking',
    }).toString();

/// 오늘 따로 다니는 구간의 '다시 만날 시각' 알림(이미 지난 것은 뺀다). date = 그날 'YYYY-MM-DD'.
List<({int splitId, DateTime at, String meetAt, String place})> meetAlarmsFor(PlanDay day, DateTime now) {
  final date = DateTime.tryParse(day.date ?? '');
  if (date == null) return const [];
  final out = <({int splitId, DateTime at, String meetAt, String place})>[];
  for (final sp in day.splits) {
    final end = hhmmToMin(sp.end);
    if (end == null) continue;
    final meet = DateTime(date.year, date.month, date.day).add(Duration(minutes: end));
    final at = meet.subtract(kMeetAlarmLead);
    if (!at.isAfter(now)) continue;
    out.add((splitId: sp.splitId, at: at, meetAt: sp.end, place: sp.meetName));
  }
  return out;
}

/// 알림 글: 제목 '15분 뒤 다시 만나요' · 본문 '17:00 츠타야 시부야에서 만나요'
({String title, String body}) meetAlarmText(String meetAt, String place) =>
    (title: '${kMeetAlarmLead.inMinutes}분 뒤 다시 만나요', body: place.isEmpty ? '$meetAt에 다시 만나요' : '$meetAt $place에서 만나요');

/// 알림 번호(같은 구간은 같은 번호 — 다시 걸면 바뀜)
int meetAlarmId(int splitId) => 700000 + splitId;
