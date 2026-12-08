// 금지 검사(명세 §2.4·§10.2): 화면 파일(lib/features/**)에 날 색·날 글자 크기·Material Colors가 0건,
// lib/** 전체에 BackdropFilter·ImageFilter.blur·withOpacity(폐기 예정) 0건. lib/ui/theme/는 색 정의 자리라 날 색 검사에서 뺀다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> _dart(String dir) => Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));

String _rel(File f) => f.path.replaceAll(r'\', '/');

List<String> _hits(Iterable<File> files, List<Pattern> patterns) {
  final out = <String>[];
  for (final f in files) {
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final code = l.split('//').first; // 주석은 빼고
      for (final p in patterns) {
        if (code.contains(p)) out.add('${_rel(f)}:${i + 1}: ${p is RegExp ? p.pattern : p}');
      }
    }
  }
  return out;
}

void main() {
  test('lib/features/**: Color(0x · fontSize: · Colors. · BackdropFilter · ImageFilter.blur 0건', () {
    final hits = _hits(_dart('lib/features'), ['Color(0x', 'fontSize:', RegExp(r'(?<![A-Za-z0-9_])Colors\.'), 'BackdropFilter', 'ImageFilter.blur']);
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('lib/**(테마 밖): Color(0x 0건 · 전체 BackdropFilter·ImageFilter.blur·withOpacity 0건', () {
    final all = _dart('lib').toList();
    final outsideTheme = all.where((f) => !_rel(f).contains('lib/ui/theme/'));
    final raw = _hits(outsideTheme, ['Color(0x']);
    expect(raw, isEmpty, reason: raw.join('\n'));
    final banned = _hits(all, ['BackdropFilter', 'ImageFilter.blur', '.withOpacity(']);
    expect(banned, isEmpty, reason: banned.join('\n'));
  });
}
