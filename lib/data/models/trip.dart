// 여행·멤버·여행 장소·투표·준비물(백엔드 tripDto·GET /trips/:id, 웹 lib/types.ts).
import 'facts.dart';
import 'json.dart';
import 'save.dart';

class Trip implements JsonModel {
  const Trip({
    required this.id,
    this.title = '',
    this.city = '',
    this.startDate,
    this.endDate,
    this.pace,
    this.tastes = const [],
    this.budget,
    this.lodging,
    this.memberCount,
    this.placeCount,
    this.isOwner,
    this.country,
    this.currency,
  });

  factory Trip.fromJson(Json j) => Trip(
        id: reqInt(j, 'id'),
        title: asString(j['title']),
        city: asString(j['city']),
        startDate: asStringOrNull(j['startDate']),
        endDate: asStringOrNull(j['endDate']),
        pace: asStringOrNull(j['pace']),
        tastes: asStringList(j['tastes']),
        budget: asStringOrNull(j['budget']),
        lodging: asStringOrNull(j['lodging']),
        memberCount: asIntOrNull(j['memberCount']),
        placeCount: asIntOrNull(j['placeCount']),
        isOwner: asBoolOrNull(j['isOwner']),
        country: asStringOrNull(j['country']),
        currency: asStringOrNull(j['currency']),
      );

  final int id;
  final String title;
  final String city;

  /// 'YYYY-MM-DD'
  final String? startDate;
  final String? endDate;

  /// 'relaxed'|'normal'|'packed'(모르는 값도 글자 그대로)
  final String? pace;
  final List<String> tastes;
  final String? budget;
  final String? lodging;

  /// GET /trips에만(그 밖 null — toJson에서 키를 뺀다)
  final int? memberCount;

  /// GET /trips에만
  final int? placeCount;

  /// GET /trips/:id에만
  final bool? isOwner;

  /// 목적지 나라(ISO 두 글자 — 'JP'). 옛 응답·모르는 도시는 null(toJson에서 키를 뺀다)
  final String? country;

  /// 그 나라의 통화('JPY'). 모르면 null
  final String? currency;

  Trip copyWith({Object? placeCount = kKeep}) => Trip(
        id: id,
        title: title,
        city: city,
        startDate: startDate,
        endDate: endDate,
        pace: pace,
        tastes: tastes,
        budget: budget,
        lodging: lodging,
        memberCount: memberCount,
        placeCount: identical(placeCount, kKeep) ? this.placeCount : placeCount as int?,
        isOwner: isOwner,
        country: country,
        currency: currency,
      );

  @override
  Json toJson() => {
        'id': id,
        'title': title,
        'city': city,
        'startDate': startDate,
        'endDate': endDate,
        'pace': pace,
        'tastes': tastes,
        'budget': budget,
        'lodging': lodging,
        if (memberCount != null) 'memberCount': memberCount,
        if (placeCount != null) 'placeCount': placeCount,
        if (isOwner != null) 'isOwner': isOwner,
        if (country != null) 'country': country,
        if (currency != null) 'currency': currency,
      };
}

/// POST /trips 본문. 안 고른 취향은 tastes [].
class TripDraft implements JsonModel {
  const TripDraft({
    required this.city,
    required this.title,
    this.startDate,
    this.endDate,
    this.pace,
    this.lodging,
    this.tastes = const [],
    this.budget,
  });

  factory TripDraft.fromJson(Json j) => TripDraft(
        city: asString(j['city']),
        title: asString(j['title']),
        startDate: asStringOrNull(j['startDate']),
        endDate: asStringOrNull(j['endDate']),
        pace: asStringOrNull(j['pace']),
        lodging: asStringOrNull(j['lodging']),
        tastes: asStringList(j['tastes']),
        budget: asStringOrNull(j['budget']),
      );

  final String city;
  final String title;
  final String? startDate;
  final String? endDate;
  final String? pace;
  final String? lodging;
  final List<String> tastes;
  final String? budget;

  @override
  Json toJson() => {
        'city': city,
        'title': title,
        'startDate': startDate,
        'endDate': endDate,
        'pace': pace,
        'lodging': lodging,
        'tastes': tastes,
        'budget': budget,
      };
}

class Member implements JsonModel {
  const Member({required this.id, required this.nickname, this.role = 'member'});

  factory Member.fromJson(Json j) =>
      Member(id: reqInt(j, 'id'), nickname: asString(j['nickname']), role: asString(j['role'], 'member'));

