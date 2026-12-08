// 형식 도우미가 웹 lib/format.ts와 글자 단위로 같은지(명세 §4.12): 웹 덤프 벡터(test/fixtures/web/format_vectors.json).
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/util/format.dart';

Object? _call(String fn, List<Object?> a, DateTime now) {
  String? s(int i) => a[i] as String?;
  Save save(int i) => Save.fromJson((a[i]! as Map).cast<String, Object?>());
  Place? place(int i) => a[i] == null ? null : Place.fromJson((a[i]! as Map).cast<String, Object?>());
  Map<String, Object?> o(int i) => (a[i] as Map?)?.cast<String, Object?>() ?? const {};
  switch (fn) {
    case 'firstGrapheme':
      return firstGrapheme(s(0));
    case 'fmtDate':
      return fmtDate(s(0), weekday: o(1)['weekday'] != false, short: o(1)['short'] == true);
    case 'nightsDays':
      return nightsDays(s(0), s(1));
    case 'dateRange':
      return dateRange(s(0), s(1), weekday: o(2)['weekday'] == true);
    case 'dday':
      return dday(s(0), s(1), today: DateTime.fromMillisecondsSinceEpoch((a[2]! as num).toInt())).toJson();
    case 'ago':
      return ago((a[0]! as num).toInt(), now: DateTime.fromMillisecondsSinceEpoch((a[1]! as num).toInt()));
    case 'cityHanja':
      return cityHanja(s(0));
    case 'catLabel':
      return catLabel(PlaceCategory.parse(s(0)));
    case 'placeMeta':
      return placeMeta(place(0));
    case 'placeSubline':
      return placeSubline(save(0));
    case 'cardMeta':
      return cardMeta(save(0));
    case 'placeCount':
      return placeCount(asModelList(a[0], Save.fromJson));
    case 'paceInfo':
      final p = paceInfo(s(0));
      return {'label': p.label, 'perDay': p.perDay};
    case 'josa':
      return josa(s(0)!, JosaPair.parse(s(1)!));
    case 'clipName':
      final c = clipName(s(0)!, (a[1]! as num).toInt(), JosaPair.parse(s(2)!));
      return {'name': c.name, 'particle': c.particle};
    case 'igName':
      return igName(s(0));
    case 'adderText':
      return adderText(s(0), a[1] as bool?);
    case 'fixerText':
      return fixerText(s(0));
    case 'accountName':
      return accountName(s(0));
    case 'accountTo':
      return accountTo(s(0));
    case 'ownerLine':
      return ownerLine(s(0));
    case 'doneByText':
      return doneByText(s(0), a[1]! as bool);
    case 'cityCode':
      return cityCode(s(0));
    case 'cityKey':
      return cityKey(s(0)).name;
    case 'reelCaption':
      return reelCaptionText(s(0), s(1));
    case 'reelDuration':
      return reelDuration(a[0] as num?);
    case 'reelPlaceName':
      return reelPlaceName(save(0));
  }
  throw StateError('모르는 함수 $fn');
}

void main() {
  final v = jsonDecode(File('test/fixtures/web/format_vectors.json').readAsStringSync()) as Map<String, Object?>;
  final now = DateTime.fromMillisecondsSinceEpoch((v['now']! as num).toInt());
  final cases = (v['cases']! as List).cast<Map<String, Object?>>();

  test('벡터가 120개 이상이고 함수 §4.12 전부를 덮음', () {
    expect(cases.length, greaterThanOrEqualTo(120));
    final fns = cases.map((c) => c['fn']).toSet();
    for (final f in [
      'firstGrapheme', 'fmtDate', 'nightsDays', 'dateRange', 'dday', 'ago', 'cityHanja', 'catLabel', 'placeMeta',
      'placeSubline', 'cardMeta', 'placeCount', 'paceInfo', 'josa', 'clipName', 'igName', 'adderText', 'fixerText',
      'accountName', 'accountTo', 'ownerLine', 'doneByText', 'cityCode', 'cityKey', 'reelCaption', 'reelDuration',
      'reelPlaceName',
    ]) {
      expect(fns, contains(f));
    }
  });

  test('상수 HOME_CODE·HOME_CITY·FALLBACK_CODE', () {
    final c = (v['consts']! as Map).cast<String, Object?>();
    expect(kHomeCode, c['HOME_CODE']);
    expect(kHomeCity, c['HOME_CITY']);
    expect(kFallbackCode, c['FALLBACK_CODE']);
  });

  test('모든 벡터가 웹과 글자 단위로 같음', () {
    final wrong = <String>[];
    for (final c in cases) {
      final got = _call(c['fn']! as String, (c['args']! as List).cast<Object?>(), now);
      if (!const DeepCollectionEquality().equals(got, c['out'])) {
        wrong.add('${c['fn']}(${jsonEncode(c['args'])}) 웹=${jsonEncode(c['out'])} 앱=${jsonEncode(got)}');
      }
    }
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });
}
