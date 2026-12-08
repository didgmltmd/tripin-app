// seeded·hashSeed가 웹(ui/graphics/pattern.tsx)과 비트 단위로 같은지(명세 §6.2-0). 시드 1·7·2^31·4,000,000,000 포함.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/util/js_num.dart';
import 'package:tripin/util/seeded.dart';

void main() {
  final v = jsonDecode(File('test/fixtures/web/barcode_vectors.json').readAsStringSync()) as Map<String, Object?>;

  test('seeded 수열이 웹과 같음', () {
    final seq = (v['seeded']! as List).cast<Map<String, Object?>>();
    expect(seq.map((s) => s['seed']), containsAll(<num>[1, 7, 2147483648, 4000000000]));
    for (final s in seq) {
      final r = seeded(s['seed']! as num);
      final want = (s['values']! as List).cast<num>();
      for (final w in want) {
        expect(r(), w.toDouble(), reason: 'seed ${s['seed']}');
      }
    }
  });

  test('hashSeed가 웹과 같음', () {
    for (final b in (v['barcode']! as List).cast<Map<String, Object?>>()) {
      expect(hashSeed(b['text']! as String), b['seed'], reason: '"${b['text']}"');
    }
  });

  test('jsRound·f1·jsNum이 JS와 같음', () {
    expect(jsRound(2.5), 3);
    expect(jsRound(-2.5), -2);
    expect(jsRound(-0.4), 0);
    expect(f1(1.25), 1.3);
    expect(f1(-1.25), -1.2);
    expect(jsNum(3), '3');
    expect(jsNum(1.5), '1.5');
    expect(jsNum(f1(10.04)), '10');
  });
}
