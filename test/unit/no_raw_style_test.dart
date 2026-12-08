// 금지 검사(명세 §2.4·§10.2): 화면 파일(lib/features/**)에 날 색·날 글자 크기·Material Colors가 0건,
// lib/** 전체에 BackdropFilter·ImageFilter.blur·withOpacity(폐기 예정) 0건. lib/ui/theme/는 색 정의 자리라 날 색 검사에서 뺀다.
// lib/** 전체에 DateTime.now·DateTime.timestamp 직접 사용 0건 — '지금'은 앱 시계 하나(lib/util/clock.dart AppClock)에서 읽는다
// (시험이 고정 시각을 넣는 한 곳. 화면이 직접 읽으면 날마다 골든이 깨진다). 실제 시계가 맞는 곳만 아래 허용 목록에 이유와 함께 둔다.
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

/// 실제 시계를 직접 읽어도 되는 곳(화면에 보이는 날짜·시간 창과 무관) → 이유
const _realClock = {
  'lib/util/clock.dart': '앱 시계 자체(앱에서는 실제 시계, 시험은 고정 시각으로 바꿔 끼움)',
  'lib/data/api/api_client.dart': '쿠키 만료 — 서버가 준 실제 시각(Expires)과 비교',
  'lib/data/cache/disk_cache.dart': '디스크 응답 캐시에 남기는 저장 시각',
  'lib/data/cache/resource_cache.dart': '메모리 캐시 수명(gcTime) 재기',
  'lib/ui/map/paper_tile_provider.dart': '타일 디스크 캐시 — 파일 수정 시각(OS 실제 시계)과 비교(시험은 TileFetch.clock)',
  'lib/ui/reel/session_image.dart': '이미지 받기 실패 기억(5분 뒤 다시 시도) — 네트워크 재시도 간격',
  'lib/app/deep_links.dart': '플랫폼이 처음 링크를 다시 보내는 10초 창 — 플랫폼 쪽 실제 시간',
};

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

  test('lib/**: DateTime.now·DateTime.timestamp 직접 사용 0건(앱 시계 AppClock으로 — 허용 목록 제외)', () {
    final now = RegExp(r'DateTime\.(now|timestamp)\b');
    final hits = _hits(_dart('lib').where((f) => !_realClock.containsKey(_rel(f))), [now]);
    expect(hits, isEmpty, reason: '화면·모델·포매터의 지금은 AppClock.now()로(실제 시계가 맞으면 _realClock에 이유와 함께):\n${hits.join('\n')}');
    // 허용 목록이 낡지 않게: 목록의 파일이 더는 실제 시계를 읽지 않으면 목록에서 뺀다
    for (final p in _realClock.keys) {
      final f = File(p);
      expect(f.existsSync() && now.hasMatch(f.readAsStringSync()), isTrue, reason: '$p는 더 이상 DateTime.now를 쓰지 않음 → 허용 목록에서 빼기');
    }
  });
}
