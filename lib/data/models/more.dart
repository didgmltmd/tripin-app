// 여행에 딸린 그 밖의 자료(캐시 키가 아니라 화면이 열릴 때 받는 것): 여행 취향 · 동행 조건 · 경비·정산·예산 · 묵을 동네 · 공휴일·혼잡 시기.
// 서버 응답에서 화면이 쓰는 값만 읽는다(디스크에 두지 않아 toJson이 없다).
import 'json.dart';

// ---------------------------------------------------------------------------
// 여행 취향(GET /me/prefs의 questions · GET·PUT /trips/:id/prefs/me)
// ---------------------------------------------------------------------------

class PrefOption {
  const PrefOption({required this.value, this.label = '', this.hint});

  factory PrefOption.fromJson(Json j) =>
      PrefOption(value: asString(j['value']), label: asString(j['label']), hint: asStringOrNull(j['hint']));

  final String value;
  final String label;
  final String? hint;
}

class PrefQuestion {
  const PrefQuestion({required this.id, this.title = '', this.options = const []});

  factory PrefQuestion.fromJson(Json j) => PrefQuestion(
        id: asString(j['id']),
        title: asString(j['title']),
        options: asModelList(j['options'], PrefOption.fromJson),
      );

  /// 'dayStart'|'walk'|'food'|…
  final String id;
  final String title;
  final List<PrefOption> options;
}

class TripPrefs {
  const TripPrefs({this.answers = const {}, this.source = 'default'});

  factory TripPrefs.fromJson(Json j) => TripPrefs(
        answers: {for (final e in asMap(j['answers']).entries) e.key: asStringOrNull(e.value)},
        source: asString(j['source'], 'default'),
      );

  /// 문항 id → 고른 값(안 골랐으면 null)
  final Map<String, String?> answers;

  /// 'trip'(이 여행에서 답함) | 'profile'(내 취향에서 옴) | 'default'
  final String source;
}

// ---------------------------------------------------------------------------
// 동행 조건(GET /trips/:id/conditions · PUT·DELETE …/conditions/me)
// ---------------------------------------------------------------------------

class MemberConditions {
  const MemberConditions({this.diet = const [], this.allergies = const [], this.walkLimitKm, this.esim = 'unknown', this.shareNames = false});

  factory MemberConditions.fromJson(Json j) => MemberConditions(
        diet: asStringList(j['diet']),
        allergies: asStringList(j['allergies']),
        walkLimitKm: asIntOrNull(j['walkLimitKm']),
        esim: asString(j['esim'], 'unknown'),
        shareNames: asBool(j['shareNames']),
      );

  final List<String> diet;
  final List<String> allergies;

  /// 하루에 걸을 수 있는 거리(km). 정하지 않았으면 null.
  final int? walkLimitKm;

  /// 'yes'|'no'|'unknown'
  final String esim;

  /// 내 답을 이름과 함께 멤버에게 보일지
  final bool shareNames;

  /// 민감한 값(식이·알레르기)이 있는지 — 있으면 저장에 동의가 필요하다
  bool get sensitive => diet.isNotEmpty || allergies.isNotEmpty;

  Json toBody({required bool consent}) => {
        'diet': diet,
        'allergies': allergies,
        'walkLimitKm': walkLimitKm,
        'esim': esim,
        'shareNames': shareNames,
        if (sensitive) 'consent': consent,
      };
}

class ConditionsView {
  const ConditionsView({this.mine, this.members = 0, this.answered = 0, this.diet = const {}, this.allergyPeople = 0, this.walkLimitKm, this.esimNo = 0});

  factory ConditionsView.fromJson(Json j) {
    final s = asMap(j['summary']);
    final m = asMapOrNull(j['mine']);
    return ConditionsView(
      mine: m == null ? null : MemberConditions.fromJson(m),
      members: asInt(s['members']),
      answered: asInt(s['answered']),
      diet: {for (final e in asMap(s['diet']).entries) e.key: asInt(e.value)},
      allergyPeople: asInt(s['allergyPeople']),
      walkLimitKm: asIntOrNull(s['walkLimitKm']),
      esimNo: asInt(s['esimNo']),
    );
  }

  final MemberConditions? mine;
  final int members;
  final int answered;

