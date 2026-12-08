// 금지 검사(명세 §2.4·§10.2): 화면 파일(lib/features/**)에 날 색·날 글자 크기·Material Colors가 0건,
// lib/** 전체에 BackdropFilter·ImageFilter.blur·withOpacity(폐기 예정) 0건. lib/ui/theme/는 색 정의 자리라 날 색 검사에서 뺀다.
// lib/** 전체에 실제 시계 직접 읽기(DateTime.now·DateTime.timestamp·Stopwatch·Timeline.now) 0건 — '지금'과 앱 안의 시간 간격은
// 앱 시계 하나(lib/util/clock.dart AppClock)에서 읽는다(시험이 고정 시각·가짜 시간을 넣는 한 곳. 화면이 직접 읽으면 날마다 골든이 깨지고,
// 간격을 실제 시간으로 재면 기기 부하에 따라 시간축 골든이 흔들린다). 실제 시계가 맞는 곳만 아래 허용 목록에 파일별 개수·이유와 함께 둔다.
// lib/** 전체에서 글 입력(EditableText 등)을 직접 만드는 곳은 공용 입력(lib/ui/widgets/field.dart AppEditableText) 하나뿐.
// 모든 검사는 주석을 뺀 코드만 본다(문자열 안의 //는 주석이 아님).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> _dart(String dir) => Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));

