// 설정 전체 화면(주인 결정 2026-12-08 — 아바타 → 설정, 계정 시트 폐지): 진입(장소·여행 아바타 → /settings, 알약 숨김, 두 번 눌러도 한 장)
// · 묶음 순서(표 kSettingsSpec) · 프로필·인스타 카드(도장 처음만 찍힘, 연결 → /connect, 해제 → 봇 DM 안내) · 로그인 수단
// · 닉네임 계정 경고(준비 중 숨김 빌드에서도 남음) · 화면(iPhone 설정을 따르는 값 줄, 누름 없음)
// · 사용 기록 스위치(기본 켬, 기기 저장, 첫 그림부터 저장값) · 문의 DM · 약관 링크 · 라이선스 · 로그아웃(A4)
// · 계정 삭제 2단 확인 자리 · 글자 배율 2.0·다크·움직임 줄이기 · 햅틱(열기 0, 스위치 selection 1, 복사 light 1).

import 'package:flutter/material.dart' show LicensePage, ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/copy/copy.dart' show kOsmAttribution, kOsmCopyrightUrl, kPageOpenFailText;
import 'package:tripin/copy/social_copy.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/auth/sign_out.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/settings/account_delete.dart';
import 'package:tripin/features/settings/device_settings.dart';
import 'package:tripin/features/settings/profile_card.dart';
import 'package:tripin/features/settings/settings_copy.dart';
import 'package:tripin/features/settings/settings_rows.dart';
import 'package:tripin/features/settings/settings_screen.dart';
import 'package:tripin/features/settings/settings_spec.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/platform/launcher.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/widgets/rows.dart';
import 'package:tripin/ui/widgets/toast.dart';
import 'package:tripin/util/prefs.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode;

import '../support/app_harness.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

/// 설정 화면 전체가 한 번에 그려지는 키 큰 화면(묶음 순서·아래쪽 줄을 스크롤 없이 잰다)
const _tall = Size(390, 2600);

/// 장소 탭 아바타를 눌러 설정을 연다
Future<AppHarness> _open(WidgetTester tester, {Size size = _tall, ThemeMode themeMode = ThemeMode.light, Prefs? prefs}) async {
  final app = await pumpApp(tester, size: size, themeMode: themeMode, prefs: prefs);
  await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
  await settle(tester);
  return app;
}

