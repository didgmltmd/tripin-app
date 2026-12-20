// 플랫폼 설정 키(명세 §9.1·§9.3)를 글자로 잰다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/config/env.dart';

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
    // 프로젝트 세 구성 + 공유 확장 세 구성
    expect(RegExp('IPHONEOS_DEPLOYMENT_TARGET = 15.0;').allMatches(p).length, 6);
    expect(RegExp('TARGETED_DEVICE_FAMILY = 1;').allMatches(p).length, 6);
    expect(RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = kr\.tripin\.app;').allMatches(p).length, 3);
    expect(RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = kr\.tripin\.app\.RunnerTests;').allMatches(p).length, 3);
    expect(p, isNot(contains('com.tripin.app')));
    expect(p, isNot(contains('com.tripin.tripin')));
  });

  test('소셜 로그인(2026-12-10): GIDClientID = 앱 Env 값 · 뒤집은 클라이언트 ID URL 스킴(기존 tripin 스킴 유지) · Sign in with Apple 권한', () {
    // 앱이 SDK에 넘기는 clientId(Env — dart-define으로 못 바꾸는 상수)와 plist가 같아야 한다(어긋나면 google_sign_in_ios가 네이티브에서 앱을 끝냄)
    const clientId = Env.googleIosClientId;
    const suffix = '.apps.googleusercontent.com';
    expect(clientId, endsWith(suffix));
    expect(RegExp(r'<key>GIDClientID</key>\s*<string>([^<]*)</string>').firstMatch(plist)?[1], clientId);
    final types = RegExp(r'<key>CFBundleURLTypes</key>\s*<array>([\s\S]*?)</array>\s*<key>CFBundleVersion').firstMatch(plist)![1]!;
    expect(types, contains('<string>tripin</string>'));
    final reversed = 'com.googleusercontent.apps.${clientId.substring(0, clientId.length - suffix.length)}';
    expect(types, contains('<string>$reversed</string>'), reason: '뒤집은 클라이언트 ID URL 스킴');
    expect(File('lib/config/env.dart').readAsStringSync(), isNot(contains("'TRIPIN_GOOGLE_IOS_CLIENT_ID'")), reason: '빌드 정의로 바꾸는 길 없음');
    final ent = File('ios/Runner/Runner.entitlements').readAsStringSync();
    expect(RegExp(r'<key>com\.apple\.developer\.applesignin</key>\s*<array>\s*<string>Default</string>\s*</array>').hasMatch(ent), isTrue);
    final p = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    // Runner 세 구성(Debug·Release·Profile) 모두, 시험 대상(RunnerTests)에는 없음
    expect(RegExp(r'CODE_SIGN_ENTITLEMENTS = Runner/Runner\.entitlements;').allMatches(p).length, 3);
    expect(p, contains('path = Runner.entitlements;'));
  });

  test('공유 확장(2026-12-20): 인스타 → 공유 → 트리핀이 tripin://save?url= 로 앱을 연다', () {
    final p = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = kr\.tripin\.app\.share;').allMatches(p).length, 3);
    expect(RegExp('APPLICATION_EXTENSION_API_ONLY = YES;').allMatches(p).length, 3);
    expect(p, contains('productType = "com.apple.product-type.app-extension";'));
    // 확장 담기는 Thin Binary 앞(뒤에 두면 Xcode 15+가 빌드 순환으로 멈춘다)
    final phases = RegExp(r'97C146ED1CF9000F007C117D /\* Runner \*/ = \{[\s\S]*?buildPhases = \(([\s\S]*?)\);').firstMatch(p)![1]!;
    expect(phases.indexOf('Embed Foundation Extensions'), lessThan(phases.indexOf('Thin Binary')));
    expect(phases.indexOf('Embed Foundation Extensions'), greaterThan(phases.indexOf('Embed Frameworks')));
    final ext = File('ios/ShareExtension/Info.plist').readAsStringSync();
    expect(ext, contains('<string>com.apple.share-services</string>'));
    expect(ext, contains('<string>\$(PRODUCT_MODULE_NAME).ShareViewController</string>'));
    expect(RegExp(r'<key>NSExtensionActivationSupportsWebURLWithMaxCount</key>\s*<integer>1</integer>').hasMatch(ext), isTrue);
    expect(RegExp(r'<key>CFBundleVersion</key>\s*<string>\$\(FLUTTER_BUILD_NUMBER\)</string>').hasMatch(ext), isTrue, reason: '앱과 같은 빌드 번호');
    final swift = File('ios/ShareExtension/ShareViewController.swift').readAsStringSync();
    expect(swift, contains('c.scheme = "tripin"'));
    expect(swift, contains('c.host = "save"'));
    expect(swift, contains('URLQueryItem(name: "url"'));
    // 안드로이드: 글 공유를 받아 같은 딥링크로
    expect(manifest, contains('<action android:name="android.intent.action.SEND"/>'));
    final main = File('android/app/src/main/kotlin/kr/tripin/app/MainActivity.kt').readAsStringSync();
    expect(main, contains('scheme("tripin").authority("save").appendQueryParameter("url", text)'));
    // TestFlight가 확장에도 팀을 붙인다
    final wf = File('.github/workflows/app-ios-testflight.yml').readAsStringSync();
    expect(wf, contains('PRODUCT_BUNDLE_IDENTIFIER = kr.tripin.app.share; DEVELOPMENT_TEAM'));
  });

  test('카카오톡 공유·기기 알림 설정(2026-12-20)', () {
    expect(plist, contains('<string>kakaolink</string>'));
    expect(manifest, contains('<package android:name="com.kakao.talk"/>'));
    expect(manifest, contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver'));
    expect(File('android/app/build.gradle.kts').readAsStringSync(), contains('isCoreLibraryDesugaringEnabled = true'));
    expect(File('ios/Runner/AppDelegate.swift').readAsStringSync(), contains('UNUserNotificationCenter.current().delegate'));
    expect(File('.github/workflows/app-ios-testflight.yml').readAsStringSync(), contains('--dart-define=TRIPIN_KAKAO_KEY=\${{ vars.KAKAO_NATIVE_APP_KEY }}'));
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
