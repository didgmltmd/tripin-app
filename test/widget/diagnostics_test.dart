// 시험 빌드 진단(util/diag_log.dart · data/poll/poller.dart PollStat · platform/keyboard_diag.dart · 설정 > 개발 > 진단).
// 실기기 TestFlight 빌드 2 보고 (a) 가입 뒤 키보드가 따라옴 · (b) 장소 목록이 실시간으로 안 바뀜은 위젯 시험으로 재현되지 않아(원인 미확인)
// 다음 시험 빌드에서 원인을 잡을 기록을 남긴다. 이 시험은 기록이 제대로 남고 보이는지만 지킨다:
// - 기본(개발 빌드 — Env.diagnostics false)이면 설정에 '진단' 줄이 없고 아무것도 쌓지 않음
// - 켜면: 설정 > 개발 > 진단 → 세션(사용자 번호)·폴링(키마다 마지막 회차·건수)·최근 기록 → [복사]
// - 가입 → 연결 화면 흐름의 키보드·포커스·라우트 순서가 남음(주소는 경로만 — 질의 문자열의 토큰은 남기지 않음)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/config/env.dart';
import 'package:tripin/copy/diag_copy.dart';
import 'package:tripin/data/poll/poller.dart';
import 'package:tripin/data/session_controller.dart';
import 'package:tripin/features/settings/diagnostics_sheet.dart';
import 'package:tripin/features/settings/settings_copy.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/toast.dart';
import 'package:tripin/util/diag_log.dart';

import '../support/app_harness.dart';
import 'w1_helpers.dart';

/// 설정 전체가 한 번에 그려지는 키 큰 화면
const _tall = Size(390, 2600);

