// A4 로그아웃(명세 §7 A4, 웹 features/auth/account-sheet.tsx logout). 설정 전체 화면(features/settings — 계정 묶음)의 [로그아웃]이 부른다.
// - 소셜 수단이 있으면(/api/session methods가 비어 있지 않음 — 다시 로그인할 수 있음) 확인 없이 바로 signOut()(웹과 같음).
//   실패하면 토스트 + error 햅틱.
// - 닉네임 계정(methods가 비어 있음 — 다시 들어올 수단이 없음. 인스타 연결은 아직 되찾기 수단이 아님, 백엔드 #86 전까지)은 막아 세운다:
//   ① '다시 들어올 수 없어요' 시트(내용 높이): 제목 · 보조 · 지금 계정의 기록 카드(저장한 장소 n개 · 여행 m개 — 캐시에 있고 0보다 큰 것만,
//      2단 보조 줄과 같은 규칙 signOutLosses. 하나도 없으면 카드 없이 '이 계정의 기록')
//      · 기본 = [로그아웃 안 함](주, L) · 아래 글자 [그래도 로그아웃](danger 색). 바깥 누름·끌기 = 로그아웃 안 함.
//   ② [그래도 로그아웃] → ConfirmSheet '정말 로그아웃할까요?'(잃는 기록을 한 번 더) [취소] [로그아웃](danger) → 기다림(시트를 먼저 닫지 않음)
//      → signOut(). 성공하면 §4.8 순서대로 열린 시트가 모두 닫히고 /onboarding + 토스트 '로그아웃했어요'(signOutUiProvider — app.dart).
// 문구는 copy/sign_out_copy.dart.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/sign_out_copy.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/sheets/confirm_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/run_action.dart';

export '../../copy/sign_out_copy.dart';

/// 다시 로그인할 수단(소셜 로그인)이 있는지. methods는 서버 identities의 provider 목록이라 닉네임 계정은 비어 있다.
/// 'nickname'은 수단으로 치지 않는다(예전 응답 모양).
bool hasSocialMethod(List<String> methods) => methods.any((m) => m.trim().isNotEmpty && m != 'nickname');

/// 지금 계정의 기록 수(캐시에 있는 것만 — 모르면 null)
typedef AccountCounts = ({int? saves, int? trips});

AccountCounts accountCountsOf(ProviderContainer container) {
  final cache = container.read(cacheProvider);
  return (saves: cache.peek<List<Save>>(ResKey.saves)?.length, trips: cache.peek<List<Trip>>(ResKey.trips)?.length);
}

/// 로그아웃(닉네임 계정이면 막아 세우는 2단 확인). 로그아웃했으면 true.
Future<bool> confirmSignOut(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final actions = container.read(actionsProvider);
  if (hasSocialMethod(container.read(sessionProvider).methods)) {
    return runAction(context, actions.signOut, successHaptic: null);
  }
  final counts = accountCountsOf(container);
  final anyway = await showSignOutGuard(context, counts: counts);
  if (!anyway || !context.mounted) return false;
  return showConfirmSheet(
    context,
    title: kSignOutFinalTitle,
    sub: signOutFinalSub(saves: counts.saves, trips: counts.trips),
    confirm: kSignOutConfirm,
    danger: true,
    onConfirm: actions.signOut,
  );
}

/// ① 막아 세우는 시트. [그래도 로그아웃]이면 true, [로그아웃 안 함]·바깥 누름·끌기면 false.
Future<bool> showSignOutGuard(BuildContext context, {required AccountCounts counts}) async {
  final r = await showSheet<bool>(
    context,
    height: const SheetHeight.content(),
    semanticsLabel: kSignOutGuardTitle,
    builder: (context) => SignOutGuardBody(
      counts: counts,
      onKeep: () => SheetScope.close<bool>(context, false),
      onAnyway: () => SheetScope.close<bool>(context, true),
    ),
  );
  return r ?? false;
}

/// ① 시트 안(갤러리·시험이 그대로 그려 볼 수 있게 공개). 구성이 고정이라 높이가 출렁이지 않는다.
class SignOutGuardBody extends StatelessWidget {
  const SignOutGuardBody({super.key, required this.counts, required this.onKeep, required this.onAnyway});

  final AccountCounts counts;
  final VoidCallback onKeep;
  final VoidCallback onAnyway;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    // 2단 보조 줄과 같은 규칙(signOutLosses — 0보다 큰 것만): 새로 만든 빈 계정에 '0개'를 잃는다고 보이지 않게
    final rows = signOutLosses(saves: counts.saves, trips: counts.trips);
    return SheetDragArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(T.s5, T.s6 + T.s1, T.s5, T.s1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(kSignOutGuardTitle, style: t.title2.copyWith(color: c.text1))),
            const SizedBox(height: T.s2),
            Text(TripinText.keepAll(signOutGuardSub(withCounts: rows.isNotEmpty)), style: t.body2.copyWith(color: c.text2)),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: T.s4),
              DecoratedBox(
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s1),
                  child: Column(
                    children: [
                      for (final r in rows)
                        MergeSemantics(
                          child: SizedBox(
                            height: T.tap,
                            child: Row(
                              children: [
                                Expanded(child: Text(r.label, style: t.body2.copyWith(color: c.text2))),
                                Text(signOutCountText(r.count), style: TripinText.tabular(t.body2Strong.copyWith(color: c.text1))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: T.s6),
            TButton(kSignOutKeep, full: true, onPressed: onKeep),
            const SizedBox(height: T.s1),
            Center(child: TTextButton(kSignOutAnyway, color: c.danger, onPressed: onAnyway)),
          ],
        ),
      ),
    );
  }
}
