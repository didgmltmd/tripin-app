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

// ---------------------------------------------------------------------------
// 따로 다니는 시간(GET·POST /trips/:id/splits · PATCH·DELETE …/splits/:sid)
// ---------------------------------------------------------------------------

class SplitMeet {
  const SplitMeet({this.name = '', this.lat = 0, this.lng = 0, this.tripPlaceId});

  factory SplitMeet.fromJson(Json j) => SplitMeet(
        name: asString(j['name']),
        lat: asDouble(j['lat']),
        lng: asDouble(j['lng']),
        tripPlaceId: asIntOrNull(j['tripPlaceId']),
      );

  final String name;
  final double lat;
  final double lng;

  /// 여행 장소에서 고른 만날 곳이면 그 tripPlaceId
  final int? tripPlaceId;

  /// 보낼 때: 여행 장소면 그 번호만, 아니면 이름·좌표
  Json toBody() => tripPlaceId != null ? {'tripPlaceId': tripPlaceId} : {'name': name, 'lat': lat, 'lng': lng};
}

class SplitGroup {
  const SplitGroup({required this.no, this.members = const []});

  factory SplitGroup.fromJson(Json j) => SplitGroup(
        no: asInt(j['no']),
        members: [for (final m in asModelList(j['members'], (x) => (id: asInt(x['id']), nickname: asString(x['nickname'])))) m],
      );

  final int no;
  final List<({int id, String nickname})> members;
}

class TripSplit {
  const TripSplit({required this.id, this.date = '', this.start = '', this.end = '', this.meet = const SplitMeet(), this.groups = const [], this.stale = false, this.staleReason});

  factory TripSplit.fromJson(Json j) => TripSplit(
        id: reqInt(j, 'id'),
        date: asString(j['date']),
        start: asString(j['start']),
        end: asString(j['end']),
        meet: SplitMeet.fromJson(asMap(j['meet'])),
        groups: asModelList(j['groups'], SplitGroup.fromJson),
        stale: asBool(j['stale']),
        staleReason: asStringOrNull(j['staleReason']),
      );

  final int id;

  /// 'YYYY-MM-DD'
  final String date;

  /// 'HH:mm'
  final String start;
  final String end;
  final SplitMeet meet;
  final List<SplitGroup> groups;

  /// 날짜·멤버·항공편이 바뀌어 일정에 쓰지 못하는 블록
  final bool stale;
  final String? staleReason;
}

class SplitSuggestion {
  const SplitSuggestion({this.kind = '', this.date = '', this.start = '', this.end = '', this.groups = const [], this.meet = const SplitMeet(), this.reasonText = ''});

  factory SplitSuggestion.fromJson(Json j) => SplitSuggestion(
        kind: asString(j['kind']),
        date: asString(j['date']),
        start: asString(j['start']),
        end: asString(j['end']),
        groups: [
          for (final g in (j['groups'] is List ? j['groups']! as List : const []))
            if (g is List) [for (final x in g) if (x is num) x.toInt()],
        ],
        meet: SplitMeet.fromJson(asMap(j['meet'])),
        reasonText: asString(j['reasonText']),
      );

  /// 'early_arrival'|'late_departure'
  final String kind;
  final String date;
  final String start;
  final String end;

  /// 묶음별 멤버 id
  final List<List<int>> groups;
  final SplitMeet meet;
  final String reasonText;
}

class SplitsView {
  const SplitsView({this.splits = const [], this.suggestions = const []});

  factory SplitsView.fromJson(Json j) => SplitsView(
        splits: asModelList(j['splits'], TripSplit.fromJson),
        suggestions: asModelList(j['suggestions'], SplitSuggestion.fromJson),
      );

  final List<TripSplit> splits;
  final List<SplitSuggestion> suggestions;
}

/// POST /trips/:id/splits 본문
class SplitInput {
  const SplitInput({required this.date, required this.start, required this.end, required this.meet, required this.groups, this.source = 'user'});

  final String date;
  final String start;
  final String end;
  final SplitMeet meet;
  final List<List<int>> groups;

  /// 'user'|'suggested'
  final String source;