  /// 식이 종류 → 그렇게 답한 사람 수
  final Map<String, int> diet;
  final int allergyPeople;

  /// 답한 사람 중 가장 짧은 걷기 한계
  final int? walkLimitKm;
  final int esimNo;
}

// ---------------------------------------------------------------------------
// 경비·정산·예산
// ---------------------------------------------------------------------------

class Expense {
  const Expense({
    required this.id,
    this.payerId,
    this.payerName = '',
    this.amount = 0,
    this.currency = 'KRW',
    this.amountKrw = 0,
    this.category = 'etc',
    this.memo,
    this.spentOn = '',
    this.canEdit = false,
  });

  factory Expense.fromJson(Json j) => Expense(
        id: reqInt(j, 'id'),
        payerId: asIntOrNull(j['payerId']),
        payerName: asString(j['payerName']),
        amount: asDouble(j['amount']),
        currency: asString(j['currency'], 'KRW'),
        amountKrw: asInt(j['amountKrw']),
        category: asString(j['category'], 'etc'),
        memo: asStringOrNull(j['memo']),
        spentOn: asString(j['spentOn']),
        canEdit: asBool(j['canEdit']),
      );

  final int id;
  final int? payerId;
  final String payerName;

  /// 그 통화의 보통 단위
  final double amount;
  final String currency;
  final int amountKrw;

  /// 'food'|'transport'|'stay'|'shopping'|'sight'|'etc'
  final String category;
  final String? memo;

  /// 'YYYY-MM-DD'
  final String spentOn;
  final bool canEdit;
}

class ExpenseList {
  const ExpenseList({this.expenses = const [], this.totalKrw = 0});

  factory ExpenseList.fromJson(Json j) => ExpenseList(
        expenses: asModelList(j['expenses'], Expense.fromJson),
        totalKrw: asInt(asMap(j['totals'])['krw']),
      );

  final List<Expense> expenses;
  final int totalKrw;
}

/// POST /trips/:id/expenses 본문(나눔은 보내지 않는다 = 지금 멤버 모두 똑같이)
class ExpenseInput {
  const ExpenseInput({required this.amount, required this.currency, this.payerId, this.category = 'etc', this.memo, this.spentOn});

  final num amount;
  final String currency;
  final int? payerId;
  final String category;
  final String? memo;
  final String? spentOn;

  Json toJson() => {
        'amount': amount,
        'currency': currency,
        'payerId': ?payerId,
        'category': category,
        'memo': memo,
        'spentOn': ?spentOn,
      };
}

class Transfer {
  const Transfer({this.fromUserId, this.fromName = '', this.toUserId, this.toName = '', this.amount = 0});

  factory Transfer.fromJson(Json j) => Transfer(
        fromUserId: asIntOrNull(j['fromUserId']),
        fromName: asString(j['fromName']),
        toUserId: asIntOrNull(j['toUserId']),
        toName: asString(j['toName']),
        amount: asInt(j['amount']),
      );

  final int? fromUserId;
  final String fromName;
  final int? toUserId;
  final String toName;

  /// 원
  final int amount;
}

class Settlement {
  const Settlement({this.transfers = const [], this.settled = false});

  factory Settlement.fromJson(Json j) =>
      Settlement(transfers: asModelList(j['transfers'], Transfer.fromJson), settled: asBool(j['settled']));

  /// 보내야 할 돈(가장 적은 송금 쌍)
  final List<Transfer> transfers;
  final bool settled;
}

class BudgetItem {
  const BudgetItem({this.label = '', this.amountKrw, this.basis = '', this.inTotal = true});

  factory BudgetItem.fromJson(Json j) => BudgetItem(
        label: asString(j['label']),
        amountKrw: asIntOrNull(j['amountKrw']),
        basis: asString(j['basis']),
        inTotal: asBool(j['inTotal'], true),
      );

  final String label;
  final int? amountKrw;

  /// 계산 근거(예: '1일 1만엔 × 4일')
  final String basis;
  final bool inTotal;
}

class Budget {
  const Budget({this.days, this.members = 1, this.items = const [], this.totalKrw, this.spentTotalKrw = 0, this.spentPerPersonKrw = 0});

