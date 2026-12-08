// W1 F3 릴스 옮기기(명세 §7 F3): 문구(웹 그대로) · 부채꼴(3장, ±8°, 아래 12) · 행 → V1 readonly · [옮기기] 성공(비행 → 완료 linked)
// · 400 used/expired → 상태 화면 · 그 밖 실패 토스트 · 로그아웃 글자 · 불러오는 중 · 오프라인 · 글자 배율 2.0 · 다크 · 움직임 줄이기.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/status_copy.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/link/link_screen.dart';
import 'package:tripin/features/status/status_screen.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/reel/reel_card.dart';
import 'package:tripin/ui/widgets/skeleton.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

void main() {
  setUp(useQuietFrames);

  testWidgets('문구·부채꼴·임시 보관함 행', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/link?t=TEST_LINK');
    expect(find.text('@jiwoo.trip'), findsOneWidget);
    expect(find.text('인스타 DM으로 보낸 릴스'), findsOneWidget);
    expect(findText('보낸 릴스 2개를 내 장소로 옮길까요?'), findsOneWidget);
    expect(findText('한 번 연결하면 다음부터는 DM만 보내도 바로 저장돼요.'), findsOneWidget);
    expect(find.text('임시 보관함'), findsOneWidget);
    expect(find.text('지우님 계정으로 옮기기'), findsOneWidget);
    expect(find.byType(ReelPoster), findsNWidgets(2));
    // 부채꼴: 위 바 아래, 카드 104×185(회전 포함 상자라 폭 ≥ 104)
    final cards = find.byType(ReelPoster).evaluate().map((e) => tester.getRect(find.byWidget(e.widget))).toList();
    for (final r in cards) {
      expect(r.top, greaterThanOrEqualTo(47 + 56 - 1));
    }
  });

  testWidgets('글자 규칙: 로그아웃이면 로그인하고 옮기기 · 0개면 연결 글자', (tester) async {
    expect(linkAction(nickname: null, n: 2), '로그인하고 옮기기');
    expect(linkAction(nickname: null, n: 0), '로그인하고 연결하기');
    expect(linkAction(nickname: '지우', n: 0), '지우님 계정에 연결하기');
    expect(linkTitle(0), '인스타 계정을 연결할까요?');
    final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
    await app.push('/link?t=TEST_LINK');
    expect(find.text('로그인하고 옮기기'), findsOneWidget);
  });

  testWidgets('[옮기기] 성공: success → 카드가 장소 탭 자리로 날아감(80ms 간격) → 완료 linked', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    await app.push('/link?t=TEST_LINK');
    await tester.tap(find.text('지우님 계정으로 옮기기'));
    for (var i = 0; i < 6 && FlightHost.current!.activeCount == 0; i++) {
      await tester.pump();
    }
    expect(rec, [Haptic.success]);
    expect(FlightHost.current!.activeCount, 1); // 첫 카드
    await tester.pump(const Duration(milliseconds: 90));
    expect(FlightHost.current!.activeCount, 2); // 80ms 뒤 둘째 카드
    await settle(tester);
    expect(find.byType(DoneScreen), findsOneWidget);
    final s = tester.widget<DoneScreen>(find.byType(DoneScreen)).state as DoneLinked;
    expect(s.moved, 2);
    expect(s.username, 'jiwoo.trip');
    expect(findText('릴스 2개를 내 장소로 옮겼어요'), findsOneWidget);
  });

  testWidgets('그 밖 실패(500) → 토스트 + error, 기다림 풀림 · 만료 토큰 → X linkExpired · 없는 토큰 → X linkInvalid', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    app.api.failNext('POST', '/link/TEST_LINK/claim', status: 500);
    await app.push('/link?t=TEST_LINK');
    await tester.tap(find.text('지우님 계정으로 옮기기'));
    await settle(tester);
    expect(ToastController.instance.currentText, isNotNull);
    expect(rec, [Haptic.error]);
    expect(find.byType(LinkScreen), findsOneWidget);
    expect(find.text('지우님 계정으로 옮기기'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.push('/link?t=EXPIRED');
    expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.linkExpired);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.push('/link?t=NOPE');
    expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.linkInvalid);
  });

  testWidgets('같은 링크를 다른 곳에서 이미 옮김 → claim 400 {status: used} → 그 자리에서 X linkUsed', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/link?t=TEST_LINK');
    // 서버 쪽에서 먼저 옮겨진 상태로 바꿈
    app.api.addLink('TEST_LINK', {'status': 'used', 'username': 'jiwoo.trip'});
    await tester.tap(find.text('지우님 계정으로 옮기기'));
    await settle(tester);
    expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.linkUsed);
  });

  testWidgets('행 누름 → V1 readonly', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/link?t=TEST_LINK');
    await tester.tap(find.byType(ReelPoster).first);
    await settle(tester);
    final v = tester.widget<ViewerScreen>(find.byType(ViewerScreen));
    expect(v.ctx, isA<ReadonlyViewerContext>());
  });

  testWidgets('불러오는 중(200ms 뒤 스켈레톤) · 오프라인 → X offline', (tester) async {
    final app = await pumpApp(tester);
    final gate = Completer<void>();
    app.api.gate = (m, p) => p.startsWith('/link') ? gate.future : Future.value();
    unawaited(app.router.push('/link?t=TEST_LINK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(SkRows), findsNothing);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(SkRows), findsOneWidget);
    gate.complete();
    await settle(tester);
    expect(find.text('임시 보관함'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    app.api.gate = null;
    app.api.offlineMode = true;
    await app.push('/link?t=TEST_LINK');
    expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind, StatusKind.offline);
  });

  testWidgets('글자 배율 2.0 · 다크 · 움직임 줄이기: 넘침 없음 · 비행 없이 완료', (tester) async {
    setTextScale(tester, 2.0);
    setReduceMotion(tester);
    final app = await pumpApp(tester, themeMode: kDark);
    await app.push('/link?t=TEST_LINK');
    expectNoException(tester);
    await tester.ensureVisible(find.textContaining('계정으로 옮기기'));
    await tester.tap(find.textContaining('계정으로 옮기기'));
    await tester.pump();
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    await settle(tester);
    expect(find.byType(DoneScreen), findsOneWidget);
    expectNoException(tester);
  });
}
