// 여행 중 모드 계산(today_logic) · 공유 저장 딥링크 · 기록 영상·공유 저장 모델과 글자.
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/trip/more/recap_sheet.dart';
import 'package:tripin/features/trip/today/today_logic.dart';

const _stops = [
  PlanStop(id: 1, name: '블루보틀', arrive: '10:00', leave: '11:00', travelMin: 10, mode: 'walk'),
  PlanStop(id: 2, name: '츠타야', arrive: '11:30', leave: '13:00', travelMin: 20, mode: 'transit'),
  PlanStop(id: 3, name: '이치란', arrive: '14:00', leave: '15:00', travelMin: 15, mode: 'walk', directionsUrl: 'https://maps.example/3'),
];
const _day = PlanDay(index: 0, date: '2027-01-15', stops: _stops, totalKm: 3);

DateTime _at(int h, int m) => DateTime(2027, 1, 15, h, m);

void main() {
  test('시각 글자 ↔ 분', () {
    expect(hhmmToMin('09:05'), 545);
    expect(hhmmToMin('25:10'), 1510, reason: '자정을 넘긴 일정');
    expect(hhmmToMin('9시'), isNull);
    expect(minToHhmm(545), '09:05');
    expect(minToHhmm(1510), '01:10');
  });

  test('오늘 일정 번호 · 여행이 끝났는지', () {
    const plan = Plan(days: [_day, PlanDay(index: 1, date: '2027-01-16', stops: [], totalKm: 0)]);
    expect(todayIndex(plan, _at(9, 0)), 0);
    expect(todayIndex(plan, DateTime(2027, 1, 16, 23, 59)), 1);
    expect(todayIndex(plan, DateTime(2027, 1, 17)), isNull);
    expect(todayIndex(const Plan(days: [PlanDay(index: 0, stops: [], totalKm: 0)]), _at(9, 0)), isNull, reason: '날짜 없는 일정');
    const trip = Trip(id: 1, startDate: '2027-01-15', endDate: '2027-01-16');
    expect(tripEnded(trip, DateTime(2027, 1, 16, 23)), isFalse);
    expect(tripEnded(trip, DateTime(2027, 1, 17)), isTrue);
    expect(tripEnded(const Trip(id: 2), DateTime(2030)), isFalse);
  });

  test('다음 정류장: 머무를 시간 → 출발할 때 → 여유 → 지난 것 · 체크한 곳은 건너뜀 · 모두 체크하면 null', () {
    final here = nextStop(_day, const {}, _at(10, 30))!;
    expect((here.index, here.kind, here.text), (0, NextKind.here, '지금 머무를 시간이에요 · 11:00까지'));

    final go = nextStop(_day, const {1: 'visited'}, _at(11, 15))!;
    expect((go.index, go.kind), (1, NextKind.goNow));
    expect(go.text, '11:30 도착 · 지금 출발하면 돼요 · 대중교통 20분');

    final later = nextStop(_day, const {1: 'visited', 2: 'skipped'}, _at(13, 0))!;
    expect((later.index, later.kind), (2, NextKind.later));
    expect(later.text, '14:00 도착 · 13:45에 출발하면 돼요(45분 뒤) · 걸어서 15분');
    final early = nextStop(_day, const {}, _at(7, 0))!;
    expect(early.text, '10:00 도착 · 09:50에 출발하면 돼요(2시간 50분 뒤) · 걸어서 10분');

    final over = nextStop(_day, const {}, _at(18, 0))!;
    expect((over.index, over.kind, over.text), (0, NextKind.overdue, '10:00 예정이었어요 · 다녀왔으면 체크해 주세요'));

    expect(nextStop(_day, const {1: 'visited', 2: 'visited', 3: 'skipped'}, _at(12, 0)), isNull);
    expect(dayProgress(_day, const {1: 'visited', 3: 'skipped'}), (done: 2, total: 3));
  });

  test('길찾기: 서버 주소가 있으면 그것, 없으면 구글 지도 길찾기(이동 수단 맞춤)', () {
    expect(directionsTo(_stops[2]), 'https://maps.example/3');
    final u = Uri.parse(directionsTo(_stops[1]));
    expect(u.host, 'www.google.com');
    expect(u.queryParameters['destination'], '0.0,0.0');
    expect(u.queryParameters['travelmode'], 'transit');
    expect(Uri.parse(directionsTo(_stops[0])).queryParameters['travelmode'], 'walking');
  });

  test('다시 만날 시각 알림: 끝 시각 15분 전 · 지난 것은 뺌 · 글자 · 번호', () {
    const day = PlanDay(index: 0, date: '2027-01-15', stops: [], totalKm: 0, splits: [
      PlanSplit(splitId: 4, start: '13:00', end: '17:00', meetName: '츠타야', groups: []),
      PlanSplit(splitId: 5, start: '09:00', end: '10:00', meetName: '', groups: []),
    ]);
    final a = meetAlarmsFor(day, _at(12, 0));
    expect(a.map((x) => (x.splitId, x.at, x.meetAt, x.place)), [(4, _at(16, 45), '17:00', '츠타야')]);
    expect(meetAlarmsFor(day, _at(16, 45)), isEmpty, reason: '울릴 시각이 지났으면 걸지 않음');
    expect(meetAlarmText('17:00', '츠타야'), (title: '15분 뒤 다시 만나요', body: '17:00 츠타야에서 만나요'));
    expect(meetAlarmText('17:00', ''), (title: '15분 뒤 다시 만나요', body: '17:00에 다시 만나요'));
    expect(meetAlarmId(4), 700004);
  });

  test('공유 저장 딥링크: tripin://save?url=글 → /save?url=글(로그인 필요) · 글이 없으면 모르는 주소', () {
    final loc = deepLinkLocation(Uri.parse('tripin://save?url=${Uri.encodeQueryComponent('보세요 https://www.instagram.com/reel/ABC123/?igsh=x')}'));
    expect(Uri.parse(loc).path, '/save');
    expect(Uri.parse(loc).queryParameters['url'], '보세요 https://www.instagram.com/reel/ABC123/?igsh=x');
    expect(deepLinkNeedsLogin(loc), isTrue);
    expect(deepLinkLocation(Uri.parse('tripin://save')), kUnknownRoutePath);
    expect(deepLinkLocation(Uri.parse('tripin://save?url=%20')), kUnknownRoutePath);
  });

  test('기록 영상 모델과 글자', () {
    final r = RecapInfo.fromJson(const {'status': 'ready', 'clips': 5, 'minClips': 2, 'usedClips': 4, 'seconds': 12.0, 'videoUrl': '/api/trips/1/recap/video?v=a', 'stale': true});
    expect((r.ready, r.making, r.canMake, r.stale), (true, false, true, true));
    expect(recapDoneText(r), '4곳 · 12초 · 소리 없음');
    expect(recapPlanText(const RecapInfo(clips: 1)), '릴스 영상이 2개 이상 담기면 만들 수 있어요(지금 1개)');
    expect(recapPlanText(const RecapInfo(clips: 20)), '릴스 영상 12개로 만들어요 · 약 36초');
    expect(const RecapInfo(status: 'ready').ready, isFalse, reason: '주소가 없으면 다 된 게 아님');
    final s = SharedSaveResult.fromJson(const {'created': false, 'save': {'id': 9, 'title': '블루보틀', 'tripIds': [1]}});
    expect((s.created, s.saveId, s.title), (false, 9, '블루보틀'));
    expect(s.tripIds, [1]);
  });
}
