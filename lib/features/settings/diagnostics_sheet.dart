// 설정 > 개발 > 진단(시험 빌드만 — Env.diagnostics, util/diag_log.dart). 실기기에서만 나는 문제의 원인을 잡으려고 지금 상태와 최근 기록을
// 글로 보여 주고 [복사]로 붙여 보내게 한다(2026-12-09 빌드 2 보고 (a) 키보드가 따라옴 · (b) 장소 목록이 실시간으로 안 바뀜).
// - 세션: 사용자 번호·닉네임·로그인 수단·인스타 연결 수(서버 DB의 사용자와 맞춰 보려고)
// - 폴링: 앱 앞/뒤 · 401 멈춤, 키·과제마다 마지막 회차(시각·결과)·마지막 응답(시각·건수)·마지막 오류·결과별 횟수(data/poll/poller.dart PollStat)
// - 최근 기록: 폴링 결과가 바뀐 때·반영·오류, 키보드 오르내림, 글 입력 포커스, 라우트 바뀜(최근 것이 위)
// 글은 diagnosticsText(순수 함수 — 시험이 그대로 잰다)가 만든다. 시트는 기록이 더해지면 다시 그린다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/diag_copy.dart';
import '../../data/poll/poller.dart';
import '../../data/providers.dart';
import '../../platform/share.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/toast.dart';
import '../../util/diag_log.dart';

/// 진단 글 전체(세션 → 폴링 → 최근 기록, 최근 것이 위)
String diagnosticsText({
  required SessionState session,
  required List<PollStat> stats,
  required bool foreground,
  required bool halted,
  required List<DiagEvent> events,
}) {
  String t(DateTime? at) => at == null ? '-' : diagTime(at);
  final b = StringBuffer();
  final user = session.user;
  b.writeln('[$kDiagSession]');
  b.writeln(user == null
      ? kDiagNoUser
      : '#${user.id} ${user.nickname} · methods ${session.methods} · ig ${session.links.length} · ${session.status.name}');
  b.writeln();
  b.writeln('[$kDiagPoll] ${foreground ? kDiagForeground : kDiagBackground}${halted ? ' · $kDiagHalted' : ''}');
  if (stats.isEmpty) b.writeln(kDiagNoKeys);
  for (final s in stats) {
    final counts = [for (final r in PollResult.values) if ((s.counts[r] ?? 0) > 0) '${r.label} ${s.counts[r]}'].join(' · ');
    b.writeln('${s.name}: ${t(s.at)} ${s.result?.label ?? '-'}');
    b.writeln('  받음 ${t(s.fetchedAt)}${s.size != null ? ' ${s.size}건' : ''} · 오류 ${s.error == null ? '-' : '${t(s.errorAt)} ${s.error}'}');
    if (counts.isNotEmpty) b.writeln('  $counts');
  }
  b.writeln();
  b.writeln('[$kDiagEvents]');
  if (events.isEmpty) b.writeln(kDiagNoEvents);
  for (final e in events.reversed) {
    b.writeln('${diagTime(e.at)} ${e.tag} ${e.text}');
  }
  return b.toString().trimRight();
}

/// 진단 시트를 연다(설정 > 개발 > 진단)
Future<void> openDiagnostics(BuildContext context) async {
  await showSheet<void>(
    context,
    height: const SheetHeight.fraction(0.85),
    semanticsLabel: kDiagTitle,
    builder: (context) => const DiagnosticsBody(),
  );
}

/// 시트 안(기록이 더해지면 다시 그림)
class DiagnosticsBody extends ConsumerWidget {
  const DiagnosticsBody({super.key});

  String _text(WidgetRef ref) {
    final poller = ref.read(pollerProvider);
    return diagnosticsText(
      session: ref.read(sessionProvider),
      stats: poller.stats,
      foreground: poller.foreground,
      halted: poller.halted,
      events: DiagLog.events,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    ref.watch(sessionProvider);
    return AppSheetBody(
      title: kDiagTitle,
      body: (context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(kDiagSub, style: t.body2.copyWith(color: c.text2)),
            const SizedBox(height: T.s4),
            ValueListenableBuilder<int>(
              valueListenable: DiagLog.changes,
              builder: (context, _, _) => Text(_text(ref), style: TripinText.tabular(t.caption.copyWith(color: c.text1))),
            ),
          ],
        ),
      ),
      footer: CtaBar(
        topLine: false,
        children: [
          TButton(
            kDiagCopy,
            full: true,
            onPressed: () async {
              final ok = await copyText(_text(ref));
              if (ok) toast(kDiagCopied, tone: ToastTone.success);
            },
          ),
        ],
      ),
    );
  }
}
