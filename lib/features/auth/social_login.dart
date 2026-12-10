// 소셜 로그인·연결 한 번(로그인 시트·설정 '로그인 수단'·로그아웃 막아 세우기가 함께 씀):
// 기기 SDK 토큰(platform/native_auth.dart) → POST /auth/:provider/native(actions.nativeLogin) → 세션·캐시 반영(actions.adoptSession).
// - 로그아웃 상태: 그 로그인의 계정으로 들어감(처음이면 새 계정) — linked false.
// - 로그인 상태: 지금 계정에 그 로그인을 붙임 — linked true. 이미 다른 계정 것이면 409 → '이 ○○ 계정은 이미 다른 트리핀 계정에 연결돼 있어요'.
// - 실패 알림은 여기 한 곳: 사용자가 SDK 창을 닫음 = 조용히 · SDK 못 씀/실패 = 토스트 · 서버 503(설정 없음)·401(토큰 거절)·502 = 서버 문구 토스트.
//   모두 error 햅틱. SDK·플랫폼 채널이 뜻밖의 예외를 던져도 여기서 '로그인을 마치지 못했어요'로 끝낸다(버튼이 기다림으로 굳지 않게).
//   성공 햅틱(success)도 여기서 — 부른 쪽은 결과(null = 아무 일 없음)만 보고 시트를 닫거나 토스트를 낸다.
// - linked: 로그인 상태에서 부른 곳(설정·로그아웃 막아 세우기)은 linked가 true일 때만 '붙었다'고 본다. false면 서버 세션이 이미 끊겨 있어
//   서버가 그 로그인의 계정으로 들여보낸 것(이 기기 계정이 바뀜) — 앞 계정을 로그아웃시키지 않고 socialRelogText로 알린다.
// - 서버가 켜지 않은 로그인(GET /session providers의 그 값이 false)은 버튼·줄을 그리지 않는다(socialAvailable) —
//   Apple 동의를 다 한 뒤 503을 보지 않게. 값이 없으면(옛 서버·아직 모름) 그린다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/social_copy.dart';
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart' show SessionState, actionsProvider;
import '../../platform/haptics.dart';
import '../../platform/native_auth.dart';
import '../../ui/widgets/toast.dart';

export '../../platform/native_auth.dart' show SocialProvider;

/// 서버가 이 로그인을 켜 두었는지(providers[wire] — 없으면 켜진 것으로 봄)
bool socialAvailable(SessionState s, SocialProvider p) => s.providers[p.wire] ?? true;

/// 지금 그릴 소셜 로그인(순서 Apple → Google)
List<SocialProvider> availableSocial(SessionState s) => [for (final p in SocialProvider.values) if (socialAvailable(s, p)) p];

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
  } on Object catch (e) {
    // SDK·플랫폼 채널의 뜻밖의 예외(PlatformException 등)
    debugPrint('[auth] ${p.wire} sdk: ${e.runtimeType}');
    _fail(kSocialFailedText);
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
  } on Object catch (e) {
    debugPrint('[auth] ${p.wire} native: ${e.runtimeType}');
    _fail(kSocialFailedText);
    return null;
  }
}

void _fail(String text) {
  toast(text, tone: ToastTone.error);
  Haptics.error();
}
