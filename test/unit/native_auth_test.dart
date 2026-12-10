// 소셜 로그인 바탕(platform/native_auth.dart · 모델): nonce(원문 → Apple에는 SHA-256 hex, 서버에는 원문 — 백엔드 nativeLogin.ts와 같은 식)
// · Apple 이름 → 닉네임 후보 · 응답 모델(NativeLoginResult · ConnectStatus.recovered).
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/social_copy.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/platform/native_auth.dart';

void main() {
  test('sha256Hex: 서버가 원문을 해시해 토큰 nonce와 맞춰 보는 식(hex 소문자 64자)', () {
    expect(sha256Hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(sha256Hex('raw-nonce'), hasLength(64));
  });

  test('randomNonce: 길이 32 · 허용 글자만 · 부를 때마다 다름', () {
    final a = randomNonce();
    final b = randomNonce();
    expect(a, hasLength(32));
    expect(RegExp(r'^[0-9A-Za-z\-._]+$').hasMatch(a), isTrue);
    expect(a, isNot(b));
    expect(randomNonce(8, Random(1)), randomNonce(8, Random(1)), reason: '같은 난수면 같은 값(시험용 주입)');
  });

  test('appleDisplayName: 한글이면 성+이름, 아니면 이름 성, 없으면 null', () {
    expect(appleDisplayName('희승', '양'), '양희승');
    expect(appleDisplayName('Jane', 'Doe'), 'Jane Doe');
    expect(appleDisplayName('Jane', null), 'Jane');
    expect(appleDisplayName(' ', ''), isNull);
    expect(appleDisplayName(null, null), isNull);
  });

  test('NativeLoginResult: user + linked(없으면 false)', () {
    final r = NativeLoginResult.fromJson({
      'user': {'id': 3, 'nickname': '곰'},
      'linked': true,
    });
    expect(r.user.id, 3);
    expect(r.linked, isTrue);
    expect(NativeLoginResult.fromJson({'user': {'id': 3, 'nickname': '곰'}}).linked, isFalse);
  });

  test('ConnectStatus.recovered: linked일 때만 true(백엔드 #86 되찾기)', () {
    expect(ConnectStatus.fromJson({'status': 'linked', 'username': 'a', 'recovered': true, 'recoveredUserId': 1}).recovered, isTrue);
    expect(ConnectStatus.fromJson({'status': 'linked', 'username': 'a'}).recovered, isFalse);
    expect(ConnectStatus.fromJson({'status': 'invalid', 'recovered': true}).recovered, isFalse);
    expect(ConnectStatus.fromJson({'status': 'linked', 'recovered': true, 'recoveredUserId': 7}).recoveredUserId, 7);
    expect(ConnectStatus.fromJson({'status': 'linked', 'recoveredUserId': 7}).recoveredUserId, isNull, reason: '되찾기가 아니면 버림');
  });

  test('소셜 문구: 이름·버튼·409·연결 줄', () {
    expect(socialName('apple'), 'Apple');
    expect(socialName('google'), 'Google');
    expect(socialContinue('apple'), 'Apple로 계속하기');
    expect(socialContinue('google'), 'Google로 계속하기');
    expect(socialTakenText('google'), '이 Google 계정은 이미 다른 트리핀 계정에 연결돼 있어요');
    expect(socialLinkLabel('apple'), 'Apple 연결');
    expect(socialLinkSemantics('apple', connected: true), 'Apple 연결, 연결됨');
    expect(recoveredText('지우'), '예전 계정 지우님으로 돌아왔어요');
  });
}
