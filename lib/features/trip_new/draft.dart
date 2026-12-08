// F1 새 여행 초안(명세 §5.7·§7 F1, 웹 screens/trip-new/steps.tsx의 Draft 규칙 그대로).
// 다른 도시 칸 글자와 타일 선택을 따로 둔다(타일을 고르면 칸을 비우고, 칸에 쓰면 타일 선택이 풀림).
// 이름 칸을 손대기 전에는 '{도시} {월}월 여행'(날짜 없으면 '{도시} 여행')을 따라간다.
import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';
import '../../util/format.dart';

/// 단계 수
const int kNewTripSteps = 4;

/// 단계 제목(웹 StepTitle)
const List<String> kStepTitles = ['어디로 떠나세요?', '언제 가세요?', '어떻게 다닐까요?', '여행 이름을 정해 주세요'];

/// 루트 진행 정류장 이름(웹 STEP_NAMES)
const List<String> kStepNames = ['도시', '날짜', '속도', '이름'];

/// 도시 타일 6(웹 CITIES)
const List<String> kCities = ['도쿄', '오사카', '교토', '후쿠오카', '삿포로', '오키나와'];

/// 속도(웹 PACES)
const List<String> kPaces = ['relaxed', 'normal', 'packed'];

/// 관심사 칩 8(웹 TASTES)
const List<String> kTastes = ['맛집', '카페', '쇼핑', '관광', '온천', '술집', '사진', '로컬'];

/// 식비 칩 4(웹 BUDGETS)
const List<String> kBudgets = ['1일 5천엔 이하', '1일 1만엔', '1일 2만엔', '상관없어요'];

@immutable
class Draft {
  const Draft({
    this.cityTile,
    this.cityText = '',
    this.startDate,
    this.endDate,
    this.pace = 'normal',
    this.lodging = '',
    this.title = '',
    this.titleTouched = false,
    this.tastes = const [],
    this.budget = '',
  });

  final String? cityTile;
  final String cityText;

  /// 'YYYY-MM-DD'
  final String? startDate;
  final String? endDate;
  final String pace;
  final String lodging;
  final String title;
  final bool titleTouched;
  final List<String> tastes;
  final String budget;

  static const _keep = Object();

  Draft copyWith({
    Object? cityTile = _keep,
    String? cityText,
    Object? startDate = _keep,
    Object? endDate = _keep,
    String? pace,
    String? lodging,
    String? title,
    bool? titleTouched,
    List<String>? tastes,
    String? budget,
  }) =>
      Draft(
        cityTile: identical(cityTile, _keep) ? this.cityTile : cityTile as String?,
        cityText: cityText ?? this.cityText,
        startDate: identical(startDate, _keep) ? this.startDate : startDate as String?,
        endDate: identical(endDate, _keep) ? this.endDate : endDate as String?,
        pace: pace ?? this.pace,
        lodging: lodging ?? this.lodging,
        title: title ?? this.title,
        titleTouched: titleTouched ?? this.titleTouched,
        tastes: tastes ?? this.tastes,
        budget: budget ?? this.budget,
      );

  /// 고른 도시(타일 또는 직접 입력, 앞뒤 빈칸 없이)
  String get city => cityTile ?? cityText.trim();

  /// 날짜: 둘 다 없음 또는 둘 다 있고 순서가 맞음 — [다음]이 켜지는 조건(가는 날만 있으면 '오는 날을 골라 주세요')
  bool get datesOk => (startDate == null && endDate == null) || (startDate != null && endDate != null && endDate!.compareTo(startDate!) >= 0);

  /// 미리 채우는 이름: '{도시} {월}월 여행', 날짜가 없으면 '{도시} 여행'(웹 defaultTitle)
  String get defaultTitle {
    final c = city;
    if (c.isEmpty) return '';
    final m = RegExp(r'^\d{4}-(\d{2})-').firstMatch(startDate ?? '');
    return m != null ? '$c ${int.parse(m[1]!)}월 여행' : '$c 여행';
  }

  /// 이름 칸에 보일 값(손대기 전에는 미리 채운 이름)
  String get shownTitle => titleTouched ? title : defaultTitle;

  /// 티켓·완료에 쓸 이름(비면 '새 여행')
  String get ticketTitle {
    final t = shownTitle.trim();
    return t.isEmpty ? '새 여행' : t;
  }

  /// 무엇이든 골랐거나 입력했는지(닫을 때 '그만둘까요?'를 물음)
  bool get dirty =>
      city.isNotEmpty ||
      cityText.isNotEmpty ||
      startDate != null ||
      endDate != null ||
      pace != 'normal' ||
      lodging.trim().isNotEmpty ||
      titleTouched ||
      tastes.isNotEmpty ||
      budget.isNotEmpty;

  /// 만들기 요청 몸통
  TripDraft toTripDraft() => TripDraft(
        city: city,
        title: shownTitle.trim(),
        startDate: startDate,
        endDate: endDate,
        pace: pace,
        lodging: lodging.trim().isEmpty ? null : lodging.trim(),
        tastes: tastes,
        budget: budget.isEmpty ? null : budget,
      );

  /// 만들기 결과 여행(완료 화면·티켓에 넘김)
  Trip toTrip(int id, {int placeCount = 0}) => Trip(
        id: id,
        title: shownTitle.trim(),
        city: city,
        startDate: startDate,
        endDate: endDate,
        pace: pace,
        tastes: tastes,
        budget: budget.isEmpty ? null : budget,
        lodging: lodging.trim().isEmpty ? null : lodging.trim(),
        memberCount: 1,
        placeCount: placeCount,
        isOwner: true,
      );
}

/// 티켓 발 줄: '적당히 · 하루 4곳' + 숙소가 있으면 ' · {숙소}'(웹 previewFoot)
String previewFoot(String? pace, String? lodging) {
  final p = paceInfo(pace);
  final stay = (lodging ?? '').trim();
  return '${p.label} · 하루 ${p.perDay}곳${stay.isEmpty ? '' : ' · $stay'}';
}

/// 날짜 요약 줄(18 고정): '3박 4일' / '가는 날을 골라 주세요' / '오는 날을 골라 주세요'
String datesSummary(String? start, String? end) {
  if (start == null) return '가는 날을 골라 주세요';
  if (end == null) return '오는 날을 골라 주세요';
  return nightsDays(start, end) ?? '오는 날을 골라 주세요';
}

/// 'YYYY-MM-DD'
String isoDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 'YYYY.MM.DD'(도장 날짜)
String stampDay(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

/// 달력 누름 규칙: 첫 누름 = 가는 날, 둘째(같거나 뒤) = 오는 날, 가는 날보다 앞 = 새 가는 날(오는 날 비움), 둘 다 있을 때 누르면 새 가는 날.
({String? start, String? end}) pickDay(String? start, String? end, String day) {
  if (start == null || end != null) return (start: day, end: null);
  if (day.compareTo(start) < 0) return (start: day, end: null);
  return (start: start, end: day);
}
