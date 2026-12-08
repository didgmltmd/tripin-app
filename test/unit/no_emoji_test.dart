// 그림 문자 금지(명세 §2.4): lib/**의 글자에 그림 문자가 0건(웹 scripts/emoji.cjs와 같은 범위 — Extended_Pictographic에서 ©·®·™만 뺌).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _emoji = RegExp(r'(?![©®™])\p{Extended_Pictographic}', unicode: true);

void main() {
  test('정규식이 그림 문자를 잡고 ©는 놓아줌(자체 확인)', () {
    expect(_emoji.hasMatch(String.fromCharCode(0x2194)), isTrue); // ↔
    expect(_emoji.hasMatch(String.fromCharCodes([0xD83E, 0xDD69])), isTrue); // 고기 그림
    expect(_emoji.hasMatch('지도 © OpenStreetMap contributors'), isFalse);
    expect(_emoji.hasMatch('도쿄 3박 4일 · D-38'), isFalse);
  });

  test('lib/**에 그림 문자 0건', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final m = _emoji.firstMatch(lines[i]);
        if (m != null) hits.add('${f.path}:${i + 1}: U+${m[0]!.runes.first.toRadixString(16).toUpperCase()}');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
