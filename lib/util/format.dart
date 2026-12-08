// 날짜·문구 도우미(웹 lib/format.ts 전부, 명세 §4.12). null일 수 있는 값의 대체 문구는 이 파일 한 곳에서만 만든다.
// 시험: test/unit/format_test.dart가 웹 덤프 벡터(test/fixtures/web/format_vectors.json)와 글자 단위로 같음을 잰다.
import 'package:flutter/widgets.dart' show StringCharacters;

import '../data/models/save.dart';
import 'clock.dart';
import 'js_num.dart';

// ---------- 글자 ----------

/// 첫 글자 하나(결합 이모지·한글 자모 조합을 깨지 않음). 빈 문자열이면 ''.
String firstGrapheme(String? s) {
  final t = (s ?? '').trim();
  if (t.isEmpty) return '';
  return t.characters.first;
}

// ---------- 날짜 ----------

const _week = ['일', '월', '화', '수', '목', '금', '토'];
const _dayMs = 86400000;
final _isoDay = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');

/// 'YYYY-MM-DD'를 그 지역 자정 DateTime으로. 형식이 틀리면 null.
DateTime? _parseDay(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final m = _isoDay.firstMatch(iso);
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

DateTime _midnight(DateTime d) => DateTime(d.year, d.month, d.day);

int _dayDiff(DateTime a, DateTime b) =>
    jsRound((_midnight(b).millisecondsSinceEpoch - _midnight(a).millisecondsSinceEpoch) / _dayMs).toInt();

/// JS getDay(): 0 = 일요일.
String _weekday(DateTime d) => _week[d.weekday % 7];

/// '1월 15일 (금)'. weekday: false면 '1월 15일'. short: true면 좁은 자리(일차 칩)용 '1/15 (금)'. 값이 없으면 ''.
String fmtDate(String? iso, {bool weekday = true, bool short = false}) {
  final d = _parseDay(iso);
  if (d == null) return '';
  final base = short ? '${d.month}/${d.day}' : '${d.month}월 ${d.day}일';
  return weekday ? '$base (${_weekday(d)})' : base;
}

/// '3박 4일'. 같은 날이면 '당일치기'. 날짜가 하나라도 없거나 거꾸로면 null.
String? nightsDays(String? start, String? end) {
  final s = _parseDay(start);
  final e = _parseDay(end);
  if (s == null || e == null) return null;
  final n = _dayDiff(s, e);
  if (n < 0) return null;
  if (n == 0) return '당일치기';
  return '$n박 ${n + 1}일';
}

/// '1월 15일 – 1월 18일 · 3박 4일' | '날짜 미정'. 가는 날만 있으면 '1월 15일'.
/// weekday: true면 '1월 15일 (금) – 1월 18일 (월) · 3박 4일'(여행 정보 시트).
String dateRange(String? start, String? end, {bool weekday = false}) {
  final s = fmtDate(start, weekday: weekday);
  if (s.isEmpty) return '날짜 미정';
  final e = fmtDate(end, weekday: weekday);
  final nd = nightsDays(start, end);
  if (e.isEmpty || nd == null) return s;
  if (nd == '당일치기') return '$s · $nd';
  return '$s – $e · $nd';
}

enum DDayKind { before, during, after, none }

/// 출발 전(n일 남음, n ≥ 1) / 여행 중 / 다녀옴 / 날짜 없음.
class DDay {
  const DDay(this.kind, [this.n = 0]);

  final DDayKind kind;

  /// before일 때만 의미(남은 날 수)
  final int n;

  Map<String, Object?> toJson() => {'kind': kind.name, if (kind == DDayKind.before) 'n': n};

  @override
  bool operator ==(Object other) => other is DDay && other.kind == kind && other.n == n;

  @override
  int get hashCode => Object.hash(kind, n);

  @override
  String toString() => 'DDay(${kind.name}${kind == DDayKind.before ? ' $n' : ''})';
}

/// 출발 전(n일 남음) / 여행 중(가는 날~오는 날, 오는 날이 없으면 가는 날 하루) / 다녀옴 / 날짜 없음.
DDay dday(String? start, String? end, {DateTime? today}) {
  final s = _parseDay(start);
  if (s == null) return const DDay(DDayKind.none);
  final now = today ?? AppClock.now();
  final n = _dayDiff(now, s);
  if (n > 0) return DDay(DDayKind.before, n);
  final e = _parseDay(end) ?? s;
  if (_dayDiff(now, e) >= 0) return const DDay(DDayKind.during);
  return const DDay(DDayKind.after);
}

/// 보낸 시각: '방금' · '{n}분 전' · '{n}시간 전' · '{n}일 전'(7일까지) · '1월 15일'(해가 다르면 '2025년 1월 15일').
String ago(int epochMs, {DateTime? now}) {
  final at = now ?? AppClock.now();
  final diff = at.millisecondsSinceEpoch - epochMs;
  if (diff < 60000) return '방금';
  final min = diff ~/ 60000;
  if (min < 60) return '$min분 전';
  final hours = min ~/ 60;
  if (hours < 24) return '$hours시간 전';
  final days = hours ~/ 24;
  if (days <= 7) return '$days일 전';
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final md = '${d.month}월 ${d.day}일';
  return d.year == at.year ? md : '${d.year}년 $md';
}

// ---------- 도시·장소 ----------

const _hanja = {
  '도쿄': '東京',
  '오사카': '大阪',
  '교토': '京都',
  '후쿠오카': '福岡',
  '삿포로': '札幌',
  '오키나와': '沖縄',
  '나고야': '名古屋',
  '요코하마': '横浜',
};

/// 목록 밖 도시는 null(틀린 한자를 쓰지 않음).
String? cityHanja(String? city) => _hanja[(city ?? '').trim()];

const Map<PlaceCategory, String> kCatLabel = {
  PlaceCategory.restaurant: '식당',
  PlaceCategory.cafe: '카페',
  PlaceCategory.bar: '술집',
  PlaceCategory.sight: '관광',
  PlaceCategory.shopping: '쇼핑',
  PlaceCategory.stay: '숙소',
  PlaceCategory.other: '장소',
};

String catLabel(PlaceCategory c) => kCatLabel[c]!;

String? _nonEmpty(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// '규카츠 · 시부야' — 요리(없으면 종류 이름) · 동네(없으면 도시). 종류가 '기타'뿐이면 종류는 넣지 않는다.
String placeMeta(Place? p) {
  if (p == null) return '';
  final cat = p.category;
  final kind = _nonEmpty(p.cuisine) ?? (cat != PlaceCategory.other ? kCatLabel[cat] : null);
  final where = _nonEmpty(p.area) ?? _nonEmpty(p.city);
  return [kind, where].whereType<String>().join(' · ');
}

/// 가게 이름 줄: subtitle ?? (현지 이름이 제목과 다르면 현지 이름).
String? placeSubline(Save s) {
  final sub = s.subtitle;
  if (sub != null && sub.isNotEmpty) return sub;
  final local = s.place.nameLocal;
  return (local != null && local.isNotEmpty && local != s.title) ? local : null;
}

/// 카드·행 메타 한 줄: '牛かつもと村 渋谷店 · 규카츠 · 시부야'.
String cardMeta(Save s) =>
    [placeSubline(s), placeMeta(s.place)].where((x) => x != null && x.isNotEmpty).join(' · ');

/// '장소 n곳'의 n: 장소 없는 릴스(not_place)를 뺀 저장 수(찾는 중 포함).
int placeCount(Iterable<Save> saves) => saves.where((s) => s.place.status != PlaceStatus.notPlace).length;

/// 일정 속도. 모르는 값·null은 적당히(하루 4곳).
typedef PaceInfo = ({String label, int perDay});

PaceInfo paceInfo(String? p) {
  if (p == 'relaxed') return (label: '여유롭게', perDay: 3);
  if (p == 'packed') return (label: '알차게', perDay: 6);
  return (label: '적당히', perDay: 4);
}

// ---------- 조사 ----------

enum JosaPair {
  eulReul('을/를', '을', '를'),
  iGa('이/가', '이', '가'),
  eunNeun('은/는', '은', '는'),
  euroRo('으로/로', '으로', '로'),
  gwaWa('과/와', '과', '와');

  const JosaPair(this.wire, this.withFinal, this.withoutFinal);

  /// 웹 글자('을/를')
  final String wire;
  final String withFinal;
  final String withoutFinal;

  static JosaPair parse(String wire) => values.firstWhere((p) => p.wire == wire);
}

enum _Final { none, rieul, other }

/// 끝 글자의 받침.
_Final _finalSound(String word) {
  final runes = word.trimRight().runes;
  if (runes.isEmpty) return _Final.none;
  final code = runes.last;
  if (code >= 0xac00 && code <= 0xd7a3) {
    final jong = (code - 0xac00) % 28;
    if (jong == 0) return _Final.none;
    return jong == 8 ? _Final.rieul : _Final.other;
  }
  if (code >= 0x30 && code <= 0x39) {
    // 영 일 이 삼 사 오 육 칠 팔 구
    final ch = String.fromCharCode(code);
    if (ch == '1' || ch == '7' || ch == '8') return _Final.rieul;
    if (ch == '0' || ch == '3' || ch == '6') return _Final.other;
    return _Final.none;
  }
  final c = String.fromCharCode(code).toLowerCase();
  if (c == 'l') return _Final.rieul;
  if (c.length == 1 && 'bcdgkmnpt'.contains(c)) return _Final.other;
  return _Final.none;
}

/// word + 알맞은 조사. 예: josa('@jiwoo.trip', JosaPair.iGa) → '@jiwoo.trip이'.
String josa(String word, JosaPair pair) {
  final f = _finalSound(word);
  if (pair == JosaPair.euroRo) return word + (f == _Final.other ? pair.withFinal : pair.withoutFinal);
  return word + (f == _Final.none ? pair.withoutFinal : pair.withFinal);
}

/// 문장 안에 넣는 이름: n자(코드 포인트)를 넘으면 말줄임('…', 앞 빈칸은 다듬음), 조사는 원래 이름 끝 글자로 고른다.
({String name, String particle}) clipName(String title, int n, JosaPair pair) {
  final t = title.trim();
  final cs = t.runes.toList();
  final name = cs.length > n ? '${String.fromCharCodes(cs.take(n)).trimRight()}…' : t;
  return (name: name, particle: josa(t, pair).substring(t.length));
}

// ---------- null 대체 문구 ----------

final _leadingAt = RegExp('^@+');

/// 인스타 아이디: '@jiwoo.trip' | '인스타 계정'.
String igName(String? username) {
  final u = (username ?? '').trim().replaceFirst(_leadingAt, '');
  return u.isNotEmpty ? '@$u' : '인스타 계정';
}

/// 담은 사람: 남이 담았으면(mine == false) '{이름}님이 담음' | '멤버가 담음'. 내가 담았거나(true) 모르면(null) null.
String? adderText(String? addedBy, bool? mine) {
  if (mine != false) return null;
  final n = _nonEmpty(addedBy);
  return n != null ? '$n님이 담음' : '멤버가 담음';
}

/// 남의 저장 위치 블록: '{담은 사람}님이 이름을 고칠 수 있어요' | '담은 멤버가 이름을 고칠 수 있어요'.
String fixerText(String? addedBy) {
  final n = _nonEmpty(addedBy);
  return n != null ? '$n님이 이름을 고칠 수 있어요' : '담은 멤버가 이름을 고칠 수 있어요';
}

/// 서비스 인스타 계정 이름: '@tripin.app' | '트리핀 인스타 계정'.
String accountName(String? account) {
  final a = (account ?? '').trim().replaceFirst(_leadingAt, '');
  return a.isNotEmpty ? '@$a' : '트리핀 인스타 계정';
}

/// 받는 사람 조사(바꾸지 않음): '@tripin.app에게' | '트리핀 인스타 계정에'.
String accountTo(String? account) {
  final a = (account ?? '').trim().replaceFirst(_leadingAt, '');
  return a.isNotEmpty ? '@$a에게' : '트리핀 인스타 계정에';
}

/// /join 머리말: '{owner}님의 여행이에요'. 방장 이름이 없으면 null(줄 생략).
String? ownerLine(String? owner) {
  final n = _nonEmpty(owner);
  return n != null ? '$n님의 여행이에요' : null;
}

/// 준비물 행 아래 줄: 내가 챙겼으면 '내가 챙겼어요', 아니면 '{이름}님이 챙겼어요' | '멤버가 챙겼어요'.
String doneByText(String? doneByName, bool mine) {
  if (mine) return '내가 챙겼어요';
  final n = _nonEmpty(doneByName);
  return n != null ? '$n님이 챙겼어요' : '멤버가 챙겼어요';
}

// ---------- 도시 코드·도시 그림 ----------

/// 도시 그림 종류. 목록 밖 도시는 기본 후지산(fuji).
enum CityKey { tokyo, osaka, kyoto, fukuoka, sapporo, okinawa, nagoya, yokohama, fuji }

const _cityTable = <({String name, CityKey key, String code})>[
  (name: '도쿄', key: CityKey.tokyo, code: 'TYO'),
  (name: '오사카', key: CityKey.osaka, code: 'OSA'),
  (name: '교토', key: CityKey.kyoto, code: 'KYO'),
  (name: '후쿠오카', key: CityKey.fukuoka, code: 'FUK'),
  (name: '삿포로', key: CityKey.sapporo, code: 'SPK'),
  (name: '오키나와', key: CityKey.okinawa, code: 'OKA'),
  (name: '나고야', key: CityKey.nagoya, code: 'NGO'),
  (name: '요코하마', key: CityKey.yokohama, code: 'YOK'),
];

/// 출발지(보딩 티켓 왼쪽 코드). 서비스 사용자는 한국에서 떠난다.
const kHomeCode = 'ICN';
const kHomeCity = '인천';

/// 목록 밖 도시의 코드
const kFallbackCode = 'JPN';

({String name, CityKey key, String code})? _cityRow(String? city) {
  final c = (city ?? '').trim();
  if (c.isEmpty) return null;
  for (final r in _cityTable) {
    if (c == r.name || c.startsWith('${r.name} ')) return r;
  }
  return null;
}

/// 공항 코드처럼 큰 도시 코드: '도쿄' → 'TYO'. 목록 밖이면 'JPN'.
String cityCode(String? city) => _cityRow(city)?.code ?? kFallbackCode;

/// 도시 그림 종류: '도쿄' → tokyo. 목록 밖이면 fuji.
CityKey cityKey(String? city) => _cityRow(city)?.key ?? CityKey.fuji;

// ---------- 릴스 ----------

// 그림 문자(이모지)·변형 선택자·잇기 문자·국기 글자·피부색 — 포스터 글씨에는 넣지 않는다(원문은 장소 시트에 그대로)
final _picto = RegExp(
  r'[\p{Extended_Pictographic}\p{Regional_Indicator}\u{FE0F}\u{200D}\u{20E3}\u{1F3FB}-\u{1F3FF}]',
  unicode: true,
);
// 캡션의 장소 표시(압정 그림 문자) — 그 뒤는 가게 이름이라 장소 칩이 말한다
final _placeMark = RegExp(r'\u{1F4CD}', unicode: true);
final _hashtag = RegExp(r'#[^\s#]+');
final _spaces = RegExp(r'\s+');
final _newline = RegExp(r'\r?\n');

String _clean(String t) => t.replaceAll(_hashtag, ' ').replaceAll(_picto, ' ').replaceAll(_spaces, ' ').trim();

/// 릴스 카드·포스터에 크게 쓰는 한 줄(캡션·제목 글자로): 캡션 첫 줄에서 장소 표시 앞까지, 해시태그·그림 문자를 뺀 글자.
/// 남는 글자가 없으면 제목에서 그림 문자를 뺀 것.
String reelCaptionText(String? caption, String? title) {
  var first = '';
  for (final l in (caption ?? '').split(_newline)) {
    if (l.trim().isNotEmpty) {
      first = l;
      break;
    }
  }
  final head = _clean(first.split(_placeMark).first);
  if (head.isNotEmpty) return head;
  final t = _clean(title ?? '');
  if (t.isNotEmpty) return t;
  return _clean(first);
}

/// 저장 하나의 포스터 글씨(웹 reelCaption).
String reelCaption(Save s) => reelCaptionText(s.caption, s.title);

/// 릴스 길이 '0:30'. 모르면 null.
String? reelDuration(num? sec) {
  if (sec == null || !sec.isFinite || sec <= 0) return null;
  final s = jsRound(sec.toDouble()).toInt();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// 장소 칩 글자: 가게 이름(한국어) → 현지 이름 → 확정한 이름. 없으면 null.
String? reelPlaceName(Save s) => _nonEmpty(s.place.name) ?? _nonEmpty(s.place.nameLocal) ?? _nonEmpty(s.placeConfirmed);