double _y(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;

void main() {
  setUp(() {
    debugResetSettingsStamps();
  });
  tearDown(() {
    debugOpenExternal = null;
    debugShowSoon = null;
  });

  testWidgets('아바타(장소·여행) → /settings 전체 화면, 알약 숨김, 두 번 눌러도 한 장, 뒤로 → 탭', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _open(tester, size: kPhone);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(app.location, kSettingsPath);
    expect(ChromeController.instance.hidden, 1);
    expect(RouteWatch.root.popups, isEmpty, reason: '시트가 아니라 화면');
    expect(rec, isEmpty, reason: '화면 열기는 햅틱 없음');
    // 이미 설정이 맨 위면 다시 열지 않음
    await openSettings(tester.element(find.byType(SettingsScreen)));
    await settle(tester);
    expect(find.byType(SettingsScreen, skipOffstage: false), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(ChromeController.instance.hidden, 0);
    // 여행 탭 아바타도 같은 화면
    await app.go('/trips');
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('묶음 순서 = kSettingsSpec, 프로필·인스타 카드(도장 80, 처음 열 때만 찍힘), 준비 중 줄, 버전', (tester) async {
    final app = await _open(tester);
    expect(find.text(kSettingsTitle), findsOneWidget);
    expect(find.text('지우'), findsWidgets);
    expect(find.text(kNickMethodCaption), findsOneWidget);
    expect(find.text(kProfileInstaLabel), findsOneWidget);
    expect(find.text('@jiwoo.trip'), findsOneWidget);
    expect(find.text(kConnectInstaMore), findsOneWidget);
    expect(find.text(kUnlinkInsta), findsOneWidget);
    final stamp = tester.widget<PassportStamp>(find.byType(PassportStamp));
    expect(stamp.size, kProfileStamp);
    expect(stamp.text, '@jiwoo.trip');
    expect(stamp.date, linkStampDate(1796352354230));
    expect(stamp.play, isTrue);
    // 소제목이 표 순서대로 위에서 아래로
    final titles = [for (final s in kSettingsSpec) ?s.title];
    final ys = [for (final t in titles) _y(tester, t)];
    expect(ys, [...ys]..sort(), reason: titles.join(' → '));
    expect(_y(tester, kUnlinkInsta), lessThan(_y(tester, kSectionLogin)));
    expect(_y(tester, kSectionAbout), lessThan(_y(tester, kSettingsSignOut)));
    // 서버 API가 필요한 줄은 준비 중
    for (final id in [SoonId.kakaoLink, SoonId.notifications, SoonId.dataExport, SoonId.accountDelete]) {
      expect(find.byWidgetPredicate((w) => w is SoonRow && w.id == id), findsOneWidget, reason: id.wire);
    }
    // 닉네임 계정 경고는 프로필 카드 바로 아래(로그인 수단 묶음보다 위 — 준비 중 줄과 상관없는 자리)
    expect(findText(kNickAccountNote), findsOneWidget, reason: '닉네임 계정이면 계정 잃음 경고');
    final noteY = tester.getTopLeft(findText(kNickAccountNote)).dy;
    expect(noteY, greaterThan(_y(tester, kUnlinkInsta)));
    expect(noteY, lessThan(_y(tester, kSectionLogin)));
    expect(find.text(kVersionFallback), findsOneWidget);
    expect(find.text(kGalleryLabel), findsOneWidget, reason: '디버그 빌드만');
    // 줄 높이 고정 52(값이 있는 줄·없는 줄·준비 중 줄이 같음)
    for (final label in [kPrivacyLabel, kVersionLabel, kUsageReport, kDarkMode]) {
      expect(tester.getSize(find.ancestor(of: find.text(label), matching: find.byType(SettingsRow)).first).height, kSettingsRowH, reason: label);
    }
    // 두 번째 열기: 도장은 끝 모습
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    await settle(tester);
    expect(tester.widget<PassportStamp>(find.byType(PassportStamp)).play, isFalse);
    expect(app.location, kSettingsPath);
  });

  testWidgets('연결이 없으면 점선 원 → /connect, 해제 줄 없음', (tester) async {
    final api = await newUserApi();
    await pumpApp(tester, api: api, size: _tall);
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    await settle(tester);
    expect(find.byType(PassportStamp), findsNothing);
    expect(find.text(kUnlinkInsta), findsNothing);
    await tester.tap(find.text(kConnectInsta));
    await settle(tester);
    expect(find.byType(ConnectScreen), findsOneWidget);
  });

  testWidgets('인스타 연결 해제: 확인 시트(봇 계정·보낼 말) → [DM 보내러 가기] = 복사 light 1번 + 봇 DM 열기', (tester) async {
    final clip = mockClipboard(tester);
    final opened = <Uri>[];
    debugOpenExternal = (u, _) async {
      opened.add(u);
      return true;
    };
    await _open(tester);
    final rec = recordHaptics(tester);
    await tester.tap(find.text(kUnlinkInsta));
    await settle(tester);
    expect(find.text(kUnlinkTitle), findsOneWidget);
    expect(find.text(unlinkSub(kTripinInstagram)), findsOneWidget);
    await tester.tap(find.text(kUnlinkGo));
    await settle(tester);
    expect(clip.value, kUnlinkCommand);
    expect(opened.single.toString(), 'https://ig.me/m/$kTripinInstagram');
    expect(rec, [Haptic.light]);
    expect(RouteWatch.root.popups, isEmpty, reason: '시트가 닫힘');
  });

  testWidgets('로그인 수단: 가입한 공급자는 연결됨, 소셜 계정이면 닉네임 안내 없음', (tester) async {
    final app = await pumpApp(tester, size: _tall);
    app.api.serverSession['methods'] = ['kakao'];
    await app.container.read(sessionProvider.notifier).refresh();
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    await settle(tester);
    expect(find.text('카카오 계정'), findsWidgets);
    expect(find.text(kProviderConnected), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is SoonRow && w.id == SoonId.kakaoLink), findsNothing);
    // Apple·Google은 준비 중이 아니라 [연결하기] 줄
    expect(find.text(socialLinkLabel('google')), findsOneWidget);
    expect(find.text(socialLinkLabel('apple')), findsOneWidget);
    expect(findText(kNickAccountNote), findsNothing);
  });

  testWidgets('닉네임 계정 경고: 준비 중 숨김 빌드에서 로그인 수단 묶음이 빠져도 프로필 카드 아래에 남음', (tester) async {
    debugShowSoon = false;
    final app = await _open(tester);
    // 로그인 수단 묶음은 Apple·Google 연결 줄이 있어 남고, 카카오 준비 중 줄만 빠짐
    expect(find.text(kSectionLogin), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is SoonRow && w.id == SoonId.kakaoLink), findsNothing);
    expect(find.text(socialLinkLabel('apple')), findsOneWidget);
    expect(findText(kNickAccountNote), findsOneWidget);
    expect(tester.getTopLeft(findText(kNickAccountNote)).dy, greaterThan(_y(tester, kUnlinkInsta)));
    // 소셜 수단이 생기면 경고는 없어짐
    app.api.serverSession['methods'] = ['kakao'];
    await app.container.read(sessionProvider.notifier).refresh();
    await settle(tester);
    expect(findText(kNickAccountNote), findsNothing);
  });

  for (final on in [true, false]) {
    testWidgets('화면: 다크 모드·동작 줄이기는 iPhone 설정을 따르는 값 줄(값 = 지금 값 · iPhone 설정, 누름 없음) — ${on ? '켜짐' : '꺼짐'}',
        (tester) async {
      if (on) setReduceMotion(tester);
      await _open(tester, themeMode: on ? kDark : ThemeMode.light);
      final sem = tester.ensureSemantics();
      final rec = recordHaptics(tester);
      for (final label in [kDarkMode, kReduceMotion]) {
        final row = find.ancestor(of: find.text(label), matching: find.byType(SettingsRow));
        expect(find.descendant(of: row, matching: find.text(systemValue(on))), findsOneWidget, reason: label);
        // 버튼이 아님(누름·햅틱 없음) — 읽어 주는 글이 따라간다는 것을 말함
        expect(tester.getSemantics(row), matchesSemantics(label: systemSemantics(label, on)), reason: label);
        await tester.tap(row);
        await settle(tester);
      }
      expect(rec, isEmpty);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(findText(kDisplayNote), findsOneWidget);
      sem.dispose();
      expectNoException(tester);
    });
  }

  testWidgets('사용 기록 보내기: 기본 켬 → 누르면 끔(selection 1번) + 기기에 저장', (tester) async {
    final prefs = Prefs.memory();
    final app = await _open(tester, prefs: prefs);
    final sem = tester.ensureSemantics();
    final rec = recordHaptics(tester);
    bool on() => tester.widget<SettingsSwitch>(find.byType(SettingsSwitch)).value;
    expect(on(), isTrue);
    await tester.tap(find.text(kUsageReport));
    await settle(tester);
    expect(on(), isFalse);
    expect(rec, [Haptic.selection]);
    expect(app.container.read(deviceSettingsProvider)[DeviceToggle.usageReport], isFalse);
    expect(prefs.setting(DeviceToggle.usageReport.key, fallback: true), isFalse, reason: '기기에 저장');
    expect(
      tester.getSemantics(find.byType(SettingsToggleRow)),
      matchesSemantics(label: kUsageReport, hasToggledState: true, isToggled: false, hasTapAction: true),
    );
    sem.dispose();
  });

  testWidgets('사용 기록 보내기: 저장된 끔은 설정 첫 그림부터 끔(Prefs 동기 읽기 — 기다림 없음)', (tester) async {
    final prefs = Prefs.memory({DeviceToggle.usageReport.key: '0'});
    final app = await pumpApp(tester, size: _tall, prefs: prefs);
    await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
    // push → 첫 그림: 화면이 처음 보이는 프레임에 이미 끔
    for (var i = 0; i < 10 && find.byType(SettingsScreen).evaluate().isEmpty; i++) {
      await tester.pump();
    }
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(tester.widget<SettingsSwitch>(find.byType(SettingsSwitch)).value, isFalse);
    await settle(tester);
    expect(app.container.read(deviceSettingsProvider.notifier).valueOf(DeviceToggle.usageReport), isFalse);
  });

  test('기기 설정: 저장값 없음 → 기본값, 바꾸면 Prefs에 1/0으로 저장, 새 상자는 저장값부터, 알아볼 수 없는 값은 기본값', () {
    final prefs = Prefs.memory();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final n = c.read(deviceSettingsProvider.notifier);
    expect(n.valueOf(DeviceToggle.usageReport), isTrue, reason: '기본 켬');
    n.set(DeviceToggle.usageReport, false);
    expect(n.valueOf(DeviceToggle.usageReport), isFalse);
    expect(prefs.setting(DeviceToggle.usageReport.key, fallback: true), isFalse);
    // 새 상자는 저장값(끔)부터
    final c2 = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(c2.dispose);
    expect(c2.read(deviceSettingsProvider)[DeviceToggle.usageReport], isFalse);
    // 알아볼 수 없는 값은 기본값
    expect(Prefs.memory({DeviceToggle.usageReport.key: 'yes'}).setting(DeviceToggle.usageReport.key, fallback: true), isTrue);
  });

  testWidgets('문의 DM · 개인정보처리방침 · 지도 데이터 링크 · 실패 토스트', (tester) async {
    final ext = <Uri>[];
    final web = <Uri>[];
    debugOpenExternal = (u, mode) async {
      (mode == LaunchMode.inAppBrowserView ? web : ext).add(u);
      return true;
    };
    await _open(tester);
    expect(find.text('@$kTripinInstagram'), findsOneWidget);
    await tester.tap(find.text(kSupportDm));
    await settle(tester);
    expect(ext.single.toString(), 'https://ig.me/m/$kTripinInstagram');
    await tester.tap(find.text(kPrivacyLabel));
    await settle(tester);
    await tester.tap(find.text(kMapData));
    await settle(tester);
    expect(web.map((u) => u.toString()), [kPrivacyUrl, kOsmCopyrightUrl]);
    expect(find.text(kOsmAttribution), findsOneWidget);
    debugOpenExternal = (u, mode) async => false;
    await tester.tap(find.text(kPrivacyLabel));
    await tester.pump();
    expect(ToastController.instance.currentText, kPageOpenFailText);
    dismissToast();
    await settle(tester);
  });

  testWidgets('오픈소스 라이선스 → Flutter 라이선스 화면(루트), 뒤로 → 설정', (tester) async {
    await _open(tester);
    await tester.tap(find.text(kLicensesLabel));
    await settle(tester);
    expect(find.byType(LicensePage), findsOneWidget);
    expect(ChromeController.instance.hidden, 1);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(LicensePage), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('A4: [로그아웃](닉네임 계정) → 다시 들어올 수 없어요 → [그래도 로그아웃] → 한 번 더 [로그아웃] → /onboarding, 설정 화면 없어짐', (tester) async {
    final app = await _open(tester);
    await tester.tap(find.text(kSettingsSignOut));
    await settle(tester);
    expect(find.text(kSignOutGuardTitle), findsOneWidget);
    expect(find.text(kSignOutKeep), findsOneWidget);
    await tester.tap(find.text(kSignOutAnyway));
    await settle(tester);
    expect(find.text(kSignOutFinalTitle), findsOneWidget);
    await tester.tap(find.text(kSignOutConfirm).last);
    await settle(tester);
    expect(app.location, '/onboarding');
    expect(find.byType(SettingsScreen), findsNothing);
    expect(RouteWatch.root.popups, isEmpty);
  });

  testWidgets('그래픽 확인(디버그) → /dev/gallery', (tester) async {
    await _open(tester);
    await tester.tap(find.text(kGalleryLabel));
    await settle(tester);
    expect(find.text('그래픽 갤러리'), findsOneWidget);
  });

  testWidgets('계정 삭제 2단 확인 자리: 확인 → 닉네임이 다르면 입력칸 오류(요청 없음) → 같으면 delete(닉네임)', (tester) async {
    await _open(tester, size: kPhone);
    final ctx = tester.element(find.byType(SettingsScreen));
    final calls = <String>[];
    final done = confirmAccountDelete(ctx, nickname: '지우', delete: (v) async => calls.add(v));
    await settle(tester);
    expect(find.text(kDeleteTitle), findsOneWidget);
    expect(find.text(kDeleteSub), findsOneWidget);
    await tester.tap(find.text(kDeleteContinue));
    await settle(tester);
    expect(find.text(kDeleteNickTitle), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '지수');
    await tester.pump();
    await tester.tap(find.text(kDeleteConfirm));
    await settle(tester);
    expect(find.text(kDeleteNickMismatch), findsOneWidget);
    expect(calls, isEmpty);
    await tester.enterText(find.byType(EditableText), '지우');
    await tester.pump();
    await tester.tap(find.text(kDeleteConfirm));
    await settle(tester);
    expect(calls, ['지우']);
    expect(await done, isTrue);
  });

  testWidgets('계정 삭제 2단 확인: 첫 단계에서 취소하면 false, 지우지 않음', (tester) async {
    await _open(tester, size: kPhone);
    final calls = <String>[];
    final done = confirmAccountDelete(tester.element(find.byType(SettingsScreen)), nickname: '지우', delete: (v) async => calls.add(v));
    await settle(tester);
    await tester.tap(find.text('취소'));
    await settle(tester);
    expect(await done, isFalse);
    expect(calls, isEmpty);
  });

  testWidgets('가입 수단 caption: 소셜 수단·켜진 공급자(웹 methodCaption)', (tester) async {
    // 닉네임 계정은 앱에서 붙일 수 있는 Apple·Google을 권함(서버 providers 표와 상관없이 — 카카오는 앱에서 아직 못 붙임)
    expect(methodCaption(methods: const []), kNickMethodCaption);
    expect(kNickMethodCaption, 'Apple이나 Google을 연결하면 다른 기기에서도 이어 써요');
    expect(methodCaption(methods: const ['kakao']), '카카오 계정');
    expect(methodCaption(methods: const ['kakao', 'google']), '카카오 계정 · Google 계정');
    expect(methodCaption(methods: const ['apple']), 'Apple 계정');
    expect(methodCaption(methods: const ['nickname']), kNickMethodCaption);
  });

  testWidgets('글자 배율 2.0 · 다크 · 390 폭: 넘침 없음(맨 아래까지)', (tester) async {
    setTextScale(tester, 2.0);
    await _open(tester, size: kPhone, themeMode: kDark);
    expectNoException(tester);
    await tester.drag(find.byType(SettingsScreen), const Offset(0, -6000));
    await settle(tester);
    expect(find.text(kSettingsSignOut), findsOneWidget);
    expectNoException(tester);
  });
}
