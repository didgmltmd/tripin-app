// 키보드·글 입력 포커스(platform/keyboard.dart) — 실기기 TestFlight 빌드 2 보고(2026-12-09):
// (a) 닉네임 시트 [시작하기] 뒤 연결 화면으로 넘어가도 키보드가 따라옴 · (b) 남은 입력 포커스 때문에 장소 목록 폴러가 매 회차를 건너뜀.
// ① 닉네임 시트 → [시작하기] → 연결 화면: 주 포커스가 글 입력이 아님 · 키보드 닫힘 · 포커스는 시트가 닫히기 '전에' 풀림(unfocus 후 이동)
// ② 탭 가지가 바뀌면(주소 이동 포함) 숨은 가지에 입력 포커스가 남지 않음(라우트 바뀜과 같은 규칙)
// ③ 빈 곳 누름(iOS 손가락): 입력 밖이면 닫힘 · 입력칸의 [지우기]·바닥 행동 줄은 입력 안 · 준비물 칸도 같은 공용 입력
// ④ 목록을 손으로 끌면 닫힘(앱 ScrollBehavior onDrag)
// ⑤ 폴러 '입력 중' = 보이는 현재 라우트의 입력칸 + 키보드가 올라와 있음만: 다른 라우트에 남은 포커스·내려간 키보드로는 멈추지 않음
// ⑥ 앱이 앞으로 돌아오면 즉시 1회는 입력 중이어도 돈다(정기 회차는 계속 건너뜀)
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/trip/tabs/check_parts.dart';
import 'package:tripin/platform/keyboard.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/sheets/confirm_sheet.dart';
import 'package:tripin/ui/sheets/prompt_sheet.dart';
import 'package:tripin/ui/widgets/cta_bar.dart';
import 'package:tripin/ui/widgets/field.dart';
import 'package:tripin/ui/widgets/icon_btn.dart';

import '../support/app_harness.dart';
import '../support/w4_support.dart';
import 'w1_helpers.dart';

/// 라우트가 바뀌는 그 순간(관찰자 알림)에 글 입력 포커스가 남아 있었는지 적는다(RouteWatch 다음에 불림)
class _FocusAtChange extends NavigatorObserver {
  final events = <({String what, Route<dynamic> route, bool text})>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => events.add((what: 'push', route: route, text: textFocused));

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => events.add((what: 'pop', route: route, text: textFocused));
}

/// 키보드가 올라온 것처럼(뷰 viewInsets — 앱과 같은 길로 읽힘)
void _keyboard(WidgetTester tester, {required bool up}) {
  tester.view.viewInsets = FakeViewPadding(bottom: up ? 336 * tester.view.devicePixelRatio : 0);
  addTearDown(tester.view.resetViewInsets);
}

int _savesGets(AppHarness app) => app.api.calls.where((c) => c.method == 'GET' && c.path == '/saves').length;

/// 4초 폴링 한 바퀴보다 조금 더(작은 걸음으로 — 타이머·애니메이션이 함께 돈다)
Future<void> _oneRound(WidgetTester tester) => pumpFor(tester, const Duration(milliseconds: 4500), step: const Duration(milliseconds: 100));

/// 장소 화면 위에 입력 시트(자동 포커스)를 연다
Future<void> _openPrompt(WidgetTester tester, AppHarness app) async {
  unawaited(showPromptSheet(app.rootContext, title: '이름 바꾸기', label: '이름', initial: '우산', max: 60));
  await settle(tester);
  expect(textFocused, isTrue, reason: '입력 시트는 자동 포커스');
}

FocusNode _promptFocus(WidgetTester tester) =>
    tester.widget<EditableText>(find.descendant(of: find.byType(PromptSheetBody), matching: find.byType(EditableText))).focusNode;

