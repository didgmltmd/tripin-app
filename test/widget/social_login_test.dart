// 계정·로그인 연결(2026-12-10 주인 결정): 앱 로그인이 서버 계정 하나에 확실히 이어지게.
// ① 로그인 시트: Apple·Google 성공(새 계정·예전 계정) · 503(Apple 서버 설정 없음 — 운영 지금) · 401(토큰 거절 — 다시 로그인 시트를 열지 않음)
//    · SDK 닫음(조용히) · SDK 못 씀 · 기다림 모양 · 인스타로 찾기 단계(start만) → /connect?from=recover
// ② 설정 '로그인 수단': [연결하기] → 지금 계정에 붙음(연결됨 · 토스트 · 닉네임 계정 경고 사라짐) · 409 · 503
// ③ 로그아웃 막아 세우기: Google로 계속하기 → 붙인 뒤 확인 없이 로그아웃 · 409면 시트 그대로
// ④ 인스타 되찾기: 연결 코드 상태 linked + recovered → 세션·캐시가 예전 계정 것으로, 토스트, /places
// 기기 SDK는 가짜(FakeNativeAuth — support/fake_native_auth.dart), 서버는 FakeApi(POST /auth/:provider/native 흉내).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/copy/copy.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/copy/social_copy.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/auth/login_sheet.dart';
import 'package:tripin/features/auth/require_login.dart';
import 'package:tripin/features/auth/sign_out.dart';
import 'package:tripin/features/auth/social_login.dart' show socialAvailable;
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/settings/settings_copy.dart';
import 'package:tripin/features/settings/settings_screen.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/platform/native_auth.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/social_button.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

const _tall = Size(390, 2600);

Iterable<FakeCall> _native(AppHarness app, [String? provider]) =>
    app.api.calls.where((c) => c.method == 'POST' && c.path.startsWith('/auth/${provider ?? ''}') && c.path.endsWith('/native'));

bool _loggedOut(AppHarness app) => app.api.calls.any((c) => c.method == 'POST' && c.path == '/logout');

/// 로그아웃 상태에서 로그인 시트(start)를 연다
Future<(AppHarness, Future<User?>)> _openLogin(WidgetTester tester, {LoginReason reason = LoginReason.start}) async {
  final app = await pumpApp(tester, loggedIn: false);
  final f = requireLogin(app.rootContext, reason);
  await settle(tester);
  return (app, f);
}

Future<AppHarness> _openSettings(WidgetTester tester, {FakeApi? api}) async {
  final app = await pumpApp(tester, size: _tall, api: api);
  await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
  await settle(tester);
  expect(find.byType(SettingsScreen), findsOneWidget);
  return app;
}

