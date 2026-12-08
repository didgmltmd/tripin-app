// A4 로그아웃 확인 틀(명세 §7 A4, 웹 features/auth/account-sheet.tsx logout). 설정 전체 화면(features/settings — 계정 묶음)의 [로그아웃]이 부른다.
// - 닉네임 계정(소셜 수단 없음)이면 ConfirmSheet('로그아웃할까요?' / '닉네임 계정은 로그아웃하면 다시 들어올 수 없어요.' /
//   [로그아웃](danger) [취소]) → [로그아웃] 기다림(시트를 먼저 닫지 않음) → signOut().
//   signOut이 성공하면 §4.8 순서대로 열린 시트가 모두 닫히고 /onboarding + 토스트 '로그아웃했어요'(signOutUiProvider — app.dart).
// - 소셜 수단이 있으면 확인 없이 바로 signOut()(웹과 같음). 실패하면 토스트 + error 햅틱.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../ui/sheets/confirm_sheet.dart';
import '../../ui/widgets/run_action.dart';

const kSignOutTitle = '로그아웃할까요?';
const kSignOutSub = '닉네임 계정은 로그아웃하면 다시 들어올 수 없어요.';
const kSignOutConfirm = '로그아웃';

/// 소셜 로그인 수단이 있는지(웹 hasSocial)
bool hasSocialMethod(List<String> methods) => methods.any((m) => m == 'kakao' || m == 'google');

/// 로그아웃(필요하면 확인 시트). 로그아웃했으면 true.
Future<bool> confirmSignOut(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final actions = container.read(actionsProvider);
  if (hasSocialMethod(container.read(sessionProvider).methods)) {
    return runAction(context, actions.signOut, successHaptic: null);
  }
  return showConfirmSheet(
    context,
    title: kSignOutTitle,
    sub: kSignOutSub,
    confirm: kSignOutConfirm,
    danger: true,
    onConfirm: actions.signOut,
  );
}
