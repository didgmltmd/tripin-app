// 모든 시험의 앞단(명세 §10.7): Pretendard 네 굵기를 FontLoader로 읽어 골든·위젯 시험이 실제 글꼴로 그리게 한다.
// - 일본어: C:\Windows\Fonts\YuGothM.ttc가 있으면 'Hiragino Sans' 이름으로 함께 읽음(없으면 건너뜀) — JaText·TripinText.ja가 씀.
// - 한국어 한자 대체: malgun.ttf가 있으면 'Apple SD Gothic Neo' 이름으로(앱 기본 fontFamilyFallback 첫 이름) — Pretendard에 없는 글자만.
// 바인딩을 여기서 초기화하지 않는다(test/live가 HttpOverrides를 쓰므로). 글꼴은 파일에서 바로 읽는다.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';

import 'support/clock.dart';

Future<ByteData> _bytes(String path) async => ByteData.sublistView(Uint8List.fromList(await File(path).readAsBytes()));

Future<void> _loadFonts() async {
  final pre = FontLoader('Pretendard');
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
    final f = 'assets/fonts/Pretendard-$w.otf';
    if (File(f).existsSync()) pre.addFont(_bytes(f));
  }
  await pre.load();
  const ja = r'C:\Windows\Fonts\YuGothM.ttc';
  if (File(ja).existsSync()) {
    await (FontLoader('Hiragino Sans')..addFont(_bytes(ja))).load();
  }
  const ko = r'C:\Windows\Fonts\malgun.ttf';
  if (File(ko).existsSync()) {
    await (FontLoader('Apple SD Gothic Neo')..addFont(_bytes(ko))).load();
  }
}

/// 실서버 시험(test/live, --dart-define=TRIPIN_LIVE=1)인지 — live_harness.dart의 kLive와 같은 조건
const _live = String.fromEnvironment('TRIPIN_LIVE') == '1' || bool.fromEnvironment('TRIPIN_LIVE');

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await _loadFonts();
  // 시계: 화면이 읽는 '지금'을 2026-12-08 12:00에 고정(위젯 시험 안에서는 가짜 시간만큼 흐름) — 날짜에 기대는 골든이 날마다 깨지지 않게.
  // 실서버 시험은 서버가 준 실제 시각과 비교하므로 실제 시계 그대로.
  if (!_live) installTestClock();
  // 지도 타일: 시험은 네트워크에 나가지 않는다(여행 상세·장소 지도가 생기며 HTTP 400 오류가 보고되던 것, I 통합).
  // 가짜 타일이 필요한 시험은 자기 setUp에서 PaperTileProvider.debugFetch = fakeTile 로 덮어쓴다(이 setUp이 먼저 돈다).
  setUp(() => PaperTileProvider.debugFetch ??= (_) async => throw StateError('시험: 타일 없음'));
  await testMain();
}
