// A4 로그아웃(명세 §7 A4, 웹 features/auth/account-sheet.tsx logout). 설정 전체 화면(features/settings — 계정 묶음)의 [로그아웃]이 부른다.
// - 소셜 수단이 있으면(/api/session methods가 비어 있지 않음 — 다시 로그인할 수 있음) 확인 없이 바로 signOut()(웹과 같음).
//   실패하면 토스트 + error 햅틱.
// - 닉네임 계정(methods가 비어 있음 — 다시 들어올 수단이 없음)은 막아 세운다(2026-12-10 주인 결정: 계속 막고, 로그인 수단을 붙이게 민다):
//   ① '다시 들어올 수 없어요' 시트(내용 높이): 제목 · 보조 · 지금 계정의 기록 카드(저장한 장소 n개 · 여행 m개 — 캐시에 있고 0보다 큰 것만,
//      2단 보조 줄과 같은 규칙 signOutLosses. 하나도 없으면 카드 없이 '이 계정의 기록')
//      · 안내 '로그인을 연결하고 로그아웃하면 언제든 다시 들어올 수 있어요' · [Apple로 계속하기] · [Google로 계속하기](주 길)
//      · [로그아웃 안 함](보조, L) · 아래 글자 [그래도 로그아웃](danger 색). 바깥 누름·끌기 = 로그아웃 안 함.
//      (서버가 켜 둔 로그인만 — providers. 하나도 없으면 안내·소셜 버튼 없이 [로그아웃 안 함]이 주 버튼)
//      소셜: 지금 계정에 그 로그인을 붙임(features/auth/social_login.dart — 409·503·401은 토스트, 시트는 그대로) → 붙으면 시트가 닫히고
//      확인 없이 signOut()(이제 다시 들어올 수 있으므로 소셜 계정과 같음). 단 linked false(서버 세션이 이미 끊겨 서버가 그 로그인의
//      계정으로 들여보냄)면 로그아웃하지 않고 '로그인이 풀려 있어서 … 새로 들어왔어요' + 시트만 닫음.
//   ② [그래도 로그아웃] → ConfirmSheet '정말 로그아웃할까요?'(잃는 기록을 한 번 더) [취소] [로그아웃](danger) → 기다림(시트를 먼저 닫지 않음)
//      → signOut(). 성공하면 §4.8 순서대로 열린 시트가 모두 닫히고 /onboarding + 토스트 '로그아웃했어요'(signOutUiProvider — app.dart).
// 문구는 copy/sign_out_copy.dart · copy/social_copy.dart.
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
import '../../ui/widgets/social_button.dart';
import '../../copy/social_copy.dart' show socialContinue, socialRelogText;
import '../../ui/widgets/toast.dart';
import 'social_login.dart';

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

/// 막아 세우는 시트의 결과
enum SignOutChoice {
  /// 로그아웃 안 함(버튼·바깥 누름·끌기)
  keep,

  /// [그래도 로그아웃] → 2단 확인으로
  anyway,

  /// 소셜 로그인을 붙임 → 확인 없이 로그아웃
  linked,
}

/// 로그아웃(닉네임 계정이면 막아 세우는 2단 확인). 로그아웃했으면 true.
Future<bool> confirmSignOut(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final actions = container.read(actionsProvider);
  if (hasSocialMethod(container.read(sessionProvider).methods)) {
    return runAction(context, actions.signOut, successHaptic: null);
  }
  final counts = accountCountsOf(container);
  final choice = await showSignOutGuard(context, counts: counts);
  if (!context.mounted) return false;
  switch (choice) {
    case SignOutChoice.keep:
      return false;
    case SignOutChoice.linked:
      return runAction(context, actions.signOut, successHaptic: null);
    case SignOutChoice.anyway:
      return showConfirmSheet(
        context,
        title: kSignOutFinalTitle,
        sub: signOutFinalSub(saves: counts.saves, trips: counts.trips),
        confirm: kSignOutConfirm,
        danger: true,
        onConfirm: actions.signOut,
      );
  }
}

