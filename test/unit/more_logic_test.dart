// 여행 고치기·취향·동행 조건·경비·묵을 동네·달력의 글자와 판단(lib/features/trip/more/more_logic.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/features/trip/more/more_logic.dart';

void main() {
  test('돈 글자: 원·통화 기호·자리수', () {
    expect(won(0), '0원');
    expect(won(1234567), '1,234,567원');
    expect(won(-9800), '-9,800원');
    expect(money(1200, 'JPY'), '¥1,200');
    expect(money(12.5, 'USD'), r'$12.50');
    expect(money(45000, 'KRW'), '₩45,000');
    expect(money(3, 'XYZ'), 'XYZ 3.00');
  });

  test('금액 입력: 쉼표·공백 허용 · 0 이하·자리수 넘침·글자는 null', () {
    expect(parseAmount('12,000', 'KRW'), 12000);
    expect(parseAmount(' 1 200 ', 'JPY'), 1200);
    expect(parseAmount('12.5', 'USD'), 12.5);
    expect(parseAmount('12.505', 'USD'), isNull);
    expect(parseAmount('12.5', 'JPY'), isNull, reason: '엔은 소수가 없다');
    expect(parseAmount('0', 'KRW'), isNull);
    expect(parseAmount('', 'KRW'), isNull);
    expect(parseAmount('만원', 'KRW'), isNull);
  });

  test('통화 고르기: 여행지 통화 → 원(원 여행이면 원만)', () {
    expect(expenseCurrencies(const Trip(id: 1, currency: 'JPY')), ['JPY', 'KRW']);
    expect(expenseCurrencies(const Trip(id: 1, currency: 'KRW')), ['KRW']);
    expect(expenseCurrencies(const Trip(id: 1)), ['KRW']);
  });

  test('지출 줄: 메모 → 분류 · 낸 사람과 날짜 · 송금 줄', () {
    const e = Expense(id: 1, payerName: '지우', category: 'food', spentOn: '2027-01-15');
    expect(expenseTitle(e), '식비');
    expect(expenseTitle(const Expense(id: 2, memo: ' 이치란 ', category: 'food')), '이치란');
    expect(expenseMeta(e), '지우 냄 · 1월 15일 (금)');
    expect(transferLine(const Transfer(fromName: '민준', toName: '지우', amount: 100)), '민준 → 지우');
    for (final c in kExpenseCategories) {
      expect(expenseCategoryLabel(c), isNotEmpty);
    }
  });

  test('동행 조건: 요약 한 줄 · 민감한 값이면 동의가 필요 · 본문', () {
    expect(conditionsSummary(const ConditionsView(members: 3)), isNull);
    expect(
      conditionsSummary(const ConditionsView(members: 3, answered: 2, walkLimitKm: 5, diet: {'no_pork': 1}, allergyPeople: 1)),
      '3명 중 2명이 답했어요 · 하루 5km까지 · 가리는 음식 1건 · 알레르기 1명',
    );
    const plain = MemberConditions(walkLimitKm: 8, esim: 'no');
    expect(plain.sensitive, isFalse);
    expect(plain.toBody(consent: false), {'diet': [], 'allergies': [], 'walkLimitKm': 8, 'esim': 'no', 'shareNames': false});
    const s = MemberConditions(allergies: ['shrimp']);
    expect(s.sensitive, isTrue);
    expect(s.toBody(consent: true)['consent'], isTrue);
    for (final d in kDietOptions) {
      expect(dietLabel(d), isNot(d));
    }
    for (final a in kAllergyOptions) {
      expect(allergyLabel(a), isNotEmpty);
    }
  });

  test('여행 고치기: 바뀐 값만 · 빈 이름은 보내지 않음 · 날짜 지우기는 null', () {
    const t = Trip(id: 1, title: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal');
    expect(tripChanges(t, title: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal'), isEmpty);
    expect(tripChanges(t, title: ' 도쿄 먹방 ', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'packed'), {'title': '도쿄 먹방', 'pace': 'packed'});
    expect(tripChanges(t, title: '  ', startDate: null, endDate: null, pace: 'normal'), {'startDate': null, 'endDate': null});
  });

  test('공휴일·혼잡: 일본은 날마다, 한국은 가는 날·오는 날만 · 같은 글자는 한 번', () {
    const cal = CalendarInfo(
      holidays: [
        Holiday(date: '2027-05-03', country: 'JP', nameKo: '헌법기념일'),
        Holiday(date: '2027-05-05', country: 'KR', nameKo: '어린이날'),
      ],
      periods: [
        CrowdPeriod(country: 'JP', nameKo: '골든위크', from: '2027-04-29', to: '2027-05-05'),
        CrowdPeriod(country: 'KR', nameKo: '연휴', from: '2027-05-03', to: '2027-05-05'),
      ],
    );
    expect(dayCalendarNote('2027-05-03', cal, edge: false), '일본 공휴일 헌법기념일 · 골든위크 · 붐벼요');
    expect(dayCalendarNote('2027-05-05', cal, edge: false), '골든위크 · 붐벼요');
    expect(dayCalendarNote('2027-05-05', cal, edge: true), '한국 어린이날 · 골든위크 · 붐벼요 · 연휴 · 공항이 붐벼요');
    expect(dayCalendarNote('2027-05-10', cal, edge: true), isNull);
    expect(dayCalendarNote(null, cal, edge: true), isNull);
    expect(planHasCalendar(const Plan(days: [PlanDay(index: 0, date: '2027-05-08')]), cal), isFalse);
    expect(planHasCalendar(const Plan(days: [PlanDay(index: 0, date: '2027-05-01'), PlanDay(index: 1, date: '2027-05-02')]), cal), isTrue);
  });

  test('묵을 동네: 보조 줄 · 추천을 못 할 때 문구', () {
    expect(stayAreaMeta(const StayArea(key: 'a', avgMin: 18, count: 7, total: 8)), '평균 18분 · 7/8곳이 30분 안');
    expect(stayAreasEmpty(const StayAreas(status: 'not_enough', need: 3)), '위치를 아는 장소가 3곳 이상 담기면 동네를 골라 드려요');
    expect(stayAreasEmpty(const StayAreas(status: 'unsupported_city')), '이 도시는 아직 동네를 골라 드리지 못해요');
  });

  test('모델 읽기: 경비·정산·예산·동네·조건', () {
    final list = ExpenseList.fromJson({
      'expenses': [
        {'id': 3, 'payerId': 1, 'payerName': '지우', 'amount': 1200, 'currency': 'JPY', 'amountKrw': 10920, 'category': 'food', 'memo': null, 'spentOn': '2027-01-15', 'canEdit': true},
      ],
      'totals': {'krw': 10920},
    });
    expect(list.totalKrw, 10920);
    expect(list.expenses.single.amount, 1200);
    final st = Settlement.fromJson({'transfers': [{'fromUserId': 2, 'fromName': '민준', 'toUserId': 1, 'toName': '지우', 'amount': 3640}], 'settled': false});
    expect(st.transfers.single.amount, 3640);
    final b = Budget.fromJson({'days': 4, 'members': 3, 'perPerson': {'items': [{'label': '식비', 'amountKrw': null, 'basis': 'x', 'inTotal': false}], 'totalKrw': null}, 'spent': {'totalKrw': 0, 'perPersonKrw': 0}});
    expect(b.totalKrw, isNull);
    expect(b.items.single.amountKrw, isNull);
    final c = ConditionsView.fromJson({'mine': null, 'summary': {'members': 3, 'answered': 0, 'diet': {}}});
    expect(c.mine, isNull);
    expect(const ExpenseInput(amount: 1200, currency: 'JPY', category: 'food').toJson(), {'amount': 1200, 'currency': 'JPY', 'category': 'food', 'memo': null});
  });
}