void main() {
  tearDown(dismissToast);

  group('① 로그인 시트', () {
    testWidgets('Google 성공(처음): 새 계정으로 로그인 → 시트가 user로 닫힘 · methods google · success 햅틱 · 본문 idToken', (tester) async {
      final rec = recordHaptics(tester);
      final (app, f) = await _openLogin(tester);
      expect(find.text(loginTitle(LoginReason.start, noSocial: false)), findsOneWidget);
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      final u = await f;
      expect(u, isNotNull);
      expect(app.container.read(sessionProvider).user?.id, u!.id);
      expect(app.container.read(sessionProvider).methods, ['google']);
      expect(RouteWatch.root.popups, isEmpty);
      expect(rec, [Haptic.success]);
      final call = _native(app, 'google').single;
      expect(call.body, {'idToken': 'ok:sub-1'});
      expect(app.nativeAuth.calls, [SocialProvider.google]);
    });

    testWidgets('Apple 성공: 본문 identityToken·nonce(원문)·authorizationCode·name → 새 계정 닉네임이 Apple 이름', (tester) async {
      final auth = FakeNativeAuth()..name = '양희승';
      final app = await pumpApp(tester, loggedIn: false, nativeAuth: auth);
      final f = requireLogin(app.rootContext, LoginReason.view);
      await settle(tester);
      await tester.tap(find.text(socialContinue('apple')));
      await settle(tester);
      expect((await f)?.nickname, '양희승');
      final body = _native(app, 'apple').single.body! as Map;
      expect(body['identityToken'], 'ok:sub-1');
      expect(body['nonce'], 'raw-nonce');
      expect(body['authorizationCode'], 'code');
      expect(body['name'], '양희승');
    });

    testWidgets('예전 계정이 있는 로그인: 그 계정(인스타 연결 포함)으로 들어감 → 온보딩은 연결 화면을 건너뜀', (tester) async {
      final api = FakeApi.fromFixtures(loggedIn: false);
      api.addIdentity('google', 'sub-1', {'id': 1, 'nickname': '지우'}, links: [
        {'username': 'jiwoo.trip', 'linkedAt': 1796352354230},
      ]);
      final app = await pumpApp(tester, api: api, loggedIn: false, location: '/onboarding');
      await tester.tap(find.text(kSignupButton)); // 온보딩 [시작하기]
      await settle(tester);
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      final s = app.container.read(sessionProvider);
      expect(s.user?.id, 1);
      expect(s.user?.nickname, '지우');
      expect(s.links, isNotEmpty);
      expect(app.location, startsWith('/places'));
      expect(find.byType(ConnectScreen), findsNothing);
    });

    testWidgets('503(Apple 서버 설정 없음 — 운영 지금): 서버 문구 토스트 + error 햅틱, 시트는 그대로, 넘침·예외 없음', (tester) async {
      final rec = recordHaptics(tester);
      final (app, _) = await _openLogin(tester);
      app.api.nativeConfigured.remove('apple');
      await tester.tap(find.text(socialContinue('apple')));
      await settle(tester);
      expect(ToastController.instance.currentText, 'Apple 로그인이 아직 설정되지 않았어요');
      expect(rec, [Haptic.error]);
      expect(RouteWatch.root.popups.length, 1, reason: '로그인 시트는 열린 채');
      expect(app.container.read(sessionProvider).user, isNull);
      expect(tester.takeException(), isNull);
      // 버튼이 돌아와 다시 누를 수 있음(Google은 됨)
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      expect(app.container.read(sessionProvider).user, isNotNull);
    });

    testWidgets('401(토큰 거절): 서버 문구 토스트 · 다시 로그인 시트를 겹쳐 열지 않음', (tester) async {
      final (app, _) = await _openLogin(tester);
      app.api.failNext('POST', '/auth/google/native', status: 401, error: '로그인을 확인하지 못했어요');
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      expect(ToastController.instance.currentText, '로그인을 확인하지 못했어요');
      expect(RouteWatch.root.popups.length, 1);
      expect(find.text(loginTitle(LoginReason.expired)), findsNothing);
    });

    testWidgets('502: 서버 문구 그대로', (tester) async {
      final (app, _) = await _openLogin(tester);
      app.api.failNext('POST', '/auth/google/native', status: 502, error: '잠시 후 다시 시도해 주세요');
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      expect(ToastController.instance.currentText, '잠시 후 다시 시도해 주세요');
    });

    testWidgets('SDK 창을 닫음: 요청·토스트·햅틱 없음 · SDK 못 씀: 그 로그인을 쓸 수 없다는 토스트', (tester) async {
      final rec = recordHaptics(tester);
      final (app, _) = await _openLogin(tester);
      app.nativeAuth.failWith = NativeAuthFailure.cancelled;
      await tester.tap(find.text(socialContinue('apple')));
      await settle(tester);
      expect(_native(app), isEmpty);
      expect(ToastController.instance.currentText, isNull);
      expect(rec, isEmpty);
      app.nativeAuth.failWith = NativeAuthFailure.unavailable;
      await tester.tap(find.text(socialContinue('apple')));
      await settle(tester);
      expect(ToastController.instance.currentText, socialUnavailableText('apple'));
      app.nativeAuth.failWith = NativeAuthFailure.failed;
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      expect(ToastController.instance.currentText, kSocialFailedText);
      expect(rec, [Haptic.error, Haptic.error]);
    });

    testWidgets('기다리는 동안: 누른 버튼만 점 세 개, 나머지 꺼짐 · 높이 그대로', (tester) async {
      final (app, _) = await _openLogin(tester);
      final gate = Completer<void>();
      app.nativeAuth.gate = gate;
      final sheetH = tester.getSize(find.byType(SocialButton).first).height;
      await tester.tap(find.text(socialContinue('apple')));
      await tester.pump();
      final apple = tester.widget<SocialButton>(find.byWidgetPredicate((w) => w is SocialButton && w.provider == 'apple'));
      final google = tester.widget<SocialButton>(find.byWidgetPredicate((w) => w is SocialButton && w.provider == 'google'));
      expect(apple.loading, isTrue);
      expect(google.onPressed, isNull);
      expect(tester.getSize(find.byType(SocialButton).first).height, sheetH);
      gate.complete();
      await settle(tester);
      expect(RouteWatch.root.popups, isEmpty);
    });

    testWidgets('고르기 단계는 스크롤 없이 다 보임(390×844) · 닉네임으로 갔다가 돌아와도 높이 그대로', (tester) async {
      await _openLogin(tester);
      final sheet = tester.getRect(find.byType(AppSheetBody));
      for (final t in [socialContinue('apple'), socialContinue('google'), kNicknameStart, kRecoverEntry]) {
        expect(tester.getRect(find.text(t)).bottom, lessThanOrEqualTo(sheet.bottom), reason: t);
      }
      await chooseNickname(tester);
      expect(tester.getRect(find.byType(AppSheetBody)).height, sheet.height);
      await tester.tap(find.text(kLoginBack));
      await settle(tester);
      expect(find.text(kNicknameStart), findsOneWidget);
      expect(tester.getRect(find.byType(AppSheetBody)).height, sheet.height);
      expect(tester.takeException(), isNull);
    });

    testWidgets('인스타로 찾기(start만): 찾기 단계(제목·도움·[코드 받기]) → 가입 → /connect?from=recover(찾기 안내)', (tester) async {
      final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
      await tester.tap(find.text(kSignupButton));
      await settle(tester);
      await tester.tap(find.text(kRecoverEntry));
      await settle(tester);
      expect(find.text(kRecoverTitle), findsOneWidget);
      expect(findText(kRecoverSub), findsOneWidget);
      expect(find.text(kRecoverNote), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '돌아온 곰');
      await tester.pump();
      await tester.tap(find.text(kRecoverSubmit));
      await settle(tester);
      expect(app.container.read(sessionProvider).user?.nickname, '돌아온 곰');
      expect(app.location, '/connect?from=recover');
      expect(find.text(kConnectRecoverTitle), findsOneWidget);
      expect(findText(connectRecoverGuideCodeOnly(null)), findsOneWidget);
      expect(findText(kConnectRecoverNote), findsOneWidget);
      expect(find.text(kConnectLater), findsOneWidget);
      // 다음 로그인에는 찾기 요청이 남지 않음
      expect(takeRecoverAsked(), isFalse);
    });
  });

  group('검토 후속: 겹침·linked false·뜻밖의 예외·서버가 끈 로그인', () {
    testWidgets('[1] 앱 복귀 확인(로그인 전 값으로 정해진 낡은 GET /session)과 겹쳐도 로그인 뒤 세션은 새 계정(fresh 확인)', (tester) async {
      final (app, f) = await _openLogin(tester);
      final hold = Completer<void>();
      var first = true;
      app.api.lateGate = (m, p) async {
        if (m == 'GET' && p == '/session' && first) {
          first = false;
          await hold.future;
        }
      };
      unawaited(app.container.read(sessionProvider.notifier).refresh()); // 앱 복귀 확인 — 서버는 이미 '로그아웃'으로 답을 정함
      await tester.pump();
      await tester.tap(find.text(socialContinue('google')));
      await tester.pump();
      await tester.pump();
      hold.complete();
      await settle(tester);
      expect(await f, isNotNull);
      expect(app.container.read(sessionProvider).user, isNotNull, reason: '낡은 응답(user null)으로 끝나지 않음');
      expect(app.container.read(sessionProvider).methods, ['google']);
    });

    testWidgets('[1] 계정 바뀜 정리는 한 곳: 앱 복귀의 보통 확인이 바뀜을 봐도 위치 찾기를 풀고 보이는 저장을 새 계정 것으로 다시 받음', (tester) async {
      final api = await newUserApi();
      final app = await pumpApp(tester, api: api);
      final save = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.first;
      app.container.read(relocatingProvider).start(save);
      expect(app.container.read(relocatingProvider).ids, isNotEmpty);
      int gets() => app.api.calls.where((c) => c.method == 'GET' && c.path == '/saves').length;
      final before = gets();
      app.api.serverSession['user'] = {'id': 1, 'nickname': '지우'}; // 서버가 세션을 예전 계정으로 옮김(되찾기)
      await app.container.read(sessionProvider.notifier).refresh(); // fresh 아님 — 앱 복귀 경로
      await tester.pump();
      expect(app.container.read(sessionProvider).user?.id, 1);
      expect(app.container.read(relocatingProvider).ids, isEmpty);
      expect(gets(), greaterThan(before));
    });

    testWidgets('[2] 막아 세우기: 서버 세션이 이미 끊겨 linked false면 로그아웃하지 않고 알림 + 시트만 닫음', (tester) async {
      final app = await pumpApp(tester);
      unawaited(confirmSignOut(app.rootContext));
      await settle(tester);
      app.api.serverSession['user'] = null; // 서버 쪽 세션 끊김(앱은 아직 로그인으로 앎)
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      expect(_loggedOut(app), isFalse, reason: '서버가 들여보낸 새 계정을 바로 로그아웃시키지 않음');
      expect(ToastController.instance.currentText, socialRelogText('google'));
      expect(find.byType(SignOutGuardBody), findsNothing);
      expect(app.container.read(sessionProvider).user?.id, isNot(1));
    });

    testWidgets('[2] 설정 연결: linked false면 연결했어요가 아니라 새로 들어왔어요', (tester) async {
      final app = await _openSettings(tester);
      app.api.serverSession['user'] = null;
      await tester.tap(find.text(socialLinkLabel('google')));
      await settle(tester);
      expect(ToastController.instance.currentText, socialRelogText('google'));
    });

    testWidgets('[3] 되찾기 뒤 세션 확인이 실패해 아직 새 계정이면 그 이름으로 부르지 않음(한 번 더 확인 뒤 이름 없는 문구)', (tester) async {
      final api = await newUserApi(nickname: '돌아온 곰');
      final app = await pumpApp(tester, api: api);
      await app.push('/connect');
      final code = app.container.read(prefsProvider).connectCode!.code;
      app.api.recoverOnStatus(code, {'id': 1, 'nickname': '지우'});
      for (var i = 0; i < 4; i++) {
        app.api.failNext('GET', '/session', status: 500); // 확인 두 번 × (GET 한 번 다시 보내기)
      }
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(ToastController.instance.currentText, kRecoveredGenericText);
      expect(app.api.calls.where((c) => c.method == 'GET' && c.path == '/session').length, greaterThanOrEqualTo(4), reason: '한 번 더 확인');
    });

    testWidgets('[3] 첫 확인만 실패하면 한 번 더 확인해 예전 계정 이름으로', (tester) async {
      final api = await newUserApi(nickname: '돌아온 곰');
      final app = await pumpApp(tester, api: api);
      await app.push('/connect');
      final code = app.container.read(prefsProvider).connectCode!.code;
      app.api.recoverOnStatus(code, {'id': 1, 'nickname': '지우'});
      app.api.failNext('GET', '/session', status: 500);
      app.api.failNext('GET', '/session', status: 500);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(ToastController.instance.currentText, recoveredText('지우'));
    });

    testWidgets('[4] SDK가 뜻밖의 예외를 던져도 버튼이 기다림으로 굳지 않고 일반 오류 토스트(시트·설정 줄)', (tester) async {
      final (app, _) = await _openLogin(tester);
      app.nativeAuth.throwOther = StateError('channel');
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      expect(ToastController.instance.currentText, kSocialFailedText);
      final google = tester.widget<SocialButton>(find.byWidgetPredicate((w) => w is SocialButton && w.provider == 'google'));
      expect(google.loading, isFalse);
      expect(google.onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('[6] 서버가 Apple을 켜지 않았으면(providers apple false) 시트·설정·막아 세우기에 Apple 버튼·줄이 없음', (tester) async {
      final api = FakeApi.fromFixtures();
      api.nativeConfigured.remove('apple');
      final app = await pumpApp(tester, api: api, size: _tall);
      expect(app.container.read(sessionProvider).providers['apple'], isFalse);
      await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
      await settle(tester);
      expect(find.text(socialLinkLabel('apple')), findsNothing);
      expect(find.text(socialLinkLabel('google')), findsOneWidget);
      unawaited(confirmSignOut(app.rootContext));
      await settle(tester);
      expect(find.text(socialContinue('apple')), findsNothing);
      expect(find.text(socialContinue('google')), findsOneWidget);
    });

    testWidgets('[6] 로그인 시트: 둘 다 꺼져 있으면 소셜 버튼·또는 없이 닉네임 시작만', (tester) async {
      final api = FakeApi.fromFixtures(loggedIn: false);
      api.nativeConfigured.clear();
      final app = await pumpApp(tester, api: api, loggedIn: false);
      unawaited(requireLogin(app.rootContext, LoginReason.start));
      await settle(tester);
      expect(find.byType(SocialButton), findsNothing);
      expect(find.text(kLoginOr), findsNothing);
      expect(find.text(kNicknameStart), findsOneWidget);
    });

    testWidgets('[6] providers에 값이 없으면(옛 서버) 그대로 그림', (tester) async {
      final (app, _) = await _openLogin(tester);
      expect(socialAvailable(app.container.read(sessionProvider), SocialProvider.apple), isTrue);
      expect(find.byType(SocialButton), findsNWidgets(2));
      expect(socialAvailable(const SessionState(), SocialProvider.google), isTrue);
    });
  });

  group('② 설정 로그인 수단', () {
    testWidgets('Apple·Google 줄은 [연결하기] → Google 누름 → 지금 계정에 붙음: 연결됨 · 토스트 · 닉네임 계정 경고 사라짐', (tester) async {
      final rec = recordHaptics(tester);
      final app = await _openSettings(tester);
      expect(findText(kNickAccountNote), findsOneWidget);
      expect(find.text(kSocialConnect), findsNWidgets(2));
      await tester.tap(find.text(socialLinkLabel('google')));
      await settle(tester);
      final s = app.container.read(sessionProvider);
      expect(s.user?.id, 1, reason: '같은 계정에 붙음(로그인 상태)');
      expect(s.methods, ['google']);
      expect(ToastController.instance.currentText, socialLinkedText('google'));
      expect(rec, [Haptic.success]);
      expect(find.text(kSocialConnected), findsOneWidget);
      expect(find.text(kSocialConnect), findsOneWidget, reason: 'Apple은 아직 연결하기');
      expect(findText(kNickAccountNote), findsNothing);
      expect(_native(app, 'google').single.body, {'idToken': 'ok:sub-1'});
    });

    testWidgets('409(그 로그인이 다른 계정 것): 어느 로그인인지 말하는 토스트, 줄은 연결하기 그대로, 계정 그대로', (tester) async {
      final api = FakeApi.fromFixtures();
      api.addIdentity('google', 'sub-1', {'id': 77, 'nickname': '남'});
      final app = await _openSettings(tester, api: api);
      await tester.tap(find.text(socialLinkLabel('google')));
      await settle(tester);
      expect(ToastController.instance.currentText, socialTakenText('google'));
      expect(app.container.read(sessionProvider).user?.id, 1);
      expect(app.container.read(sessionProvider).methods, isEmpty);
      expect(find.text(kSocialConnect), findsNWidgets(2));
    });

    testWidgets('503(Apple 서버 설정 없음): 서버 문구 토스트 · 예외 없음', (tester) async {
      final app = await _openSettings(tester);
      app.api.nativeConfigured.remove('apple');
      await tester.tap(find.text(socialLinkLabel('apple')));
      await settle(tester);
      expect(ToastController.instance.currentText, 'Apple 로그인이 아직 설정되지 않았어요');
      expect(tester.takeException(), isNull);
    });

    testWidgets('이미 붙은 줄은 연결됨이고 누름 없음(SDK를 부르지 않음)', (tester) async {
      final app = await pumpApp(tester, size: _tall);
      app.api.serverSession['methods'] = ['apple'];
      await app.container.read(sessionProvider.notifier).refresh();
      await tester.tap(find.bySemanticsLabel(kSettingsAvatarLabel));
      await settle(tester);
      await tester.tap(find.text(socialLinkLabel('apple')));
      await settle(tester);
      expect(app.nativeAuth.calls, isEmpty);
      expect(find.text('Apple 계정'), findsOneWidget, reason: '프로필 머리 caption');
    });
  });

  group('③ 로그아웃 막아 세우기(닉네임 계정)', () {
    testWidgets('안내 + Apple·Google로 계속하기 → Google 붙인 뒤 확인 없이 로그아웃(/onboarding)', (tester) async {
      final app = await pumpApp(tester);
      unawaited(confirmSignOut(app.rootContext));
      await settle(tester);
      expect(findText(kSignOutLinkLead), findsOneWidget);
      expect(find.text(socialContinue('apple')), findsOneWidget);
      // 주 길(소셜)이 [로그아웃 안 함]보다 위, 위험 글자는 맨 아래
      expect(tester.getCenter(find.text(socialContinue('google'))).dy, lessThan(tester.getCenter(find.text(kSignOutKeep)).dy));
      expect(tester.getCenter(find.text(kSignOutKeep)).dy, lessThan(tester.getCenter(find.text(kSignOutAnyway)).dy));
      await tester.tap(find.text(socialContinue('google')));
      await settle(tester);
      final paths = [for (final c in app.api.calls) if (c.method == 'POST') c.path];
      expect(paths.indexOf('/auth/google/native'), lessThan(paths.indexOf('/logout')), reason: '붙인 뒤 로그아웃');
      expect(find.text(kSignOutFinalTitle), findsNothing, reason: '이제 다시 들어올 수 있어 2단 확인 없음');
      expect(app.location, '/onboarding');
      expect(ToastController.instance.currentText, kSignedOutText);
    });

    testWidgets('409: 토스트, 시트 그대로, 로그아웃 안 함', (tester) async {
      final api = FakeApi.fromFixtures();
      api.addIdentity('apple', 'sub-1', {'id': 77, 'nickname': '남'});
      final app = await pumpApp(tester, api: api);
      unawaited(confirmSignOut(app.rootContext));
      await settle(tester);
      await tester.tap(find.text(socialContinue('apple')));
      await settle(tester);
      expect(ToastController.instance.currentText, socialTakenText('apple'));
      expect(find.byType(SignOutGuardBody), findsOneWidget);
      expect(_loggedOut(app), isFalse);
    });
  });

  group('④ 인스타 되찾기(백엔드 #86)', () {
    testWidgets('연결 코드 상태 linked + recovered → 예전 계정으로 세션·캐시 교체 + 토스트 + /places(완료 화면 없음)', (tester) async {
      final rec = recordHaptics(tester);
      final api = await newUserApi(nickname: '돌아온 곰');
      final app = await pumpApp(tester, api: api);
      final newId = app.container.read(sessionProvider).user!.id;
      final oldSave = Map<String, Object?>.of(app.api.serverSaves.first);
      await app.push('/connect?from=recover');
      final code = app.container.read(prefsProvider).connectCode!.code;
      final savesBefore = app.api.calls.where((c) => c.method == 'GET' && c.path == '/saves').length;
      app.api.recoverOnStatus(code, {'id': 1, 'nickname': '지우'}, username: 'jiwoo.trip', links: [
        {'username': 'jiwoo.trip', 'linkedAt': 1796352354230},
      ], saves: [oldSave]);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      final s = app.container.read(sessionProvider);
      expect(s.user?.id, 1);
      expect(s.user?.id, isNot(newId));
      expect(s.links, isNotEmpty);
      expect(ToastController.instance.currentText, recoveredText('지우'));
      expect(rec, [Haptic.success]);
      expect(app.location, startsWith('/places'));
      expect(find.byType(ConnectScreen), findsNothing);
      // 보이는 저장 목록을 예전 계정 것으로 다시 받음
      expect(app.api.calls.where((c) => c.method == 'GET' && c.path == '/saves').length, greaterThan(savesBefore));
      expect(app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)?.map((x) => x.id), [oldSave['id']]);
    });

    testWidgets('보통 연결 화면에서도 recovered면 같은 처리(코드를 글로 보내 되찾은 경우)', (tester) async {
      final api = await newUserApi();
      final app = await pumpApp(tester, api: api);
      await app.push('/connect');
      final code = app.container.read(prefsProvider).connectCode!.code;
      app.api.recoverOnStatus(code, {'id': 1, 'nickname': '지우'});
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(app.container.read(sessionProvider).user?.id, 1);
      expect(ToastController.instance.currentText, recoveredText('지우'));
    });
  });
}

