// W1 F4 인스타 연결(명세 §7 F4·§8.2 SM16): 문구(웹 그대로) · 코드 칸·남은 시간·대기 줄 · 복사(light + 토스트) · 2초 폴링
// linked → SM16(비행기 → 칸 접힘 → 도장 heavy + success → 600ms 뒤 완료, 도장 넘김) · expired·invalid(같은 자리 흐림 + [새 코드 받기]
// + warning) · 발급 실패 inline · 코드 재사용(prefs) · [DM 보내러 가기](복사 + 종이비행기) · from=start · 높이 고정 · 글자 배율 2.0 · 다크.

import 'package:flutter/material.dart' show SelectionArea;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/connect/code_cells.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/widgets/offline_band.dart';
import 'package:tripin/ui/widgets/toast.dart';
import 'package:tripin/util/clock.dart';
import 'package:tripin/util/prefs.dart';
import 'package:tripin/ui/widgets/buttons.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';
import '../support/golden.dart';
import 'w1_helpers.dart';

String _code(AppHarness app) => app.container.read(prefsProvider).connectCode!.code;

void main() {
  testWidgets('문구·코드 칸·남은 시간·대기 줄(연결 있는 사용자)', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/connect');
    expect(find.text('다른 인스타 계정을 연결해요'), findsOneWidget);
    // 서비스 계정을 모름 → 코드를 DM으로 보내는 길만(보조 줄 없음) — 지금 동작·#85 뒤 동작 둘 다에 맞는 글
    expect(findText('트리핀 인스타 계정에 아래 코드를 DM으로 보내고, 안내대로 하면 연결돼요'), findsOneWidget);
    expect(findText(kConnectGuideFallback), findsNothing);
    expect(find.text('지금 @jiwoo.trip이 연결돼 있어요'), findsOneWidget);
    expect(find.text('TRIP-'), findsOneWidget);
    expect(find.byType(CodeCells), findsOneWidget);
    expect(find.text('연결을 기다리고 있어요'), findsOneWidget);
    expect(find.textContaining('남음'), findsOneWidget);
    expect(find.text('코드 복사'), findsOneWidget); // 계정을 모르면 [코드 복사] 하나
    expect(find.text('DM 보내러 가기'), findsNothing);
    expect(find.text('나중에 할게요'), findsNothing);
    // 칸: 높이 76, 폭 64(최대), 사이 8
    final cells = tester.getRect(find.byType(CodeCells));
    expect(cells.height, closeTo(76, 0.5));
    expect(connectLeftText(9 * 60 * 1000 + 42 * 1000), '9:42 남음');
    expect(connectLeftText(0), '0:00 남음');
    expect(connectLinkedLine(['a.b', 'c']), '지금 @a.b 외 1개가 연결돼 있어요');
  });

  testWidgets('복사: 칸 누름 → light + 토스트 코드를 복사했어요', (tester) async {
    final rec = recordHaptics(tester);
    final clip = mockClipboard(tester);
    final app = await pumpApp(tester);
    await app.push('/connect');
    await tester.tap(find.byType(CodeCells));
    await tester.pump();
    await tester.pump();
    expect(rec, [Haptic.light]);
    expect(ToastController.instance.currentText, '코드를 복사했어요');
    expect(clip.value, _code(app));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('SM16 시간축: 폴링 linked → 비행기(500ms) → 칸 접힘 → 도장 heavy + success → 600ms 뒤 완료 connected(도장 넘김)', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    await app.push('/connect');
    app.api.setConnectStatus(_code(app), 'linked');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump();
    expect(FlightHost.current!.activeCount, 1); // 비행기가 날아옴
    await tester.pump(const Duration(milliseconds: 510));
    await tester.pump(const Duration(milliseconds: 100));
    // 칸이 오른쪽부터 접히는 중
    expect(find.byType(PassportStamp), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PassportStamp), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(rec.first, Haptic.heavy);
    expect(find.byType(DoneScreen), findsNothing);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 700)); // 도장 뒤 600ms(그 사이 그릴 것이 없어 settle이 먼저 끝남)
    await settle(tester);
    expect(find.byType(DoneScreen), findsOneWidget);
    expect(find.text('인스타 계정을 연결했어요'), findsOneWidget);
    expect(rec, [Haptic.heavy, Haptic.success]); // 완료가 도장을 다시 찍지 않음
    expect(app.container.read(prefsProvider).connectCode, isNull);
  });

  testWidgets('expired: 같은 자리·같은 높이에서 흐려짐 + 코드 시간이 지났어요 + [새 코드 받기] + warning → 새 발급', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    await app.push('/connect');
    final before = tester.getRect(find.byType(CodeCells));
    final first = _code(app);
    app.api.setConnectStatus(first, 'expired');
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.text('코드 시간이 지났어요'), findsOneWidget);
    expect(find.text('새 코드 받기'), findsOneWidget);
    expect(tester.getRect(find.byType(CodeCells)), before);
    expect(tester.widget<CodeCells>(find.byType(CodeCells)).off, isTrue);
    expect(rec, [Haptic.warning]);
    await tester.tap(find.text('새 코드 받기'));
    await settle(tester);
    expect(_code(app), isNot(first));
    expect(find.text('연결을 기다리고 있어요'), findsOneWidget);
    expect(app.api.calls.where((c) => c.method == 'POST' && c.path == '/connect-code').length, 2);
  });

  testWidgets('invalid: 다른 곳에서 새 코드를 받았어요(저장 지움)', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/connect');
    app.api.setConnectStatus(_code(app), 'invalid');
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.text('다른 곳에서 새 코드를 받았어요'), findsOneWidget);
    expect(app.container.read(prefsProvider).connectCode, isNull);
  });

  testWidgets('발급 실패: 코드를 만들지 못했어요 + [다시 시도] → 발급', (tester) async {
    final app = await pumpApp(tester);
    app.api.failNext('POST', '/connect-code', status: 500);
    await app.push('/connect');
    expect(find.text('코드를 만들지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await settle(tester);
    expect(find.byType(CodeCells), findsOneWidget);
  });

  testWidgets('코드 재사용(같은 사용자·60초 넘게 남음·pending) + 계정을 알면 [코드 복사] + [DM 보내러 가기] → 복사 + 종이비행기', (tester) async {
    final rec = recordHaptics(tester);
    mockClipboard(tester);
    final prefs = Prefs.memory()
      ..connectCode = ConnectCodeMemo(
        userId: 1,
        code: 'TRIP-7K2Q',
        expiresAt: AppClock.nowMs() + 9 * 60 * 1000,
        account: 'tripin.app',
        deepLink: 'https://ig.me/m/tripin.app?ref=TRIP-7K2Q',
      );
    final app = await pumpApp(tester, prefs: prefs);
    app.api.setConnectStatus('TRIP-7K2Q', 'pending');
    await app.push('/connect');
    expect(app.api.calls.where((c) => c.method == 'POST' && c.path == '/connect-code'), isEmpty);
    expect(tester.widget<CodeCells>(find.byType(CodeCells)).chars, ['7', 'K', '2', 'Q']);
    // 서비스 계정을 앎 → [DM 보내러 가기] 안내 + '안 열리면' 보조 줄(지금: ref 링크로 바로 연결 · #85 뒤: DM의 [연결하기])
    expect(findText("'DM 보내러 가기'를 누르면 인스타가 열려요. @tripin.app의 안내대로 하면 연결돼요"), findsOneWidget);
    expect(findText('안 열리면 아래 코드를 DM으로 보내도 돼요'), findsOneWidget);
    expect(find.text('DM 보내러 가기'), findsOneWidget);
    // 두 버튼 높이 같음(보조는 내용 폭, 주는 남은 폭)
    final copy = tester.getRect(find.ancestor(of: find.text('코드 복사'), matching: find.byType(TButton)).first);
    final dm = tester.getRect(find.ancestor(of: find.text('DM 보내러 가기'), matching: find.byType(TButton)).first);
    expect(copy.height, dm.height);
    expect(dm.width, greaterThan(copy.width));
    await tester.tap(find.text('DM 보내러 가기'));
    await tester.pump();
    await tester.pump();
    expect(rec, [Haptic.light]);
    expect(FlightHost.current!.activeCount, 1);
    await settle(tester);
  });

  testWidgets('from=start: 연결이 있으면 코드 없이 pop(/places) · 없으면 바닥 나중에 할게요(CtaBar 위 끝 686)', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/connect?from=start');
    expect(find.byType(ConnectScreen), findsNothing);
    expect(app.location, startsWith('/places'));
    expect(app.api.calls.where((c) => c.path == '/connect-code'), isEmpty);
  });

  testWidgets('from=start(새 사용자): 나중에 할게요 44 · 버튼 줄 698~754', (tester) async {
    final app = await pumpApp(tester, api: await newUserApi());
    await app.push('/connect?from=start');
    expect(find.text('인스타 계정을 연결해요'), findsOneWidget);
    expect(find.text('나중에 할게요'), findsOneWidget);
    final btn = tester.getRect(find.ancestor(of: find.text('코드 복사'), matching: find.byType(TButton)).first);
    expect(btn.top, closeTo(698, 0.5));
    expect(btn.bottom, closeTo(754, 0.5));
    await tester.tap(find.text('나중에 할게요'));
    await settle(tester);
    expect(app.location, startsWith('/places'));
  });

  testWidgets('오프라인: 띠는 위 바 아래(뒤로를 덮지 않음), 칸·시간은 그대로', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/connect');
    app.api.offline.set(true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getRect(find.byType(OfflineBand).last).top, 47 + 56);
    expectNotCoveredByBand(tester, find.bySemanticsLabel('뒤로').last);
    expect(find.byType(CodeCells), findsOneWidget);
    app.api.offline.set(false);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('복사 실패: 칸 글자를 고를 수 있게(SelectionArea) + 길게 눌러 복사해 주세요', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') throw PlatformException(code: 'denied');
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final app = await pumpApp(tester);
    await app.push('/connect');
    final before = tester.getRect(find.byType(CodeCells));
    await tester.tap(find.text('코드 복사'));
    await tester.pump();
    await tester.pump();
    expect(find.text('길게 눌러 복사해 주세요'), findsOneWidget);
    expect(tester.widget<CodeCells>(find.byType(CodeCells)).selectable, isTrue);
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(tester.getRect(find.byType(CodeCells)), before); // 높이·자리 그대로
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('움직임 줄이기 SM16: 비행 없이 도장 끝 모습 + heavy·success → 완료', (tester) async {
    setReduceMotion(tester);
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    await app.push('/connect');
    app.api.setConnectStatus(_code(app), 'linked');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 700));
    await settle(tester);
    expect(rec, [Haptic.heavy, Haptic.success]);
    expect(find.byType(DoneScreen), findsOneWidget);
  });

  testWidgets('글자 배율 2.0 · 다크: 넘침 없음', (tester) async {
    setTextScale(tester, 2.0);
    final app = await pumpApp(tester, api: await newUserApi(), themeMode: kDark);
    await app.push('/connect?from=start');
    expectNoException(tester);
  });
}