  final int id;
  final String nickname;

  /// 'owner'|'member'(모르는 값도 글자 그대로)
  final String role;

  bool get isOwner => role == 'owner';

  @override
  Json toJson() => {'id': id, 'nickname': nickname, 'role': role};
}

enum VoteValue {
  like,
  dislike,
  must;

  /// 모르는 값·null → null.
  static VoteValue? parse(Object? v) {
    for (final x in values) {
      if (x.name == v) return x;
    }
    return null;
  }
}

class Votes implements JsonModel {
  const Votes({this.like = 0, this.dislike = 0, this.must = 0});

  factory Votes.fromJson(Json j) =>
      Votes(like: asInt(j['like']), dislike: asInt(j['dislike']), must: asInt(j['must']));

  final int like;
  final int dislike;
  final int must;

  int of(VoteValue v) => switch (v) {
        VoteValue.like => like,
        VoteValue.dislike => dislike,
        VoteValue.must => must,
      };

  /// 내 표를 prev에서 next로 바꾼 표 수(웹 actions applyVote).
  Votes apply(VoteValue? prev, VoteValue? next) {
    var l = like, d = dislike, m = must;
    int dec(int x) => x - 1 < 0 ? 0 : x - 1;
    switch (prev) {
      case VoteValue.like:
        l = dec(l);
      case VoteValue.dislike:
        d = dec(d);
      case VoteValue.must:
        m = dec(m);
      case null:
        break;
    }
    switch (next) {
      case VoteValue.like:
        l += 1;
      case VoteValue.dislike:
        d += 1;
      case VoteValue.must:
        m += 1;
      case null:
        break;
    }
    return Votes(like: l, dislike: d, must: m);
  }

  @override
  Json toJson() => {'like': like, 'dislike': dislike, 'must': must};
}

class TripPlace implements JsonModel {
  const TripPlace({
    required this.tripPlaceId,
    this.addedBy,
    this.addedAt = 0,
    this.votes = const Votes(),
    this.myVote,
    required this.save,
    this.ranked = false,
    this.decision,
    this.pick,
    this.reasonText = '',
    this.myVisit,
    this.visitedCount = 0,
  });

  factory TripPlace.fromJson(Json j) => TripPlace(
        tripPlaceId: reqInt(j, 'tripPlaceId'),
        addedBy: asStringOrNull(j['addedBy']),
        addedAt: asInt(j['addedAt']),
        votes: Votes.fromJson(asMap(j['votes'])),
        myVote: VoteValue.parse(j['myVote']),
        save: Save.fromJson(reqMap(j, 'save')),
        ranked: j.containsKey('pick'),
        decision: asStringOrNull(j['decision']),
        pick: asStringOrNull(j['pick']),
        reasonText: asString(j['reasonText']),
        myVisit: asStringOrNull(j['myVisit']),
        visitedCount: asInt(asMap(j['visits'])['visited']),
      );

  final int tripPlaceId;
  final String? addedBy;
  final int addedAt;
  final Votes votes;
  final VoteValue? myVote;
  final Save save;

  /// 서버가 순위·방장 결정·방문 칸을 보냈는지(옛 응답·고정 자료에는 없음 — 없으면 toJson에서 그 키들을 뺀다)
  final bool ranked;

  /// 방장 결정: 'include'(꼭 넣기) | 'exclude'(일정에서 빼기) | null
  final String? decision;

  /// 고르는 단계: include·guaranteed·ranked·vetoed·exclude
  final String? pick;

  /// 이 단계로 분류된 까닭(서버 문구)
  final String reasonText;

  /// 내 방문 체크: 'visited' | 'skipped' | null
  final String? myVisit;

  /// 다녀왔어요로 체크한 멤버 수
  final int visitedCount;

  TripPlace copyWith({Votes? votes, Object? myVote = kKeep, Save? save, Object? decision = kKeep, Object? myVisit = kKeep}) => TripPlace(
        tripPlaceId: tripPlaceId,
        addedBy: addedBy,
        addedAt: addedAt,
        votes: votes ?? this.votes,
        myVote: identical(myVote, kKeep) ? this.myVote : myVote as VoteValue?,
        save: save ?? this.save,
        ranked: ranked,
        decision: identical(decision, kKeep) ? this.decision : decision as String?,
        pick: pick,
        reasonText: reasonText,
        myVisit: identical(myVisit, kKeep) ? this.myVisit : myVisit as String?,
        visitedCount: visitedCount,
      );

