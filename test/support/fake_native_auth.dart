// 가짜 기기 로그인 SDK(nativeAuthProvider를 바꿔 끼움 — fakeDataOverrides가 기본으로 넣는다).
// 토큰은 FakeApi가 받는 꼴('ok:<subject>')로 준다. failWith를 정하면 그 실패(취소·못 씀·실패)를 던진다.
import 'dart:async';

import 'package:tripin/platform/native_auth.dart';

class FakeNativeAuth implements NativeAuth {
  /// 불린 순서(시험이 잰다)
  final calls = <SocialProvider>[];

  /// 다음부터 이 실패를 던짐(null이면 성공)
  NativeAuthFailure? failWith;

  /// 토큰의 subject(같은 값이면 같은 로그인)
  String subject = 'sub-1';

  /// Apple이 처음 주는 이름(서버가 새 계정 닉네임으로 씀)
  String? name;

  /// 있으면 NativeAuthException이 아닌 이 예외를 던짐(플랫폼 채널의 뜻밖의 오류 흉내)
  Object? throwOther;

  /// 있으면 SDK 창이 떠 있는 동안 이것을 기다림(기다림 모양 시험)
  Completer<void>? gate;

  @override
  Future<NativeCredential> credential(SocialProvider p) async {
    calls.add(p);
    final g = gate;
    if (g != null) await g.future;
    final o = throwOther;
    if (o != null) throw o;
    final f = failWith;
    if (f != null) throw NativeAuthException(f, 'fake');
    return switch (p) {
      SocialProvider.apple => NativeCredential({
          'identityToken': 'ok:$subject',
          'nonce': 'raw-nonce',
          'authorizationCode': 'code',
          'name': ?name,
        }),
      SocialProvider.google => NativeCredential({'idToken': 'ok:$subject'}),
    };
  }
}
