// 이름 충돌 0(명세 §2.4): lib/**의 공용 이름 전부를 material·cupertino·foundation·dart:ui·riverpod·go_router·flutter_map·latlong2·
// slidable·share_plus·url_launcher·webview·dio·intl·collection과 함께 import한 시험 파일을 만들어 dart analyze로
// ambiguous_import 0건을 잰다(파일 생성 → analyze → 지움, 결과만 단언). 확장(extension)은 식으로 쓸 수 없어 뺀다.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _decl = <RegExp>[
  RegExp(r'^(?:(?:abstract|sealed|final|base|interface|mixin)\s+)*class\s+([A-Za-z]\w*)'),
  RegExp(r'^mixin\s+([A-Za-z]\w*)'),
  RegExp(r'^enum\s+([A-Za-z]\w*)'),
  RegExp(r'^typedef\s+([A-Za-z]\w*)'),
  RegExp(r'^(?:const|final|var|late\s+final)\s+(?:[\w<>?,\s]+\s+)?([A-Za-z]\w*)\s*='),
  RegExp(r'^[A-Za-z][\w<>?,\s\[\]()]*?\s+get\s+([A-Za-z]\w*)'),
  RegExp(r'^(?!(?:import|export|part|library|class|enum|mixin|typedef|extension|const|final|var|abstract|sealed|base|interface)\b)[A-Za-z][\w<>?,\s\[\]]*?\s+([a-z]\w*)\s*(?:<[^>]*>)?\s*\('),
];

String _dartExe() {
  final exe = Platform.resolvedExecutable.replaceAll(r'\', '/');
  final i = exe.indexOf('/bin/cache/');
  final name = Platform.isWindows ? 'dart.exe' : 'dart';
  if (i > 0) {
    final p = '${exe.substring(0, i)}/bin/cache/dart-sdk/bin/$name';
    if (File(p).existsSync()) return p;
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final p = '$root/bin/cache/dart-sdk/bin/$name';
    if (File(p).existsSync()) return p;
  }
  return 'dart';
}

void main() {
  test('공용 이름 + 패키지를 함께 import해도 ambiguous_import 0건', () async {
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final names = <String>{};
    final imports = <String>[];
    for (final f in files) {
      final rel = f.path.replaceAll(r'\', '/').substring('lib/'.length);
      if (rel == 'main.dart') continue;
      imports.add("import 'package:tripin/$rel';");
      for (final line in f.readAsLinesSync()) {
        for (final r in _decl) {
          final m = r.firstMatch(line);
          if (m != null && !m[1]!.startsWith('_')) names.add(m[1]!);
        }
      }
    }
    expect(names, containsAll(['PlaceCategory', 'TBadge', 'TripinActions', 'T', 'PillAction', 'ChromeScope', 'showAppSheet', 'requireLogin']));
    const pkgs = [
      "import 'dart:ui';",
      "import 'package:flutter/foundation.dart';",
      "import 'package:flutter/material.dart';",
      "import 'package:flutter/cupertino.dart';",
      "import 'package:flutter_riverpod/flutter_riverpod.dart';",
      "import 'package:go_router/go_router.dart';",
      "import 'package:flutter_map/flutter_map.dart';",
      "import 'package:latlong2/latlong.dart';",
      "import 'package:flutter_slidable/flutter_slidable.dart';",
      "import 'package:share_plus/share_plus.dart';",
      "import 'package:url_launcher/url_launcher.dart';",
      "import 'package:webview_flutter/webview_flutter.dart';",
      "import 'package:dio/dio.dart';",
      "import 'package:intl/intl.dart';",
      "import 'package:collection/collection.dart';",
    ];
    final probe = File('tool/_name_clash_probe/probe.dart');
    probe.parent.createSync(recursive: true);
    final body = StringBuffer()
      ..writeln('// ignore_for_file: type=lint, unused_import, unused_element')
      ..writeAll(pkgs, '\n')
      ..writeln()
      ..writeAll(imports, '\n')
      ..writeln()
      // 대조군: 같은 폴더 control.dart의 GoRouter와 go_router의 GoRouter는 겹친다 — 검사가 ambiguous_import를 잡는지 확인
      ..writeln("import 'control.dart';")
      ..writeln()
      ..writeln('final List<Object?> probe = [')
      ..writeAll([for (final n in names) '  $n,'], '\n')
      ..writeln()
      ..writeln('];')
      ..writeln('final Object? controlClash = GoRouter;');
    probe.writeAsStringSync(body.toString());
    File('tool/_name_clash_probe/control.dart').writeAsStringSync('class GoRouter {}\n');
    ProcessResult r;
    try {
      r = await Process.run(_dartExe(), ['analyze', '--format=machine', probe.path], runInShell: Platform.isWindows);
    } finally {
      probe.parent.deleteSync(recursive: true);
    }
    final out = '${r.stdout}\n${r.stderr}';
    final ambiguous = out.split('\n').where((l) => l.contains('AMBIGUOUS_IMPORT')).toList();
    expect(out, isNot(contains('Could not find')), reason: out);
    // 대조군(GoRouter)이 한 번 잡혀야 검사가 실제로 돈 것
    final control = ambiguous.where((l) => l.contains("'GoRouter'")).toList();
    expect(control, hasLength(1), reason: '대조군(GoRouter)이 잡히지 않음 — 검사가 돌지 않았을 수 있음:\n$out');
    final ours = ambiguous.where((l) => !l.contains("'GoRouter'")).toList();
    expect(ours, isEmpty, reason: ours.join('\n'));
  });
}
