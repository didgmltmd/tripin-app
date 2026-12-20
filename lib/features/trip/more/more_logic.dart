// 여행 고치기·취향·동행 조건·경비·묵을 동네·달력 화면의 글자와 판단(위젯 없음 — test/unit/more_logic_test.dart).
import '../../../data/models/models.dart';
import '../../../util/format.dart' show fmtDate;

// ---------------------------------------------------------------------------
// 돈
// ---------------------------------------------------------------------------

String _group(String digits) {
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(',');
    b.write(digits[i]);
  }
  return b.toString();
}

/// 12345 → '12,345원'
String won(int n) => '${n < 0 ? '-' : ''}${_group(n.abs().toString())}원';

/// 소수 자리가 없는 통화(그 밖은 2자리)
const kZeroDecimal = {'KRW', 'JPY', 'VND'};

/// 통화 기호(없으면 코드)
const _symbol = {'KRW': '₩', 'JPY': '¥', 'USD': r'$', 'EUR': '€', 'CNY': '¥', 'TWD': 'NT\$', 'HKD': 'HK\$', 'THB': '฿', 'SGD': 'S\$', 'PHP': '₱', 'VND': '₫'};

/// 1200 JPY → '¥1,200', 12.5 USD → '$12.50'
String money(num amount, String currency) {
  final zero = kZeroDecimal.contains(currency);
  final fixed = amount.abs().toStringAsFixed(zero ? 0 : 2);
  final parts = fixed.split('.');
  final body = parts.length == 2 ? '${_group(parts[0])}.${parts[1]}' : _group(parts[0]);
  return '${amount < 0 ? '-' : ''}${_symbol[currency] ?? '$currency '}$body';
}

/// 입력 글자 → 금액. 쉼표·공백을 빼고, 0보다 크고, 통화 자리수(0 또는 2)를 넘지 않아야 한다. 아니면 null.
num? parseAmount(String s, String currency) {
  final t = s.replaceAll(RegExp(r'[,\s]'), '');
  if (t.isEmpty) return null;
  final zero = kZeroDecimal.contains(currency);
  final ok = zero ? RegExp(r'^\d+$') : RegExp(r'^\d+(\.\d{1,2})?$');
  if (!ok.hasMatch(t)) return null;
  final v = num.parse(t);
  return v > 0 ? v : null;
}

/// 지출을 넣을 수 있는 통화: 여행지 통화(있으면) → 원
List<String> expenseCurrencies(Trip trip) => [
      if (trip.currency != null && trip.currency != 'KRW') trip.currency!,
      'KRW',
    ];

const kExpenseCategories = ['food', 'transport', 'stay', 'shopping', 'sight', 'etc'];

String expenseCategoryLabel(String c) => switch (c) {
      'food' => '식비',
      'transport' => '교통',
      'stay' => '숙소',
      'shopping' => '쇼핑',
      'sight' => '관광',
      _ => '기타',
    };

/// 지출 줄 제목: 메모 → 분류
String expenseTitle(Expense e) => (e.memo ?? '').trim().isEmpty ? expenseCategoryLabel(e.category) : e.memo!.trim();

/// 지출 줄 보조: '지우 냄 · 1월 15일 (금)'
String expenseMeta(Expense e) => [if (e.payerName.isNotEmpty) '${e.payerName} 냄', if (e.spentOn.isNotEmpty) fmtDate(e.spentOn)].join(' · ');

/// 송금 줄: '민준 → 지우'
String transferLine(Transfer t) => '${t.fromName} → ${t.toName}';

// ---------------------------------------------------------------------------
// 동행 조건
// ---------------------------------------------------------------------------

const kDietOptions = ['vegetarian', 'vegan', 'no_pork', 'no_beef', 'halal', 'no_alcohol'];
const kAllergyOptions = ['shrimp', 'crab', 'wheat', 'buckwheat', 'egg', 'milk', 'peanut', 'walnut', 'other'];
const kWalkOptions = [3, 5, 8, 12];
const kEsimOptions = ['yes', 'no', 'unknown'];

String dietLabel(String v) => switch (v) {
      'vegetarian' => '채식',
      'vegan' => '비건',
      'no_pork' => '돼지고기 안 먹어요',
      'no_beef' => '소고기 안 먹어요',
      'halal' => '할랄',
      'no_alcohol' => '술 안 마셔요',
      _ => v,
    };