  factory Budget.fromJson(Json j) {
    final p = asMap(j['perPerson']);
    final s = asMap(j['spent']);
    return Budget(
      days: asIntOrNull(j['days']),
      members: asInt(j['members'], 1),
      items: asModelList(p['items'], BudgetItem.fromJson),
      totalKrw: asIntOrNull(p['totalKrw']),
      spentTotalKrw: asInt(s['totalKrw']),
      spentPerPersonKrw: asInt(s['perPersonKrw']),
    );
  }

  final int? days;
  final int members;
  final List<BudgetItem> items;

  /// 1인 예상 합계(원). 알 수 없으면 null.
  final int? totalKrw;
  final int spentTotalKrw;
  final int spentPerPersonKrw;
}

// ---------------------------------------------------------------------------
// 묵을 동네(GET /trips/:id/stay-areas)
// ---------------------------------------------------------------------------

class StayLink {
  const StayLink({this.label = '', this.url = '', this.sponsored = false});

  factory StayLink.fromJson(Json j) =>
      StayLink(label: asString(j['label']), url: asString(j['url']), sponsored: asBool(j['sponsored']));

  final String label;
  final String url;

  /// 제휴(광고) 링크인지
  final bool sponsored;
}

class StayArea {
  const StayArea({required this.key, this.name = '', this.nameLocal = '', this.avgMin = 0, this.count = 0, this.total = 0, this.reason = '', this.links = const []});

  factory StayArea.fromJson(Json j) {
    final w = asMap(j['within30']);
    return StayArea(
      key: asString(j['key']),
      name: asString(j['name']),
      nameLocal: asString(j['nameLocal']),
      avgMin: asInt(j['avgMin']),
      count: asInt(w['count']),
      total: asInt(w['total']),
      reason: asString(j['reason']),
      links: asModelList(j['links'], StayLink.fromJson),
    );
  }

  final String key;
  final String name;
  final String nameLocal;

  /// 담은 장소까지 평균 이동 분
  final int avgMin;

  /// 30분 안에 닿는 곳 수 / 센 곳 수
  final int count;
  final int total;
  final String reason;
  final List<StayLink> links;
}

class StayAreas {
  const StayAreas({this.status = 'ok', this.need, this.areas = const [], this.cityLinks = const [], this.disclosure});

  factory StayAreas.fromJson(Json j) => StayAreas(
        status: asString(j['status'], 'ok'),
        need: asIntOrNull(j['need']),
        areas: asModelList(j['areas'], StayArea.fromJson),
        cityLinks: asModelList(j['cityLinks'], StayLink.fromJson),
        disclosure: asStringOrNull(j['disclosure']),
      );

  /// 'ok'|'not_enough'(위치를 아는 장소가 모자람)|'unsupported_city'
  final String status;
  final int? need;
  final List<StayArea> areas;
  final List<StayLink> cityLinks;

  /// 제휴 링크가 있으면 서버가 주는 고지 문구
  final String? disclosure;
}

// ---------------------------------------------------------------------------
// 공휴일·혼잡 시기(GET /calendar)
// ---------------------------------------------------------------------------

class Holiday {
  const Holiday({this.date = '', this.country = '', this.nameKo = ''});

  factory Holiday.fromJson(Json j) =>
      Holiday(date: asString(j['date']), country: asString(j['country']), nameKo: asString(j['nameKo']));

  final String date;

  /// 'JP'|'KR'
  final String country;
  final String nameKo;
}

class CrowdPeriod {
  const CrowdPeriod({this.country = '', this.nameKo = '', this.from = '', this.to = ''});

  factory CrowdPeriod.fromJson(Json j) => CrowdPeriod(
        country: asString(j['country']),
        nameKo: asString(j['nameKo']),
        from: asString(j['from']),
        to: asString(j['to']),
      );

  final String country;
  final String nameKo;
  final String from;
  final String to;
}

class CalendarInfo {
  const CalendarInfo({this.holidays = const [], this.periods = const []});

  factory CalendarInfo.fromJson(Json j) => CalendarInfo(
        holidays: asModelList(j['holidays'], Holiday.fromJson),
        periods: asModelList(j['periods'], CrowdPeriod.fromJson),
      );

  final List<Holiday> holidays;
  final List<CrowdPeriod> periods;
}
