// '준비 중' 숨김 구조 지킴(로드맵 2026-12-08 2절 #8): 보임 여부는 soonShown(id) 한 곳에서만 정한다.
// 화면이 `if (kShowSoon)`으로 줄을 감싸면 소제목이 홀로 남는 버그(login_sheet '다른 방법')가 다시 생기므로,
// lib/**에서 kShowSoon·debugShowSoon을 쓰는 곳은 lib/copy/soon.dart 하나뿐이어야 한다(주석은 뺌).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/**에서 kShowSoon·debugShowSoon은 copy/soon.dart에만', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final path = f.path.replaceAll(r'\', '/');
      if (path.endsWith('lib/copy/soon.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].split('//').first;
        if (code.contains('kShowSoon') || code.contains('debugShowSoon')) hits.add('$path:${i + 1}: ${lines[i].trim()}');
      }
    }
    expect(hits, isEmpty, reason: '줄은 SoonRow·MenuSoon·RowGroup이 스스로 숨긴다:\n${hits.join('\n')}');
  });
}
