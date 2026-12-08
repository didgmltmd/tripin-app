// W1 위젯 시험 공통 도우미(시험 파일이 아님 — 이름이 _test로 끝나지 않음).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/endpoints.dart';
import 'package:tripin/ui/reel/session_image.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';

/// 글자 배율(앱 builder가 2.0으로 묶음) — 끝나면 되돌림
void setTextScale(WidgetTester tester, double s) {
  tester.platformDispatcher.textScaleFactorTestValue = s;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// 움직임 줄이기(iOS 동작 줄이기와 같은 길) — 끝나면 되돌림
void setReduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// 새 닉네임 사용자로 로그인된 FakeApi(시연 여행의 멤버가 아니고 인스타 연결도 없음)
Future<FakeApi> newUserApi({String nickname = '새 친구'}) async {
  final api = FakeApi.fromFixtures(loggedIn: false);
  await api.signup(nickname);
  return api;
}

/// 지금까지 넘침 같은 예외가 없음
void expectNoException(WidgetTester tester) => expect(tester.takeException(), isNull);

/// 여러 번 pump(ms 간격)
Future<void> pumpFor(WidgetTester tester, Duration total, {Duration step = const Duration(milliseconds: 16)}) async {
  var t = Duration.zero;
  while (t < total) {
    await tester.pump(step);
    t += step;
  }
}

/// 화면 넘김이 끝날 때까지(배경 루프가 있어도 3초 상한)
Future<void> settleAll(WidgetTester tester) => settle(tester);

/// 글자로 찾은 위젯의 사각
Rect rectOfText(WidgetTester tester, String text) => tester.getRect(find.text(text).last);

/// 다크 테마 앱
const ThemeMode kDark = ThemeMode.dark;

/// 릴스 프레임 받기를 '받는 중'으로 묶어 둔다(시험에서 실제 HTTP·실패 없이 — ReelThumb의 동기 오류 콜백 문제를 피함, F에 고침 요청)
/// + 이미지 캐시 비움. 끝나면 되돌림.
void useQuietFrames() {
  SessionImage.debugFetch = (url) => Completer<Uint8List>().future;
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  addTearDown(() {
    SessionImage.debugFetch = null;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });
}

/// 클립보드 흉내(시험 시계 안에서 바로 끝남). 마지막 복사 글자를 돌려준다.
ValueNotifier<String?> mockClipboard(WidgetTester tester) {
  final last = ValueNotifier<String?>(null);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') last.value = (call.arguments as Map)['text'] as String?;
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return last;
}

/// 실제 손가락처럼 누르고 [hold] 뒤에 뗀다(같은 프레임에 누름·뗌이면 Pressable 누름 모양이 남는 F 문제를 피함)
Future<void> tapSlow(WidgetTester tester, Finder f, {Duration hold = const Duration(milliseconds: 100)}) async {
  final g = await tester.startGesture(tester.getCenter(f));
  await pumpFor(tester, hold);
  await g.up();
}