  Json toJson() => {'date': date, 'start': start, 'end': end, 'meet': meet.toBody(), 'groups': groups, 'source': source};
}

// ---------------------------------------------------------------------------
// 동선 공유(GET·POST /trips/:id/share · PUT …/share/consent · /routes/:slug · /trips/:id/route-suggestions)
// ---------------------------------------------------------------------------

class RouteShare {
  const RouteShare({required this.slug, this.url = '', this.visibility = 'link', this.wantsPublic = false, this.pending = 0, this.agreed = 0, this.declined = 0, this.myConsent, this.cloneCount});

  factory RouteShare.fromJson(Json j) {
    final c = asMap(j['consents']);
    return RouteShare(
      slug: asString(j['slug']),
      url: asString(j['url']),
      visibility: asString(j['visibility'], 'link'),
      wantsPublic: asBool(j['wantsPublic']),
      pending: asInt(c['pending']),
      agreed: asInt(c['agreed']),
      declined: asInt(c['declined']),
      myConsent: asStringOrNull(j['myConsent']),
      cloneCount: asIntOrNull(j['cloneCount']),
    );
  }

  final String slug;
  final String url;

  /// 'link'(링크를 받은 사람만) | 'public'(찾아보기·추천에도)
  final String visibility;

  /// 방장이 공개를 바랐는지(멤버가 모두 동의하면 public이 된다)
  final bool wantsPublic;
  final int pending;
  final int agreed;
  final int declined;

  /// 내 동의('pending'|'agree'|'decline', 방장·해당 없음은 null)
  final String? myConsent;

  /// 가져간 사람 수(5명 미만이면 null)
  final int? cloneCount;

  bool get isPublic => visibility == 'public';
}

class SharedStop {
  const SharedStop({this.name = '', this.nameLocal, this.category = 'other', this.area, this.stayMin = 0, this.travelMin, this.mode, this.reelUrl});

  factory SharedStop.fromJson(Json j) => SharedStop(
        name: asString(j['name']),
        nameLocal: asStringOrNull(j['nameLocal']),
        category: asString(j['category'], 'other'),
        area: asStringOrNull(j['area']),
        stayMin: asInt(j['stayMin']),
        travelMin: asIntOrNull(j['travelMin']),
        mode: asStringOrNull(j['mode']),
        reelUrl: asStringOrNull(j['reelUrl']),
      );

  final String name;
  final String? nameLocal;
  final String category;
  final String? area;
  final int stayMin;
  final int? travelMin;

  /// 'walk'|'transit'
  final String? mode;

  /// 그 장소를 담은 릴스 주소(있으면)
  final String? reelUrl;
}

class SharedDay {
  const SharedDay({this.index = 0, this.area, this.totalKm = 0, this.stops = const []});

  factory SharedDay.fromJson(Json j) => SharedDay(
        index: asInt(j['index']),
        area: asStringOrNull(j['area']),
        totalKm: asDouble(j['totalKm']),
        stops: asModelList(j['stops'], SharedStop.fromJson),
      );

  final int index;
  final String? area;
  final double totalKm;
  final List<SharedStop> stops;
}

class SharedRoute {
  const SharedRoute({required this.slug, this.title = '', this.city = '', this.dayCount = 0, this.stopCount = 0, this.visited = false, this.cloneCount, this.isMine = false, this.days = const []});

  factory SharedRoute.fromJson(Json j) => SharedRoute(
        slug: asString(j['slug']),
        title: asString(j['title']),
        city: asString(j['city']),
        dayCount: asInt(j['dayCount']),
        stopCount: asInt(j['stopCount']),
        visited: asBool(j['visited']),
        cloneCount: asIntOrNull(j['cloneCount']),
        isMine: asBool(j['isMine']),
        days: asModelList(j['days'], SharedDay.fromJson),
      );

  final String slug;
  final String title;
  final String city;
  final int dayCount;
  final int stopCount;

  /// 공유한 사람들이 실제로 다녀왔다고 체크했는지
  final bool visited;
  final int? cloneCount;
  final bool isMine;
  final List<SharedDay> days;
}