  @override
  Json toJson() => {
        'tripPlaceId': tripPlaceId,
        'addedBy': addedBy,
        'addedAt': addedAt,
        'votes': votes.toJson(),
        'myVote': myVote?.name,
        'save': save.toJson(),
        if (ranked) ...{
          'decision': decision,
          'pick': pick,
          'reasonText': reasonText,
          'myVisit': myVisit,
          'visits': {'visited': visitedCount},
        },
      };
}

class ChecklistItem implements JsonModel {
  const ChecklistItem({
    required this.id,
    this.title = '',
    this.scope = 'shared',
    this.assigneeId,
    this.assigneeName,
    this.done = false,
    this.doneByName,
  });

  factory ChecklistItem.fromJson(Json j) => ChecklistItem(
        id: reqInt(j, 'id'),
        title: asString(j['title']),
        scope: asString(j['scope'], 'shared'),
        assigneeId: asIntOrNull(j['assigneeId']),
        assigneeName: asStringOrNull(j['assigneeName']),
        done: asBool(j['done']),
        doneByName: asStringOrNull(j['doneByName']),
      );

  final int id;
  final String title;

  /// 'shared'|'personal'
  final String scope;
  final int? assigneeId;
  final String? assigneeName;
  final bool done;
  final String? doneByName;

  ChecklistItem copyWith({
    String? title,
    bool? done,
    Object? doneByName = kKeep,
    Object? assigneeId = kKeep,
    Object? assigneeName = kKeep,
  }) =>
      ChecklistItem(
        id: id,
        title: title ?? this.title,
        scope: scope,
        assigneeId: identical(assigneeId, kKeep) ? this.assigneeId : assigneeId as int?,
        assigneeName: identical(assigneeName, kKeep) ? this.assigneeName : assigneeName as String?,
        done: done ?? this.done,
        doneByName: identical(doneByName, kKeep) ? this.doneByName : doneByName as String?,
      );

  @override
  Json toJson() => {
        'id': id,
        'title': title,
        'scope': scope,
        'assigneeId': assigneeId,
        'assigneeName': assigneeName,
        'done': done,
        'doneByName': doneByName,
      };
}

/// GET /trips/:id
class TripDetail implements JsonModel {
  const TripDetail({
    required this.trip,
    this.members = const [],
    this.places = const [],
    this.checklist = const [],
    this.stays = const [],
    this.flights = const [],
    this.inviteUrl = '',
  });

  factory TripDetail.fromJson(Json j) => TripDetail(
        trip: Trip.fromJson(reqMap(j, 'trip')),
        members: asModelList(j['members'], Member.fromJson),
        places: asModelList(j['places'], TripPlace.fromJson),
        checklist: asModelList(j['checklist'], ChecklistItem.fromJson),
        stays: asModelList(j['stays'], TripStay.fromJson),
        flights: asModelList(j['flights'], MemberFlight.fromJson),
        inviteUrl: asString(j['inviteUrl']),
      );

  final Trip trip;
  final List<Member> members;
  final List<TripPlace> places;
  final List<ChecklistItem> checklist;

  /// 숙소(전원·지정 멤버, 날짜 있음·없음)
  final List<TripStay> stays;

  /// 멤버들의 항공편(사람마다 가는 편·오는 편 하나씩)
  final List<MemberFlight> flights;

  /// 백엔드가 만든 웹 주소(https://…/join?t=…). 그대로 공유한다.
  final String inviteUrl;

  TripDetail copyWith({
    List<TripPlace>? places,
    List<ChecklistItem>? checklist,
    List<Member>? members,
    Trip? trip,
    List<TripStay>? stays,
    List<MemberFlight>? flights,
  }) =>
      TripDetail(
        trip: trip ?? this.trip,
        members: members ?? this.members,
        places: places ?? this.places,
        checklist: checklist ?? this.checklist,
        stays: stays ?? this.stays,
        flights: flights ?? this.flights,
        inviteUrl: inviteUrl,
      );

  @override
  Json toJson() => {
        'trip': trip.toJson(),
        'members': [for (final m in members) m.toJson()],
        'places': [for (final p in places) p.toJson()],
        'checklist': [for (final c in checklist) c.toJson()],
        'stays': [for (final s in stays) s.toJson()],
        'flights': [for (final f in flights) f.toJson()],
        'inviteUrl': inviteUrl,
      };
}