void main() {
  tearDown(() {
    DiagLog.debugEnabled = null;
    DiagLog.clear();
  });

  test('기본은 TestFlight(beta) 빌드만 켬 — 시험·개발 빌드(dev)는 꺼짐', () {
    expect(Env.flavor, 'dev');
    expect(Env.diagnostics, isFalse);
    expect(DiagLog.enabled, isFalse);
    DiagLog.add('poll', '꺼져 있으면 쌓지 않음');
    expect(DiagLog.events, isEmpty);
  });

  test('주소는 경로만(질의 문자열 — 링크·초대 토큰 — 은 남기지 않음) · 시각은 밀리초까지', () {
    expect(diagPath(Uri.parse('/link?t=SECRET')), '/link?…');
    expect(diagPath(Uri.parse('/connect')), '/connect');
    expect(diagPath(null), '-');
    expect(diagTime(DateTime(2026, 12, 9, 1, 35, 7, 42)), '01:35:07.042');
  });

  test('기록은 최근 capacity건만 남김', () {
    DiagLog.debugEnabled = true;
    for (var i = 0; i < DiagLog.capacity + 5; i++) {
      DiagLog.add('poll', '$i');
    }
    expect(DiagLog.events, hasLength(DiagLog.capacity));
    expect(DiagLog.events.first.text, '5');
    expect(DiagLog.events.last.text, '${DiagLog.capacity + 4}');
  });

  test('진단 글: 세션 → 폴링(키마다 마지막 회차·받은 건수·마지막 오류·횟수) → 최근 기록(최근 것이 위)', () {
    final s = PollStat('saves')
      ..at = DateTime(2026, 12, 9, 1, 36, 0, 100)
      ..result = PollResult.skipEditing
      ..fetchedAt = DateTime(2026, 12, 9, 1, 35, 56)
      ..size = 0
      ..errorAt = DateTime(2026, 12, 9, 1, 35, 40)
      ..error = 'ApiError 0 server · FormatException: x';
    s.counts[PollResult.same] = 3;
    s.counts[PollResult.skipEditing] = 7;
    final text = diagnosticsText(
      session: const SessionState(user: User(id: 42, nickname: '새 친구')),
      stats: [s],
      foreground: true,
      halted: false,
      events: [
        DiagEvent(DateTime(2026, 12, 9, 1, 35, 1), 'route', 'root push A'),
        DiagEvent(DateTime(2026, 12, 9, 1, 35, 2), 'kb', 'B'),
      ],
    );
    expect(text, contains('#42 새 친구'));
    expect(text, contains('[$kDiagPoll] $kDiagForeground'));
    expect(text, contains('saves: 01:36:00.100 $kPollSkipEditing'));
    expect(text, contains('받음 01:35:56.000 0건 · 오류 01:35:40.000 ApiError 0 server · FormatException: x'));
    expect(text, contains('$kPollSame 3 · $kPollSkipEditing 7'));
    expect(text.indexOf('01:35:02.000 kb B'), lessThan(text.indexOf('01:35:01.000 route root push A')));
    final empty = diagnosticsText(session: const SessionState(), stats: const [], foreground: false, halted: true, events: const []);
    expect(empty, contains(kDiagNoUser));
    expect(empty, contains('$kDiagBackground · $kDiagHalted'));
    expect(empty, contains(kDiagNoKeys));
    expect(empty, contains(kDiagNoEvents));
  });

  testWidgets('꺼져 있으면(개발·스토어 빌드) 설정에 진단 줄 없음', (tester) async {
    await pumpApp(tester, size: _tall);
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    await settle(tester);
    expect(find.text(kGalleryLabel), findsOneWidget);
    expect(find.text(kDiagLabel), findsNothing);
  });

  testWidgets('켜면: 설정 > 개발 > 진단 → 세션·폴링(장소 키)·최근 기록 → [복사]', (tester) async {
    DiagLog.debugEnabled = true;
    final app = await pumpApp(tester, size: _tall);
    // 장소 화면이 4초 폴링을 한 바퀴 돌게
    await tester.pump(const Duration(milliseconds: 4100));
    await tester.pump();
    final saves = app.api.serverSaves.length;
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    await settle(tester);
    expect(find.text(kDiagLabel), findsOneWidget);
    await tester.tap(find.text(kDiagLabel));
    await settle(tester);
    expect(find.byType(DiagnosticsBody), findsOneWidget);
    final shown = tester.widget<Text>(find.descendant(of: find.byType(DiagnosticsBody), matching: find.textContaining('[$kDiagSession]'))).data!;
    expect(shown, contains('#1 지우'));
    expect(shown, contains('saves: '));
    expect(shown, contains('$saves건'));
    final clip = mockClipboard(tester);
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text(kDiagCopy)));
    await tester.pump();
    expect(clip.value, startsWith('[$kDiagSession]'));
    expect(clip.value, contains('saves: '));
    expect(ToastController.instance.currentText, kDiagCopied);
  });

  testWidgets('가입 → 연결 화면: 포커스가 풀린 뒤 시트가 닫히고 연결 화면이 올라온 순서가 경로·키보드와 함께 남음', (tester) async {
    DiagLog.debugEnabled = true;
    final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
    await tester.tap(find.text('시작하기'));
    await settle(tester);
    await chooseNickname(tester);
    await tester.enterText(find.byType(EditableText), '새 친구');
    await tester.pump();
    DiagLog.clear();
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await settle(tester);
    expect(app.location, '/connect?from=start');
    final lines = [for (final e in DiagLog.events) '${e.tag} ${e.text}'];
    final blur = lines.indexWhere((l) => l.startsWith('focus $kDiagTextBlur'));
    final pop = lines.indexWhere((l) => l.startsWith('route root pop FloatingSheetRoute'));
    final toConnect = lines.indexWhere((l) => l.startsWith('route root push') && l.contains(' /connect · '));
    expect(blur, greaterThanOrEqualTo(0), reason: lines.join('\n'));
    expect(pop, greaterThan(blur), reason: '포커스를 먼저 풀고 시트를 닫음\n${lines.join('\n')}');
    expect(toConnect, greaterThan(pop), reason: '연결 화면 라우트 이름(경로만)\n${lines.join('\n')}');
    expect(lines[pop], contains(kDiagFocusNone));
    expect(lines.where((l) => l.contains('from=start')), isEmpty, reason: '질의 문자열은 남기지 않음');
  });
}