/// GET /routes/:slug — 쓸 수 없는 링크면 route가 null이고 status가 'invalid'|'revoked'
class SharedRouteResult {
  const SharedRouteResult({required this.status, this.route});

  factory SharedRouteResult.fromJson(Json j) {
    final status = asString(j['status'], 'invalid');
    final r = asMapOrNull(j['route']);
    return SharedRouteResult(status: status, route: status == 'valid' && r != null ? SharedRoute.fromJson(r) : null);
  }

  final String status;
  final SharedRoute? route;
}

class RouteSuggestion {
  const RouteSuggestion({required this.slug, this.title = '', this.dayCount = 0, this.stopCount = 0, this.visited = false, this.reason = '', this.overlapCount = 0});

  factory RouteSuggestion.fromJson(Json j) => RouteSuggestion(
        slug: asString(j['slug']),
        title: asString(j['title']),
        dayCount: asInt(j['dayCount']),
        stopCount: asInt(j['stopCount']),
        visited: asBool(j['visited']),
        reason: asString(j['reason']),
        overlapCount: asInt(j['overlapCount']),
      );

  final String slug;
  final String title;
  final int dayCount;
  final int stopCount;
  final bool visited;
  final String reason;

  /// 내 여행 장소와 겹치는 곳 수
  final int overlapCount;
}

class RouteSuggestions {
  const RouteSuggestions({this.recId, this.routes = const []});

  factory RouteSuggestions.fromJson(Json j) =>
      RouteSuggestions(recId: asIntOrNull(j['recId']), routes: asModelList(j['routes'], RouteSuggestion.fromJson));

  /// 추천 기록 번호(가져올 때 함께 보냄)
  final int? recId;
  final List<RouteSuggestion> routes;
}

// ---------- 여행 기록 영상(GET/POST /trips/:id/recap) ----------

/// 여행 기록 영상 상태. 서버가 다녀온 곳(없으면 담은 곳)의 릴스 영상을 몇 초씩 이어 붙인 세로 mp4 하나를 만든다(소리 없음).
class RecapInfo {
  const RecapInfo({
    this.status = 'none',
    this.clips = 0,
    this.minClips = 2,
    this.usedClips = 0,
    this.seconds,
    this.videoUrl,
    this.stale = false,
  });

  factory RecapInfo.fromJson(Json j) => RecapInfo(
        status: asString(j['status'], 'none'),
        clips: asInt(j['clips']),
        minClips: asInt(j['minClips'], 2),
        usedClips: asInt(j['usedClips']),
        seconds: asDoubleOrNull(j['seconds']),
        videoUrl: asStringOrNull(j['videoUrl']),
        stale: asBool(j['stale']),
      );

  /// 'none' | 'making' | 'ready' | 'failed'
  final String status;

  /// 지금 쓸 수 있는 영상 수(만들 때 많아야 12개)
  final int clips;
  final int minClips;

  /// 만든 영상에 들어간 수
  final int usedClips;
  final double? seconds;

  /// 재생 주소(상대 경로, ready일 때만)
  final String? videoUrl;

  /// 만든 뒤 재료(다녀온 곳·담은 곳)가 바뀌어 다시 만들 수 있다
  final bool stale;

  bool get making => status == 'making';
  bool get ready => status == 'ready' && videoUrl != null;
  bool get canMake => clips >= minClips;
}

// ---------- 공유 시트로 저장(POST /saves) ----------

/// 공유 시트로 받은 릴스 주소를 저장한 결과. created가 false면 이미 있던 저장.
class SharedSaveResult {
  const SharedSaveResult({required this.created, required this.saveId, required this.title, this.tripIds = const []});

  factory SharedSaveResult.fromJson(Json j) {
    final s = asMap(j['save']);
    return SharedSaveResult(
      created: asBool(j['created']),
      saveId: reqInt(s, 'id'),
      title: asString(s['title']),
      tripIds: asIntListOrNull(s['tripIds']) ?? const [],
    );
  }

  final bool created;
  final int saveId;
  final String title;
  final List<int> tripIds;
}