/// ① 막아 세우는 시트. 바깥 누름·끌기는 keep.
Future<SignOutChoice> showSignOutGuard(BuildContext context, {required AccountCounts counts}) async {
  final r = await showSheet<SignOutChoice>(
    context,
    height: const SheetHeight.content(),
    semanticsLabel: kSignOutGuardTitle,
    builder: (context) => SignOutGuardBody(
      counts: counts,
      onKeep: () => SheetScope.close<SignOutChoice>(context, SignOutChoice.keep),
      onAnyway: () => SheetScope.close<SignOutChoice>(context, SignOutChoice.anyway),
      onLinked: () => SheetScope.close<SignOutChoice>(context, SignOutChoice.linked),
    ),
  );
  return r ?? SignOutChoice.keep;
}

/// ① 시트 안(갤러리·시험이 그대로 그려 볼 수 있게 공개). 구성이 고정이라 높이가 출렁이지 않는다(기다림은 누른 버튼 안의 점 세 개).
class SignOutGuardBody extends StatefulWidget {
  const SignOutGuardBody({super.key, required this.counts, required this.onKeep, required this.onAnyway, this.onLinked});

  final AccountCounts counts;
  final VoidCallback onKeep;
  final VoidCallback onAnyway;

  /// 소셜 로그인을 붙였을 때(없으면 소셜 버튼을 그리지 않음 — 갤러리)
  final VoidCallback? onLinked;

  @override
  State<SignOutGuardBody> createState() => _SignOutGuardBodyState();
}

class _SignOutGuardBodyState extends State<SignOutGuardBody> {
  SocialProvider? _busy;

  Future<void> _link(SocialProvider p) async {
    if (_busy != null) return;
    setState(() => _busy = p);
    NativeLoginResult? r;
    try {
      r = await runSocialLogin(context, p);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    if (r == null || !mounted) return;
    if (r.linked) {
      widget.onLinked?.call();
      return;
    }
    // linked false: 서버 세션이 이미 끊겨 있어 서버가 연결 대신 그 로그인의 계정으로 들여보냄(이 기기 계정이 바뀜, 세션은 반영됨).
    // 그 계정을 바로 로그아웃시키지 않는다 — 알리고 시트만 닫는다.
    toast(socialRelogText(p.wire), tone: ToastTone.info);
    widget.onKeep();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final counts = widget.counts;
    final idle = _busy == null;
    final available = widget.onLinked == null ? const <SocialProvider>[] : availableSocial(ProviderScope.containerOf(context).read(sessionProvider));
    // 2단 보조 줄과 같은 규칙(signOutLosses — 0보다 큰 것만): 새로 만든 빈 계정에 '0개'를 잃는다고 보이지 않게
    final rows = signOutLosses(saves: counts.saves, trips: counts.trips);
    Widget social(SocialProvider p) => SocialButton(
          p.wire,
          label: socialContinue(p.wire),
          loading: _busy == p,
          onPressed: idle ? () => _link(p) : null,
        );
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
            if (available.isNotEmpty) ...[
              const SizedBox(height: T.s5),
              Text(TripinText.keepAll(kSignOutLinkLead), style: t.captionStrong.copyWith(color: c.text1)),
              for (final p in available) ...[const SizedBox(height: T.s2), social(p)],
              const SizedBox(height: T.s2),
            ] else
              const SizedBox(height: T.s6),
            TButton(kSignOutKeep, tone: available.isNotEmpty ? TButtonTone.secondary : TButtonTone.primary, full: true, onPressed: idle ? widget.onKeep : null),
            const SizedBox(height: T.s1),
            Center(child: TTextButton(kSignOutAnyway, color: c.danger, onPressed: idle ? widget.onAnyway : null)),
          ],
        ),
      ),
    );
  }
}