String allergyLabel(String v) => switch (v) {
      'shrimp' => '새우',
      'crab' => '게',
      'wheat' => '밀',
      'buckwheat' => '메밀',
      'egg' => '달걀',
      'milk' => '우유',
      'peanut' => '땅콩',
      'walnut' => '호두',
      _ => '그 밖',
    };

String esimLabel(String v) => switch (v) {
      'yes' => '준비했어요',
      'no' => '아직 없어요',
      _ => '모르겠어요',
    };

/// 묶음 요약 한 줄: '3명 중 2명이 답했어요 · 하루 5km까지 · 알레르기 1명'. 아무도 안 답했으면 null.
String? conditionsSummary(ConditionsView v) {
  if (v.answered == 0) return null;
  final diet = v.diet.values.fold<int>(0, (a, b) => a + b);
  return [
    '${v.members}명 중 ${v.answered}명이 답했어요',
    if (v.walkLimitKm != null) '하루 ${v.walkLimitKm}km까지',
    if (diet > 0) '가리는 음식 $diet건',
    if (v.allergyPeople > 0) '알레르기 ${v.allergyPeople}명',
    if (v.esimNo > 0) '데이터 없음 ${v.esimNo}명',
  ].join(' · ');
}

// ---------------------------------------------------------------------------
// 여행 고치기
// ---------------------------------------------------------------------------

const kPaceOptions = ['relaxed', 'normal', 'packed'];

/// 바꾼 값만 담은 PATCH 본문(바뀐 것이 없으면 빈 맵)
Map<String, Object?> tripChanges(Trip before, {required String title, required String? startDate, required String? endDate, required String? pace}) {
  final out = <String, Object?>{};
  final t = title.trim();
  if (t.isNotEmpty && t != before.title) out['title'] = t;
  if (startDate != before.startDate) out['startDate'] = startDate;
  if (endDate != before.endDate) out['endDate'] = endDate;
  if (pace != before.pace) out['pace'] = pace;
  return out;
}

// ---------------------------------------------------------------------------
// 공휴일·혼잡 시기
// ---------------------------------------------------------------------------

bool _within(String day, String from, String to) => day.compareTo(from) >= 0 && day.compareTo(to) <= 0;

/// 그날 알아 둘 것 한 줄: 현지(일본) 공휴일·혼잡 시기는 날마다, 한국 연휴는 가는 날·오는 날만(공항이 붐빔). 없으면 null.
String? dayCalendarNote(String? day, CalendarInfo cal, {required bool edge}) {
  if (day == null) return null;
  final out = <String>[];
  for (final h in cal.holidays) {
    if (h.date != day) continue;
    if (h.country == 'JP') out.add('일본 공휴일 ${h.nameKo}');
    if (h.country == 'KR' && edge) out.add('한국 ${h.nameKo}');
  }
  for (final p in cal.periods) {
    if (!_within(day, p.from, p.to)) continue;
    if (p.country == 'JP') out.add('${p.nameKo} · 붐벼요');
    if (p.country == 'KR' && edge) out.add('${p.nameKo} · 공항이 붐벼요');
  }
  return out.isEmpty ? null : out.toSet().join(' · ');
}

/// 여행 날짜 중 한 날이라도 알아 둘 것이 있는지(있으면 일정 탭이 날마다 같은 높이의 줄을 둔다)
bool planHasCalendar(Plan plan, CalendarInfo cal) {
  final n = plan.days.length;
  for (var i = 0; i < n; i++) {
    if (dayCalendarNote(plan.days[i].date, cal, edge: i == 0 || i == n - 1) != null) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// 묵을 동네
// ---------------------------------------------------------------------------

/// 동네 줄 보조: '평균 18분 · 9/11곳이 30분 안'
String stayAreaMeta(StayArea a) => '평균 ${a.avgMin}분 · ${a.count}/${a.total}곳이 30분 안';

/// 추천을 못 할 때 문구
String stayAreasEmpty(StayAreas s) => switch (s.status) {
      'not_enough' => '위치를 아는 장소가 ${s.need ?? 3}곳 이상 담기면 동네를 골라 드려요',
      'unsupported_city' => '이 도시는 아직 동네를 골라 드리지 못해요',
      _ => '추천할 동네가 없어요',
    };
