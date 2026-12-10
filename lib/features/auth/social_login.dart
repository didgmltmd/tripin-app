// 소셜 로그인·연결 한 번(로그인 시트·설정 '로그인 수단'·로그아웃 막아 세우기가 함께 씀):
// 기기 SDK 토큰(platform/native_auth.dart) → POST /auth/:provider/native(actions.nativeLogin) → 세션·캐시 반영(actions.adoptSession).
// - 로그아웃 상태: 그 로그인의 계정으로 들어감(처음이면 새 계정) — linked false.
// - 로그인 상태: 지금 계정에 그 로그인을 붙임 — linked true. 이미 다른 계정 것이면 409 → '이 ○○ 계정은 이미 다른 트리핀 계정에 연결돼 있어요'.
// - 실패 알림은 여기 한 곳: 사용자가 SDK 창을 닫음 = 조용히 · SDK 못 씀/실패 = 토스트 · 서버 503(설정 없음)·401(토큰 거절)·502 = 서버 문구 토스트.
//   모두 error 햅틱. 성공 햅틱(success)도 여기서 — 부른 쪽은 결과(null = 아무 일 없음)만 보고 시트를 닫거나 토스트를 낸다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/social_copy.dart';
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/native_auth.dart';
import '../../ui/widgets/toast.dart';

export '../../platform/native_auth.dart' show SocialProvider;

/// 소셜 로그인·연결을 한 번 한다. 성공하면 서버 결과, 취소·실패면 null(실패는 이미 알림).
Future<NativeLoginResult?> runSocialLogin(BuildContext context, SocialProvider p) =>
    runSocialLoginWith(ProviderScope.containerOf(context, listen: false), p);

/// [runSocialLogin]의 본체(context 없이 — 시험·시트 안에서)
Future<NativeLoginResult?> runSocialLoginWith(ProviderContainer container, SocialProvider p) async {
  final NativeCredential cred;
  try {
    cred = await container.read(nativeAuthProvider).credential(p);
  } on NativeAuthException catch (e) {
    if (e.kind == NativeAuthFailure.cancelled) return null;
    _fail(e.kind == NativeAuthFailure.unavailable ? socialUnavailableText(p.wire) : kSocialFailedText);
    return null;
  }
  try {
    final r = await container.read(actionsProvider).nativeLogin(p.wire, cred.body);
    Haptics.success();
    return r;
  } on ApiError catch (e) {
    if (isQuietError(e)) return null;
    _fail(e.status == 409 ? socialTakenText(p.wire) : errorText(e));
    return null;
  }
}

void _fail(String text) {
  toast(text, tone: ToastTone.error);
  Haptics.error();
}
