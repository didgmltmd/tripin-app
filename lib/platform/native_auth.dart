// 기기 로그인 SDK(Sign in with Apple · Google Sign-In)에서 서버로 보낼 토큰을 받는다. 서버 확인은 data/actions.dart nativeLogin이 한다.
// - 서버 계약(백엔드 POST /api/auth/:provider/native — JSON만):
//   google {idToken}(aud = iOS 클라이언트 ID — serverClientId를 주지 않는다, config/env.dart)
//   apple  {identityToken, nonce(원문), authorizationCode, name?} — Apple에는 SHA-256(원문) hex를 보내고 서버가 원문을 해시해 맞춰 본다.
// - 사용자가 닫으면 NativeAuthException(cancelled) — 부른 쪽이 조용히 넘긴다. 그 밖(설정 오류·SDK 실패)은 failed·unavailable.
// - 시험은 nativeAuthProvider를 가짜로 바꿔 끼운다(이 PC·위젯 시험에는 SDK 채널이 없음).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../config/env.dart';

/// 앱에서 쓰는 소셜 로그인(서버 provider 글자 = wire). 카카오는 아직 앱 키가 없어 '준비 중'(copy/soon.dart).
enum SocialProvider {
  apple('apple'),
  google('google');

  const SocialProvider(this.wire);
  final String wire;
}

enum NativeAuthFailure {
  /// 사용자가 닫음(조용히 넘김)
  cancelled,

  /// 이 기기에서 못 씀(안드로이드의 Apple·SDK 설정 없음)
  unavailable,

  /// SDK가 실패했거나 토큰을 주지 않음
  failed,
}

class NativeAuthException implements Exception {
  const NativeAuthException(this.kind, [this.detail = '']);
  final NativeAuthFailure kind;

  /// 진단용(토큰 값은 담지 않는다)
  final String detail;

  @override
  String toString() => 'NativeAuthException(${kind.name}${detail.isEmpty ? '' : ', $detail'})';
}

/// 서버로 보낼 본문 한 벌
@immutable
class NativeCredential {
  const NativeCredential(this.body);
  final Map<String, Object?> body;
}

abstract class NativeAuth {
  /// SDK 로그인 창을 띄워 서버로 보낼 본문을 받는다. 실패·취소는 NativeAuthException.
  Future<NativeCredential> credential(SocialProvider p);
}

/// 기기 SDK를 쓰는 기본 구현
final nativeAuthProvider = Provider<NativeAuth>((ref) => DeviceNativeAuth());

const _nonceChars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._';

/// 로그인 한 번마다 새로 만드는 원문 nonce(가로챈 토큰을 다시 쓰지 못하게)
String randomNonce([int length = 32, Random? random]) {
  final r = random ?? Random.secure();
  return List.generate(length, (_) => _nonceChars[r.nextInt(_nonceChars.length)]).join();
}

/// SHA-256 hex(Apple에 보내는 nonce — 서버 nativeLogin.ts와 같은 식)
String sha256Hex(String s) => sha256.convert(utf8.encode(s)).toString();

final _hangul = RegExp('[가-힣]');

/// Apple이 처음 한 번만 주는 이름 → 닉네임 후보. 한글이면 성+이름 붙여(양희승), 아니면 이름 성(Jane Doe). 없으면 null.
String? appleDisplayName(String? given, String? family) {
  final g = given?.trim() ?? '';
  final f = family?.trim() ?? '';
  if (g.isEmpty && f.isEmpty) return null;
  final korean = _hangul.hasMatch(g) || _hangul.hasMatch(f);
  return korean ? '$f$g' : [g, f].where((s) => s.isNotEmpty).join(' ');
}

class DeviceNativeAuth implements NativeAuth {
  Future<void>? _googleInit;

  @override
  Future<NativeCredential> credential(SocialProvider p) => switch (p) {
        SocialProvider.apple => _apple(),
        SocialProvider.google => _google(),
      };

  Future<NativeCredential> _apple() async {
    if (!_isIos()) throw const NativeAuthException(NativeAuthFailure.unavailable, 'apple: not ios');
    final raw = randomNonce();
    final AuthorizationCredentialAppleID c;
    try {
      c = await SignInWithApple.getAppleIDCredential(
        scopes: const [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: sha256Hex(raw),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      throw NativeAuthException(
        e.code == AuthorizationErrorCode.canceled ? NativeAuthFailure.cancelled : NativeAuthFailure.failed,
        'apple: ${e.code.name}',
      );
    } on SignInWithAppleNotSupportedException {
      throw const NativeAuthException(NativeAuthFailure.unavailable, 'apple: not supported');
    } on SignInWithAppleException catch (e) {
      throw NativeAuthException(NativeAuthFailure.failed, 'apple: ${e.runtimeType}');
    }
    final token = c.identityToken;
    if (token == null || token.isEmpty) throw const NativeAuthException(NativeAuthFailure.failed, 'apple: no identityToken');
    final name = appleDisplayName(c.givenName, c.familyName);
    return NativeCredential({
      'identityToken': token,
      'nonce': raw,
      'authorizationCode': c.authorizationCode,
      'name': ?name,
    });
  }

  Future<NativeCredential> _google() async {
    final g = GoogleSignIn.instance;
    try {
      try {
        await (_googleInit ??= g.initialize(clientId: Env.googleIosClientId));
      } on Object {
        // 초기화 자체가 실패하면(종류와 상관없이) 비워 다음 누름에서 다시 초기화한다. 성공한 뒤에는 다시 부르지 않는다(SDK: 한 번만).
        _googleInit = null;
        rethrow;
      }
      if (!g.supportsAuthenticate()) throw const NativeAuthException(NativeAuthFailure.unavailable, 'google: no authenticate');
      final account = await g.authenticate();
      final token = account.authentication.idToken;
      // 다음 번에 계정을 다시 고르게 SDK 쪽 로그인은 바로 푼다(앱 세션은 서버 쿠키 sid가 맡음)
      unawaited(g.signOut().catchError((Object _) {}));
      if (token == null || token.isEmpty) throw const NativeAuthException(NativeAuthFailure.failed, 'google: no idToken');
      return NativeCredential({'idToken': token});
    } on GoogleSignInException catch (e) {
      throw NativeAuthException(switch (e.code) {
        GoogleSignInExceptionCode.canceled || GoogleSignInExceptionCode.interrupted => NativeAuthFailure.cancelled,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError ||
        GoogleSignInExceptionCode.uiUnavailable =>
          NativeAuthFailure.unavailable,
        _ => NativeAuthFailure.failed,
      }, 'google: ${e.code.name}');
    }
  }

  static bool _isIos() {
    try {
      return Platform.isIOS;
    } on Object {
      return false;
    }
  }
}
