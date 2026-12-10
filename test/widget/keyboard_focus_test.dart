// 키보드·글 입력 포커스 규칙(platform/keyboard.dart). 실기기 TestFlight 빌드 2 보고(2026-12-09): (a) 닉네임 시트 [시작하기] 뒤 연결 화면으로
// 넘어가도 키보드가 따라옴 · (b) 서버엔 저장됐는데 장소 목록이 실시간으로 안 바뀜.
// 이 파일은 (a)·(b)를 재현하는 시험이 아니다. 위젯 시험에서는 고치기 전 코드(55c601e)로도 가입 → 연결 화면 뒤 글 입력·입력 연결·키보드가
// 남지 않았고, 폴러의 옛 '입력 중' 판정도 연결 화면에서는 false였다. (a)·(b)는 원인 미확인 — 시험 빌드 진단(diagnostics_test)으로 실기기에서 잡는다.
// 여기서는 규칙 자체가 회귀하지 않게 지킨다:
// ① 가입 성공: 포커스를 먼저 풀고(시트가 아직 지금 라우트일 때) 이동 — 연결 화면에 글 입력·입력 연결·키보드 없음(순서 회귀 방지)
// ② 탭 가지·라우트가 바뀌면 입력 포커스가 남지 않음
// ③ 빈 곳 '누름'(iOS 손가락)이면 닫힘 · [지우기]·바닥 행동 줄은 입력 안 · 바깥에서 시작한 끌기는 누름이 아님 ·
//    준비물 칸은 누름이면 저장하고 닫힘, 목록 끌기로는 덜 쓴 글을 저장하지 않음
// ④ 목록을 끌어도 키보드 유지(입력이 있는 스크롤은 모두 '키보드를 띄운 채 스크롤' 설계 — F1은 머리까지 한 스크롤, 맨 위로 튀지 않음)
// ⑤ 폴러 '입력 중' 판정의 정의(보이는 현재 라우트의 입력칸 + 키보드가 올라와 있음) — (b) 재현 아님
// ⑥ 앱이 앞으로 돌아오면 즉시 1회는 입력 중이어도 돈다(정기 회차는 계속 건너뜀)
// ⑦ 제출 중 키보드(iOS): 가입·저장 요청 중과 실패 뒤에도 키보드가 계속 올라와 있음([시작하기]·[저장]·키보드 제출 키 모두),
//    잠긴 동안 글자 바뀜은 거절 — 키보드 높이를 따르는 시트가 내려갔다 올라오지 않게
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/data/api/api_error.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/trip/tabs/check_parts.dart';
import 'package:tripin/features/trip_new/new_trip_screen.dart';
import 'package:tripin/features/trip_new/open_new_trip.dart';
import 'package:tripin/platform/keyboard.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/sheets/confirm_sheet.dart';
import 'package:tripin/ui/sheets/prompt_sheet.dart';
import 'package:tripin/ui/widgets/cta_bar.dart';
import 'package:tripin/ui/widgets/field.dart';
import 'package:tripin/ui/widgets/icon_btn.dart';

