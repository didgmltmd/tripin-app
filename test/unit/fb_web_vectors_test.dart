// 웹 덤프 벡터와 100% 같음(명세 §6.2-0·§11.2 F 완료 기준): 무늬 path 글자·patternFor·바코드 막대·아바타 색과 첫 글자.
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/graphics/pattern.dart';
import 'package:tripin/ui/widgets/avatar.dart';
import 'package:tripin/util/seeded.dart';

import '../support/fake_api.dart' show readFixture;

void main() {
  test('무늬 4종 × 시드 — path 글자가 웹과 글자 단위로 같다', () {
    final j = readFixture('web/pattern_vectors.json')! as Map;
    final vectors = (j['vectors'] as List).cast<Map>();
    expect(vectors, isNotEmpty);
    var n = 0;
    for (final v in vectors) {
      final kind = PatternKind.values.byName(v['kind'] as String);
      final els = patternElements(kind, v['seed'] as int, w: (v['w'] as num).toDouble(), h: (v['h'] as num).toDouble());
      final web = (v['elements'] as List).cast<Map>();
      expect(els.length, web.length, reason: '${v['kind']} ${v['seed']} 개수');
      for (var i = 0; i < web.length; i++) {
        final w = web[i], a = els[i];
        expect(a.tag, w['tag']);
        expect(a.cls, w['class']);
        if (w['tag'] == 'circle') {
          expect([a.cx, a.cy, a.r], [w['cx'], w['cy'], w['r']], reason: '${v['kind']} ${v['seed']} #$i');
        } else {
          expect(a.d, w['d'], reason: '${v['kind']} ${v['seed']} #$i');
          expect(a.weight, w['data-weight']);
          if (w['style'] != null) expect('stroke-width:${a.strokeWidth}', w['style']);
        }
        n++;
      }
    }
    expect(n, greaterThan(48));
  });

  test('patternFor — 웹과 같은 순서', () {
    final j = readFixture('web/pattern_vectors.json')! as Map;
    final want = (j['patternFor'] as List).cast<String>();
    for (var i = 0; i < want.length; i++) {
      expect(patternFor(i + 1).name, want[i], reason: 'id ${i + 1}');
    }
  });

  test('바코드 — 글자 → 시드 → 막대(d·굵기)가 웹과 같다', () {
    final j = readFixture('web/barcode_vectors.json')! as Map;
    final rows = (j['barcode'] as List).cast<Map>();
    expect(rows.length, 20);
    for (final r in rows) {
      final seed = hashSeed(r['text'] as String);
      expect(seed, r['seed'], reason: r['text'] as String);
      final bars = barcodeBars(seed);
      final web = (r['bars'] as List).cast<Map>();
      expect(bars.length, web.length, reason: r['text'] as String);
      for (var i = 0; i < web.length; i++) {
        expect(bars[i].d, web[i]['d']);
        expect(bars[i].w, web[i]['w']);
      }
    }
  });

  test('아바타 — 닉네임 40개의 색 번호·첫 글자가 웹과 같다', () {
    final rows = (readFixture('web/avatar_vectors.json')! as List).cast<Map>();
    expect(rows.length, 40);
    for (final r in rows) {
      final name = r['name'] as String;
      expect(avatarColor(name), r['color'], reason: '"$name" 색');
      expect(avatarLetter(name), r['letter'], reason: '"$name" 글자');
    }
  });
}
