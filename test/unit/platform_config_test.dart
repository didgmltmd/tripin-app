// 플랫폼 설정 키(명세 §9.1·§9.3)를 글자로 잰다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String? plistValueAfter(String plist, String key) {
  final m = RegExp('<key>$key</key>\\s*(<[^>]+>)').firstMatch(plist);
  return m?[1];
}

void main() {
  final plist = File('ios/Runner/Info.plist').readAsStringSync();
  final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

  test('Info.plist: 딥링크 한 길·한국어·세로·아이패드 4방향·스킴·ATS', () {
    expect(plistValueAfter(plist, 'FlutterDeepLinkingEnabled'), '<false/>');
    expect(RegExp(r'<key>CFBundleLocalizations</key>\s*<array>\s*<string>ko</string>\s*</array>').hasMatch(plist), isTrue);
    expect(RegExp(r'<key>CFBundleDevelopmentRegion</key>\s*<string>ko</string>').hasMatch(plist), isTrue);
    expect(RegExp(r'<key>CFBundleDisplayName</key>\s*<string>트리핀</string>').hasMatch(plist), isTrue);
    expect(plistValueAfter(plist, 'CADisableMinimumFrameDurationOnPhone'), '<true/>');
    final phone = RegExp(r'<key>UISupportedInterfaceOrientations</key>\s*<array>([\s\S]*?)</array>').firstMatch(plist)![1]!;
    expect(RegExp('<string>').allMatches(phone).length, 1);
    expect(phone, contains('UIInterfaceOrientationPortrait'));
    final pad = RegExp(r'<key>UISupportedInterfaceOrientations~ipad</key>\s*<array>([\s\S]*?)</array>').firstMatch(plist)![1]!;
    for (final o in ['Portrait', 'PortraitUpsideDown', 'LandscapeLeft', 'LandscapeRight']) {
      expect(pad, contains('<string>UIInterfaceOrientation$o</string>'));
    }
    expect(plist, contains('<string>tripin</string>'));
    expect(plist, contains('<string>instagram</string>'));
    expect(plist, contains('<key>NSAllowsLocalNetworking</key>'));
    expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
    expect(plistValueAfter(plist, 'ITSAppUsesNonExemptEncryption'), '<false/>');
  });

  test('pbxproj: iOS 15 · 아이폰 전용 · 번들 ID', () {
    final p = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(RegExp('IPHONEOS_DEPLOYMENT_TARGET = 15.0;').allMatches(p).length, 3);
    expect(RegExp('TARGETED_DEVICE_FAMILY = 1;').allMatches(p).length, 3);
    expect(RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = kr\.tripin\.app;').allMatches(p).length, 3);
    expect(RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = kr\.tripin\.app\.RunnerTests;').allMatches(p).length, 3);
    expect(p, isNot(contains('com.tripin.app')));
    expect(p, isNot(contains('com.tripin.tripin')));
  });

  test('AppDelegate: 햅틱 채널 등록', () {
    final s = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(s, contains('registrar(forPlugin: "TripinHaptics")'));
    expect(s, contains('"tripin/haptics"'));
  });

  test('AndroidManifest: main INTERNET · 딥링크 한 길 · tripin 스킴 · 세로 · 이름', () {
    expect(manifest, contains('<uses-permission android:name="android.permission.INTERNET"/>'));
    expect(
      RegExp(r'android:name="flutter_deeplinking_enabled"\s+android:value="false"').hasMatch(manifest),
      isTrue,
    );
    expect(manifest, contains('<data android:scheme="tripin"/>'));
    expect(manifest, contains('android:screenOrientation="portrait"'));
    expect(manifest, contains('android:label="트리핀"'));
    expect(manifest, contains('<package android:name="com.instagram.android"/>'));
    final debug = File('android/app/src/debug/AndroidManifest.xml').readAsStringSync();
    expect(debug, contains('android:usesCleartextTraffic="true"'));
    expect(manifest, isNot(contains('usesCleartextTraffic')));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('namespace = "kr.tripin.app"'));
    expect(gradle, contains('applicationId = "kr.tripin.app"'));
    expect(File('android/app/src/main/kotlin/kr/tripin/app/MainActivity.kt').existsSync(), isTrue);
  });

  test('글꼴 네 굵기 + OFL 라이선스', () {
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      expect(File('assets/fonts/Pretendard-$w.otf').existsSync(), isTrue, reason: w);
    }
    expect(File('assets/fonts/OFL.txt').readAsStringSync(), contains('SIL Open Font License'));
  });
}