String _rel(File f) => f.path.replaceAll(r'\', '/');

/// 줄마다 주석을 뺀 코드. 문자열('…' "…" '''…''' r'…') 안의 //는 주석이 아니고, 여러 줄 문자열은 줄을 넘어 이어진다.
List<String> _codeLines(List<String> lines) {
  final out = <String>[];
  String? quote; // 열려 있는 문자열의 따옴표(' " ''' """)
  var raw = false;
  for (final l in lines) {
    final b = StringBuffer();
    var i = 0;
    while (i < l.length) {
      final q = quote;
      if (q != null) {
        if (!raw && l[i] == r'\' && i + 1 < l.length) {
          b.write(l.substring(i, i + 2));
          i += 2;
        } else if (l.startsWith(q, i)) {
          b.write(q);
          i += q.length;
          quote = null;
        } else {
          b.write(l[i]);
          i++;
        }
        continue;
      }
      if (l.startsWith('//', i)) break;
      final c = l[i];
      if (c == "'" || c == '"') {
        quote = l.startsWith(c * 3, i) ? c * 3 : c;
        raw = i > 0 && l[i - 1] == 'r';
        b.write(quote);
        i += quote.length;
        continue;
      }
      b.write(c);
      i++;
    }
    if (quote != null && quote.length == 1) quote = null; // 한 줄 문자열은 줄을 넘지 않는다
    out.add(b.toString());
  }
  return out;
}

/// 파일 → 줄 목록(시험이 가짜 파일로 검사 자체를 시험할 수 있게 경로와 내용을 떼어 둠)
Map<String, List<String>> _read(Iterable<File> files) => {for (final f in files) _rel(f): f.readAsLinesSync()};

/// 걸린 곳 하나(한 줄에 둘이면 둘)
typedef _Hit = ({String path, int line, String what});

List<_Hit> _matches(Map<String, List<String>> files, List<Pattern> patterns) => [
      for (final MapEntry(key: path, value: lines) in files.entries)
        for (final (i, code) in _codeLines(lines).indexed)
          for (final p in patterns)
            for (final _ in p.allMatches(code)) (path: path, line: i + 1, what: p is RegExp ? p.pattern : '$p'),
    ];

String _show(_Hit h) => '${h.path}:${h.line}: ${h.what}';

List<String> _hits(Map<String, List<String>> files, List<Pattern> patterns) => _matches(files, patterns).map(_show).toList();

/// 실제 시계를 읽는 코드
final _realClockRead = RegExp(r'\bDateTime\.(now|timestamp)\b|\bStopwatch\b|\bTimeline\.now\b');

/// 실제 시계를 직접 읽어도 되는 곳 → (읽는 곳 수, 이유). 수는 그 파일 코드(주석 뺌)에서 센 실제 시계 읽기와 정확히 같아야 한다 —
/// 많으면 허용 파일 안에 새 직접 읽기가 숨어든 것(AppClock으로 옮기거나, 정말 실제 시계여야 하면 수와 이유를 고침), 적으면 목록이 낡은 것.
/// 기준: 앱 밖의 실제 시각(서버가 준 만료 시각·OS 파일 시각)과 비교하거나 앱을 다시 켜도 남는 시각만. 앱 안의 시간 간격
/// (화면 동작의 창·기다림, 캐시 수명, 재시도 간격, 플랫폼 재전송 거르기)은 AppClock.now·within·remaining으로 잰다.
const _realClock = <String, (int, String)>{
  'lib/util/clock.dart': (2, '앱 시계 자체 — 기본값과 debugNow(null)의 되돌리기. 앱에서는 실제 시계, 시험은 고정 시각으로 바꿔 끼움'),
  'lib/data/api/api_client.dart': (1, '쿠키 만료 — 서버가 준 실제 시각(Expires)과 비교'),
  'lib/data/cache/disk_cache.dart': (1, '디스크 응답 캐시에 남기는 저장 시각 — 앱을 다시 켜도 남는 벽시계 시각'),
  'lib/ui/map/paper_tile_provider.dart': (2, '타일 디스크 캐시 — 파일 수정 시각(OS 실제 시계)과 비교. TileFetch.clock의 기본값과 debugReset 되돌리기(시험은 TileFetch.clock)'),
};

/// 실제 시계 검사: 허용 목록 밖의 직접 읽기 + 허용 파일마다 수가 목록과 다른 것.
List<String> _realClockProblems(Map<String, List<String>> files, Map<String, (int, String)> allowed) {
  final byFile = <String, List<String>>{};
  for (final h in _matches(files, [_realClockRead])) {
    byFile.putIfAbsent(h.path, () => []).add(_show(h));
  }
  final out = <String>[];
  for (final MapEntry(key: path, value: hits) in byFile.entries) {
    if (!allowed.containsKey(path)) out.addAll(hits);
  }
  for (final MapEntry(key: path, value: (want, _)) in allowed.entries) {
    final got = byFile[path]?.length ?? 0;
    if (!files.containsKey(path)) {
      out.add('$path: 허용 목록에 있지만 파일이 없음 → 목록에서 빼기');
    } else if (got > want) {
      out.add('$path: 실제 시계 읽기 $got곳(허용 $want곳) — 새로 든 곳은 AppClock으로(정말 실제 시계여야 하면 수와 이유를 고침):\n  ${byFile[path]!.join('\n  ')}');
    } else if (got < want) {
      out.add('$path: 실제 시계 읽기 $got곳(허용 $want곳) — 허용 목록이 낡음 → 수를 줄이거나(0이면) 목록에서 빼기');
    }
  }
  return out;
}

void main() {
  test('lib/features/**: Color(0x · fontSize: · Colors. · BackdropFilter · ImageFilter.blur 0건', () {
    final hits = _hits(_read(_dart('lib/features')), ['Color(0x', 'fontSize:', RegExp(r'(?<![A-Za-z0-9_])Colors\.'), 'BackdropFilter', 'ImageFilter.blur']);
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('lib/**(테마 밖): Color(0x 0건 · 전체 BackdropFilter·ImageFilter.blur·withOpacity 0건', () {
    final all = _dart('lib').toList();
    final outsideTheme = all.where((f) => !_rel(f).contains('lib/ui/theme/'));
    final raw = _hits(_read(outsideTheme), ['Color(0x']);
    expect(raw, isEmpty, reason: raw.join('\n'));
    final banned = _hits(_read(all), ['BackdropFilter', 'ImageFilter.blur', '.withOpacity(']);
    expect(banned, isEmpty, reason: banned.join('\n'));
  });

  test('lib/**: 실제 시계(DateTime.now·timestamp·Stopwatch·Timeline.now) 직접 읽기 0건 — 허용 파일은 정해 둔 수만큼만', () {
    final problems = _realClockProblems(_read(_dart('lib')), _realClock);
    expect(problems, isEmpty, reason: '화면·모델·포매터의 지금과 앱 안의 시간 간격은 AppClock으로(실제 시계가 맞으면 _realClock에 수·이유와 함께):\n${problems.join('\n')}');
  });

  test('lib/**: 글 입력(EditableText)은 공용 입력 AppEditableText(lib/ui/widgets/field.dart) 한 곳에서만 만든다', () {
    // 바깥 누름으로 키보드 닫기(iOS 손가락 누름은 Flutter 기본이 아무것도 안 함)·커서 색이 입력마다 갈라지지 않게(platform/keyboard.dart)
    final hits = _matches(_read(_dart('lib')), [RegExp(r'(?<![A-Za-z0-9_])(EditableText|TextField|CupertinoTextField|TextFormField)\(')]);
    final outside = hits.where((h) => h.path != 'lib/ui/widgets/field.dart').map(_show).toList();
    expect(outside, isEmpty, reason: '입력은 TField 또는 AppEditableText로:\n${outside.join('\n')}');
    expect(hits.where((h) => h.path == 'lib/ui/widgets/field.dart'), hasLength(1), reason: 'AppEditableText 안의 EditableText 하나');
  });

  group('검사 자체(가짜 파일로 — 허용 파일 안의 새 읽기·주석에만 남은 읽기·문자열 속 //를 잡는지)', () {
    const allowed = {'lib/a.dart': (1, '시험')};

    test('허용 목록 밖 파일의 읽기는 하나라도 실패', () {
      final p = _realClockProblems({
        'lib/a.dart': ['final t = DateTime.now();'],
        'lib/b.dart': ['final s = Stopwatch()..start();', 'final u = DateTime.timestamp();', 'final v = Timeline.now;'],
      }, allowed);
      expect(p, hasLength(3));
      expect(p.every((x) => x.startsWith('lib/b.dart:')), isTrue, reason: p.join('\n'));
    });

    test('허용 파일 안에 읽기가 하나 더 들면 실패(파일째 빼 주지 않음)', () {
      final p = _realClockProblems({
        'lib/a.dart': ['final t = DateTime.now();', 'int hour() => DateTime.now().hour;'],
      }, allowed);
      expect(p, hasLength(1));
      expect(p.single, contains('2곳(허용 1곳)'));
      expect(p.single, contains('lib/a.dart:2:'));
    });

    test('한 줄에 둘이면 둘로 센다', () {
      final p = _realClockProblems({
        'lib/a.dart': ['final d = DateTime.now().difference(DateTime.now());'],
      }, allowed);
      expect(p.single, contains('2곳(허용 1곳)'));
    });

    test('코드에서는 없어지고 주석에만 남으면 낡은 목록으로 실패', () {
      final p = _realClockProblems({
        'lib/a.dart': ['// 예전에는 DateTime.now()를 읽었다', 'final t = AppClock.now(); /// DateTime.now 대신'],
      }, allowed);
      expect(p.single, contains('0곳(허용 1곳)'));
    });

    test('허용 파일이 없어지면 실패', () {
      expect(_realClockProblems({}, allowed).single, contains('파일이 없음'));
    });

    test('정확히 같으면 통과', () {
      expect(_realClockProblems({'lib/a.dart': ['final t = DateTime.now(); // 실제 시계']}, allowed), isEmpty);
    });

    test('문자열 안의 //는 주석이 아님(주소 뒤의 코드도 본다) · 여러 줄 문자열 · 날 문자열', () {
      final code = _codeLines([
        "final u = Uri.parse('https://x.kr'); final t = DateTime.now();",
        'final s = """',
        '  // 문자열 안',
        '""".length; // 주석',
        r"final r = r'C:\a\' + '//'; // 끝",
        "final e = 'it\\'s //'; final n = 1; // 끝",
      ]);
      expect(code[0], contains('DateTime.now()'));
      expect(code[2], contains('// 문자열 안'));
      expect(code[3], isNot(contains('주석')));
      expect(code[4], isNot(contains('끝')));
      expect(code[4], contains("'//'"));
      expect(code[5], contains('final n = 1;'));
      expect(code[5], isNot(contains('끝')));
    });
  });
}