import '../support/common_checks.dart';
import '../support/w3_harness.dart';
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
  testWidgets('① 닉네임 시트 입력 → [시작하기] → 연결 화면: 주 포커스가 글 입력이 아니고 키보드 닫힘, 포커스는 시트가 닫히기 전에 풀림(순서 회귀 방지 — (a) 재현 아님)', (tester) async {
    final rec = _FocusAtChange();
    final app = await pumpApp(tester, loggedIn: false, location: '/onboarding', extraObservers: [rec]);
    app.api.latency = const Duration(milliseconds: 300); // 실기기처럼 가입 요청이 시간이 걸림(그동안 입력칸은 잠김)
    await tester.tap(find.text('시작하기'));
    await settle(tester);
    await chooseNickname(tester);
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

  testWidgets('③ 바깥에서 시작한 끌기는 누름이 아님: 키보드·입력 연결 그대로(입력 시트 제목에서 옆으로 끌기)', (tester) async {
    final app = await pumpApp(tester);
    await _openPrompt(tester, app);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.dragFrom(tester.getCenter(find.text('이름 바꾸기')), const Offset(80, 0));
    await tester.pump();
    expect(textFocused, isTrue, reason: '손가락이 kTouchSlop 넘게 움직였으면 누름이 아님');
    expect(tester.testTextInput.isVisible, isTrue);
    // 같은 곳을 누르면(움직이지 않고 뗌) 닫힘
    await tester.tap(find.text('이름 바꾸기'));
    await tester.pump();
    expect(textFocused, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('③ 준비물 칸에 쓰다가 목록을 끌면 덜 쓴 글을 저장하지 않음(포커스·칸 그대로)', (tester) async {
    final app = await openTripTab(tester, 'check');
    await w4Show(tester, find.text('항목 추가').first);
    await tester.tap(find.text('항목 추가').first);
    await tester.pump();
    final field = find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText));
    await tester.enterText(field, '선크');
    await tester.pump();
    int posts() => app.api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/checklist').length;
    // 이미 넣은 항목을 보려고 목록을 조금 끌어 봄(칸 밖에서 시작)
    await tester.dragFrom(tester.getCenter(find.byType(CheckAdder).first) + const Offset(0, -120), const Offset(0, 80));
    await settle(tester);
    expect(posts(), 0, reason: '함께 챙길 것은 일행에게 보이므로 덜 쓴 글이 저장되면 안 됨');
    expect(textFocused, isTrue);
    expect(field, findsOneWidget);
    expect(tester.widget<EditableText>(field).controller.text, '선크');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('④ 목록을 손으로 끌어도 키보드 유지(스크롤의 키보드 닫기는 Flutter 기본 manual)', (tester) async {
    final app = await pumpApp(tester);
    final ctx = app.rootContext;
    expect(ScrollConfiguration.of(ctx).getKeyboardDismissBehavior(ctx), ScrollViewKeyboardDismissBehavior.manual);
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
    await tester.drag(find.byType(EditableText), const Offset(0, -300));
    await tester.pump();
    expect(textFocused, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('④ F1: 키보드가 올라온 채 본문을 끌면 키보드 유지 · 머리까지 한 스크롤 · 손가락 아래에서 맨 위로 튀지 않음', (tester) async {
    final app = await pumpW3App(tester, api: FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json'), location: '/trips', size: const Size(375, 667));
    unawaited(openNewTrip(app.branchContext(1)));
    await settle(tester);
    final field = find.descendant(of: find.byType(TField), matching: find.byType(EditableText)).first;
    await tester.showKeyboard(field);
    setKeyboard(tester, 300);
    await settle(tester);
    final pos = tester.state<ScrollableState>(find.descendant(of: find.byType(NewTripScreen), matching: find.byType(Scrollable)).first).position;
    final start = pos.pixels;
    final g = await tester.startGesture(tester.getCenter(find.byType(NewTripScreen)) + const Offset(0, -60));
    var last = start;
    for (var i = 0; i < 16; i++) {
      await g.moveBy(const Offset(0, 15)); // 손가락을 아래로 = 위쪽(머리·티켓)을 보려고
      await tester.pump(const Duration(milliseconds: 16));
      expect(textFocused, isTrue, reason: '끄는 동안 키보드 유지');
      expect(pos.pixels, lessThanOrEqualTo(last + 0.5), reason: '손가락을 따라 위로만 — 튀지 않음');
      last = pos.pixels;
    }
    await g.up();
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(pos.pixels, lessThan(start), reason: '끈 만큼 위쪽(머리)이 보임');
    setKeyboard(tester, 0);
    await settle(tester);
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
      // 판정 정의 확인용으로 만든 상태: 덮인 입력 시트의 칸에 포커스를 되돌린다(실기기 흐름에서는 생기지 않음 — (b) 재현 아님)
      _promptFocus(tester).requestFocus();
      await tester.pump();
      _keyboard(tester, up: true);
      expect(textFocused, isTrue);
      expect(userIsTyping(), isFalse, reason: '그 칸의 라우트가 지금 라우트가 아님');
      final n = _savesGets(app);
      await _oneRound(tester);
      expect(_savesGets(app), greaterThan(n), reason: '보이지 않는 칸의 포커스로는 회차를 건너뛰지 않음');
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

  group('⑦ 제출 중 키보드(iOS) — 잠금은 readOnly가 아니라 글자 바뀜만 거절', () {
    Future<AppHarness> openNick(WidgetTester tester) async {
      final app = await pumpApp(tester, loggedIn: false, location: '/onboarding');
      app.api.latency = const Duration(milliseconds: 300);
      await tester.tap(find.text('시작하기'));
      await settle(tester);
      await chooseNickname(tester);
      await tester.enterText(find.byType(EditableText), '새 친구');
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      return app;
    }

    Finder submit() => find.descendant(of: find.byType(AppSheetBody), matching: find.text('시작하기'));

    testWidgets('가입 [시작하기] 성공: 요청 중에도 입력 연결·키보드 그대로 → 연결 화면에서 닫힘', (tester) async {
      final app = await openNick(tester);
      await tester.tap(submit());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.testTextInput.isVisible, isTrue, reason: '요청 중 키보드가 내려가면 시트가 아래로 출렁임');
      expect(tester.testTextInput.hasAnyClients, isTrue);
      expect(textFocused, isTrue);
      // 잠긴 동안 글자 바뀜은 거절(키보드는 그대로)
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: '새 친구들', selection: TextSelection.collapsed(offset: 5)));
      await tester.pump();
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, '새 친구');
      await settle(tester);
      expect(app.location, '/connect?from=start');
      expect(tester.testTextInput.isVisible, isFalse);
      app.api.latency = Duration.zero;
      await tester.pump(const Duration(milliseconds: 400));
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('가입 실패(400): 요청 중·실패 뒤 키보드 그대로 + 입력칸 오류 · 바로 고쳐 쓸 수 있음', (tester) async {
      final app = await openNick(tester);
      app.api.failNext('POST', '/signup', status: 400, error: '이미 쓰는 닉네임이에요');
      await tester.tap(submit());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.testTextInput.isVisible, isTrue);
      await settle(tester);
      expect(find.text('이미 쓰는 닉네임이에요'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue, reason: '실패하면 키보드가 그대로 — 내려갔다 다시 올라오지 않음');
      expect(textFocused, isTrue);
      await tester.enterText(find.byType(EditableText), '새 친구2');
      await tester.pump();
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, '새 친구2');
      app.api.latency = Duration.zero;
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('키보드 [이동]으로 제출해도 같음(실패 뒤 키보드 그대로)', (tester) async {
      final app = await openNick(tester);
      app.api.failNext('POST', '/signup', status: 400, error: '이미 쓰는 닉네임이에요');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(app.api.calls.where((c) => c.method == 'POST' && c.path == '/signup'), hasLength(1));
      expect(tester.testTextInput.isVisible, isTrue);
      expect(textFocused, isTrue);
      await settle(tester);
      expect(find.text('이미 쓰는 닉네임이에요'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      app.api.latency = Duration.zero;
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('PromptSheet [저장] 실패(400): 저장 중·실패 뒤 키보드 그대로 + 입력칸 오류', (tester) async {
      final app = await pumpApp(tester);
      unawaited(
        showPromptSheet(
          app.rootContext,
          title: '이름 바꾸기',
          label: '이름',
          initial: '우산',
          max: 60,
          onSubmit: (v) async {
            await Future<void>.delayed(const Duration(milliseconds: 300));
            throw const ApiError(400, ApiCode.badRequest, '', {'error': '이름이 너무 길어요'});
          },
        ),
      );
      await settle(tester);
      await tester.enterText(find.byType(EditableText), '큰 우산');
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.descendant(of: find.byType(CtaBar), matching: find.text('저장')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      await settle(tester);
      expect(find.text('이름이 너무 길어요'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(textFocused, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