void main() {
  testWidgets('① 닉네임 시트 입력 → [시작하기] → 연결 화면: 주 포커스가 글 입력이 아니고 키보드 닫힘, 포커스는 시트가 닫히기 전에 풀림', (tester) async {
    final rec = _FocusAtChange();
    final app = await pumpApp(tester, loggedIn: false, location: '/onboarding', extraObservers: [rec]);
    app.api.latency = const Duration(milliseconds: 300); // 실기기처럼 가입 요청이 시간이 걸림(그동안 입력칸은 잠김)
    await tester.tap(find.text('시작하기'));
    await settle(tester);
    _keyboard(tester, up: true);
    await tester.enterText(find.byType(EditableText), '새 친구');
    await tester.pump();
    expect(textFocused, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    rec.events.clear();
    // 글 입력 포커스가 풀리는 순간, 시트가 아직 지금 라우트인지(= 화면을 바꾸기 전에 풀었는지) 적는다
    final sheet = RouteWatch.root.popups.single;
    bool? sheetCurrentWhenReleased;
    void onFocus() {
      if (sheetCurrentWhenReleased == null && !textFocused) sheetCurrentWhenReleased = sheet.isCurrent;
    }

    FocusManager.instance.addListener(onFocus);
    addTearDown(() => FocusManager.instance.removeListener(onFocus));
    await tester.tap(find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기')));
    await settle(tester);
    expect(sheetCurrentWhenReleased, isTrue, reason: '가입 성공 → 입력 포커스부터 풀고(시트가 아직 떠 있을 때) 시트를 닫고 이동');
    expect(find.byType(ConnectScreen), findsOneWidget);
    expect(app.location, '/connect?from=start');
    // 다음 화면: 글 입력 포커스 없음 · 입력 연결 없음 · 키보드 닫힘
    expect(textFocused, isFalse);
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>(), isNull);
    expect(tester.testTextInput.hasAnyClients, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    // 순서: 시트가 닫히는 순간·연결 화면이 올라오는 순간에 이미 포커스가 풀려 있음(unfocus 후 이동)
    final sheetPop = rec.events.firstWhere((e) => e.what == 'pop' && e.route is FloatingSheetRoute);
    expect(sheetPop.text, isFalse, reason: '가입 성공 → 포커스부터 풀고 시트를 닫음');
    final connectPush = rec.events.lastWhere((e) => e.what == 'push');
    expect(connectPush.text, isFalse);
    // 연결 화면의 상태 확인 요청(지연 중)을 흘려보냄(시험 끝에 타이머가 남지 않게)
    app.api.latency = Duration.zero;
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('② 탭 가지가 바뀌면(주소 이동 포함) 숨은 가지에 입력 포커스가 남지 않음', (tester) async {
    final app = await openTripTab(tester, 'check');
    await w4Show(tester, find.text('항목 추가').first);
    await tester.tap(find.text('항목 추가').first);
    await tester.pump();
    expect(textFocused, isTrue);
    await app.go('/places');
    expect(app.location, startsWith('/places'));
    expect(textFocused, isFalse, reason: '여행 탭(숨은 가지)의 준비물 칸에 포커스가 남으면 안 됨');
  });

  testWidgets('② 라우트가 바뀌면(시트가 열리고 닫힘) 입력 포커스를 풂', (tester) async {
    final app = await pumpApp(tester);
    await _openPrompt(tester, app);
    // 입력 시트 위에 확인 시트가 열림 → 아래 입력 포커스가 풀림
    unawaited(showConfirmSheet(app.rootContext, title: '확인', confirm: '확인'));
    await settle(tester);
    expect(textFocused, isFalse);
    await tester.tap(find.text('취소'));
    await settle(tester);
    expect(RouteWatch.root.popups, hasLength(1));
    expect(textFocused, isFalse, reason: '확인 시트가 닫혀도 키보드를 다시 올리지 않음');
  });

  testWidgets('③ 빈 곳 누름(iOS 손가락): 입력 밖이면 키보드 닫힘 · [지우기]·바닥 행동 줄은 입력 안', (tester) async {
    final app = await pumpApp(tester);
    await _openPrompt(tester, app);
    // [지우기](입력칸 안) → 포커스 그대로
    await tester.tap(find.byWidgetPredicate((w) => w is TIconButton && w.label == '지우기'));
    await tester.pump();
    expect(textFocused, isTrue);
    // 바닥 행동 줄([저장] — 비어서 꺼짐) → 입력 안이라 포커스 그대로
    await tester.tap(find.descendant(of: find.byType(CtaBar), matching: find.text('저장')));
    await tester.pump();
    expect(textFocused, isTrue, reason: '[시작하기]·[저장]을 눌러도 키보드가 먼저 내려가지 않음');
    // 시트 제목(입력 밖) → 닫힘
    await tester.tap(find.text('이름 바꾸기'));
    await tester.pump();
    expect(textFocused, isFalse);
    expect(tester.testTextInput.hasAnyClients, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('③ 준비물 칸도 같은 공용 입력: iOS에서 바깥을 누르면 저장하고 닫힘', (tester) async {
    final app = await openTripTab(tester, 'check');
    await w4Show(tester, find.text('항목 추가').first);
    await tester.tap(find.text('항목 추가').first);
    await tester.pump();
    final field = find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText));
    await tester.enterText(field, '선크림');
    await tester.pump();
    // 칸 안(글자 수)을 눌러서는 닫히지 않음
    await tester.tap(find.text('3/60'));
    await tester.pump();
    expect(textFocused, isTrue);
    // 칸 밖(아래 섹션 안내 글 — 누를 것이 없는 곳)
    await tester.tap(find.text('나만 보여요'));
    await settle(tester);
    expect(textFocused, isFalse);
    expect(app.api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/checklist'), hasLength(1));
    expect(find.text('선크림'), findsOneWidget);
    expect(find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText)), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('④ 목록을 손으로 끌면 키보드 닫힘(앱 ScrollBehavior — 모든 스크롤 기본 onDrag)', (tester) async {
    final app = await pumpApp(tester);
    final ctx = app.rootContext;
    expect(ScrollConfiguration.of(ctx).getKeyboardDismissBehavior(ctx), ScrollViewKeyboardDismissBehavior.onDrag);
    final ctl = TextEditingController();
    addTearDown(ctl.dispose);
    unawaited(
      app.rootNav.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, a, b) => ColoredBox(
            color: const Color(0xFFFFFFFF),
            child: ListView(
              children: [
                const SizedBox(height: 120),
                TField(label: '이름', controller: ctl),
                for (var i = 0; i < 40; i++) SizedBox(height: 56, child: Text('줄 $i')),
              ],
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byType(EditableText));
    await tester.pump();
    expect(textFocused, isTrue);
    // 입력칸 위에서 끌기 시작(바깥 누름이 아님) → 목록이 움직이면 닫힘
    await tester.drag(find.byType(EditableText), const Offset(0, -300));
    await tester.pump();
    expect(textFocused, isFalse);
  });

  group('⑤ 폴러 입력 중 판정(장소 4초 폴링)', () {
    testWidgets('보이는 입력 시트 + 키보드 올라옴 = 입력 중 → 정기 회차를 건너뜀', (tester) async {
      final app = await pumpApp(tester, liveTyping: true);
      await _openPrompt(tester, app);
      _keyboard(tester, up: true);
      expect(userIsTyping(), isTrue);
      final n = _savesGets(app);
      await _oneRound(tester);
      expect(_savesGets(app), n);
    });

    testWidgets('다른 라우트(덮인 시트)에 포커스가 남고 키보드가 올라와 있어도 회차를 건너뛰지 않음', (tester) async {
      final app = await pumpApp(tester, liveTyping: true);
      await _openPrompt(tester, app);
      unawaited(showConfirmSheet(app.rootContext, title: '확인', confirm: '확인'));
      await settle(tester);
      // 남은 포커스 흉내: 덮인 입력 시트의 칸에 포커스를 되돌린다(실기기 (a)에서 닉네임 칸에 남았던 것)
      _promptFocus(tester).requestFocus();
      await tester.pump();
      _keyboard(tester, up: true);
      expect(textFocused, isTrue);
      expect(userIsTyping(), isFalse, reason: '그 칸의 라우트가 지금 라우트가 아님');
      final n = _savesGets(app);
      await _oneRound(tester);
      expect(_savesGets(app), greaterThan(n), reason: '장소 목록이 실시간으로 바뀌어야 함');
    });

    testWidgets('지금 라우트의 입력칸이어도 키보드가 내려가 있으면 회차를 건너뛰지 않음', (tester) async {
      final app = await pumpApp(tester, liveTyping: true);
      await _openPrompt(tester, app);
      _keyboard(tester, up: false);
      expect(textFocused, isTrue);
      expect(userIsTyping(), isFalse);
      final n = _savesGets(app);
      await _oneRound(tester);
      expect(_savesGets(app), greaterThan(n));
    });
  });

  testWidgets('⑥ 앱이 앞으로 돌아오면 즉시 1회는 입력 중이어도 돈다(정기 회차는 계속 건너뜀)', (tester) async {
    final app = await pumpApp(tester, liveTyping: true);
    await _openPrompt(tester, app);
    _keyboard(tester, up: true);
    expect(userIsTyping(), isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    final n = _savesGets(app);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_savesGets(app), n + 1, reason: '돌아온 순간 바로 한 번(기다리지 않음)');
    expect(userIsTyping(), isTrue);
    await _oneRound(tester);
    expect(_savesGets(app), n + 1, reason: '그 뒤 정기 회차는 입력 중이라 건너뜀');
  });
}
