// Google SDK 초기화 재시도(검토 4): 초기화 자체가 실패하면 종류와 상관없이 비워 다음 누름에서 다시 초기화하고,
// 초기화가 된 뒤에는(로그인 창이 실패해도) 다시 부르지 않는다(SDK: initialize는 한 번만). 가짜 플랫폼을 바꿔 끼운다.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:tripin/platform/native_auth.dart';

class _FakeGoogle extends GoogleSignInPlatform {
  int inits = 0;

  /// 처음 이만큼의 초기화는 실패(PlatformException — GoogleSignInException이 아닌 종류)
  int failInits = 0;
  Object? authError;

  @override
  Future<void> init(InitParameters params) async {
    inits++;
    if (inits <= failInits) throw PlatformException(code: 'boom');
  }

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(AttemptLightweightAuthenticationParameters params) => null;

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) async {
    final e = authError;
    if (e != null) throw e;
    return const AuthenticationResults(
      user: GoogleSignInUserData(email: 'a@b.c', id: '1'),
      authenticationTokens: AuthenticationTokenData(idToken: 'tok'),
    );
  }

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(ClientAuthorizationTokensForScopesParameters params) async => null;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(ServerAuthorizationTokensForScopesParameters params) async => null;

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('초기화 실패(PlatformException) → 다음 누름에서 다시 초기화해 성공 · 성공 뒤 로그인 창 실패는 다시 초기화하지 않음', () async {
    final fake = _FakeGoogle()..failInits = 1;
    GoogleSignInPlatform.instance = fake;
    final auth = DeviceNativeAuth();
    await expectLater(auth.credential(SocialProvider.google), throwsA(isA<PlatformException>()));
    expect(fake.inits, 1);
    final c = await auth.credential(SocialProvider.google);
    expect(c.body, {'idToken': 'tok'});
    expect(fake.inits, 2, reason: '실패한 초기화를 붙들고 있지 않음');
    fake.authError = const GoogleSignInException(code: GoogleSignInExceptionCode.clientConfigurationError);
    await expectLater(
      auth.credential(SocialProvider.google),
      throwsA(isA<NativeAuthException>().having((e) => e.kind, 'kind', NativeAuthFailure.unavailable)),
    );
    fake.authError = const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);
    await expectLater(
      auth.credential(SocialProvider.google),
      throwsA(isA<NativeAuthException>().having((e) => e.kind, 'kind', NativeAuthFailure.cancelled)),
    );
    expect(fake.inits, 2, reason: '초기화가 끝난 뒤에는 다시 부르지 않음(SDK: 한 번만)');
  });
}
