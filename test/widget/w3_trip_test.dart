// T4 여행 상세 틀(명세 §7 T4): 머리·할 일·탭 줄·위 바 비침(스크롤 0~200, 5 간격)·탭 우선순위·탭 기억·행동 버튼·할 일 칩·
// 당겨서 새로 고침·404·오류·?invite·?focus·높이 고정(할 일 44)·SM14 자리(TicketAnchors)·덮임·띠 루프 한 바퀴·움직임 줄이기·배율 2.0·다크.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/data/api/api_error.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/trip/tabs/check_tab.dart';
import 'package:tripin/features/trip/tabs/places_tab.dart';
import 'package:tripin/features/trip/tabs/plan_tab.dart';
import 'package:tripin/features/trip/todo_row.dart';
import 'package:tripin/features/trip/trip_header.dart';
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/trips/trips_logic.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/routes/hero_fade_page.dart';
import 'package:tripin/ui/widgets/segmented.dart';
import 'package:tripin/ui/widgets/top_bar.dart';
import 'package:tripin/util/prefs.dart';
import 'package:tripin/util/todo.dart' show TodoId;

import '../support/common_checks.dart';
import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
int _gets(AppHarness app, String path) => app.api.calls.where((c) => c.method == 'GET' && c.path == path).length;

Finder get _mainScroll => find.descendant(
      of: find.byType(TripScreen),
      matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down),
    );

ScrollPosition _pos(WidgetTester tester) => tester.state<ScrollableState>(_mainScroll.first).position;

Future<AppHarness> _open(WidgetTester tester, {String path = '/trips/1', FakeApi? api, ThemeMode themeMode = ThemeMode.light}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips', themeMode: themeMode);
  await app.go(path);
  return app;
}

void main() {
  setUp(() => tripClock = () => DateTime(2026, 12, 8, 12));
  tearDown(() => tripClock = DateTime.now);

  testWidgets('내용: 머리 티켓(D-38 · 아바타 셋 + 초대) · 할 일 칩 · 탭 줄 · 행동 버튼 장소 담기 · 자리 등록', (tester) async {
    await _open(tester);
    expect(find.byType(TripHeaderTicket), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^함께하는 사람 3명: 지우, 민준, 서연, 초대하기')), findsOneWidget);
    expect(find.text('투표 안 한 곳'), findsOneWidget);
    expect(find.text('내가 맡은 것'), findsOneWidget);
    expect(find.byType(TabStrip), findsOneWidget);
    expect(find.byType(PlacesTab), findsOneWidget);
    expect(find.bySemanticsLabel('장소 담기'), findsOneWidget);
    expect(debugTicketAnchorCount(1), 1);
    // 머리 티켓 윗변 = 위 안전 영역 + 103, 할 일 = +225, 탭 줄 = +281
    expect(tester.getRect(find.byType(TripHeaderTicket)).top, 47 + 103);
    expect(tester.getRect(find.byType(TodoRow)).top, 47 + 225);
    expect(tester.getRect(find.byType(TodoRow)).height, 44);
    expect(tester.getRect(find.byType(TabStrip)).top, 47 + 281);
  });

  testWidgets('처음 탭: focus > tab > 기억한 탭 > 장소 · 탭을 바꾸면 기억 · 행동 버튼이 바뀜 · selection 한 번', (tester) async {
    final prefs = Prefs.memory();
    final rec = recordHaptics(tester);
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips');
    app.container.read(prefsProvider).setTripTab(1, 'plan');
    await app.go('/trips/1');
    expect(find.byType(PlanTab), findsOneWidget);
    await tester.tap(find.text('준비물'));
    await settle(tester);
    expect(find.byType(CheckTab), findsOneWidget);
    expect(app.container.read(prefsProvider).tripTab(1), 'check');
    expect(find.bySemanticsLabel('준비물 추가'), findsOneWidget);
    expect(rec, [Haptic.selection]);
    expect(prefs, isNotNull);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.go('/trips/1?tab=places');
    expect(find.byType(PlacesTab), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.go('/trips/1?tab=places&focus=mine');
    final check = tester.widget<CheckTab>(find.byType(CheckTab));
    expect(check.ctx.focus?.target, TodoId.mine);
    expect(check.ctx.active, isTrue);
  });

  testWidgets('탭 줄 아래로 스크롤돼 있으면 탭을 바꿀 때 탭 줄이 위 바 아래로(점프) — 한 번 연 탭은 숨긴 채 남음', (tester) async {
    await _open(tester);
    final pos = _pos(tester);
    pos.jumpTo(400);
    await tester.pump();
    await tester.tap(find.text('일정'));
    await tester.pump();
    final tabs = tester.getRect(find.byType(TabStrip));
    expect(tabs.top, 47 + 56, reason: '탭 줄이 바 아랫변에 붙음');
    expect(pos.pixels, lessThan(400));
    await settle(tester);
    expect(find.byType(PlacesTab, skipOffstage: false), findsOneWidget, reason: '장소 탭은 숨긴 채 상태 유지');
    expect(tester.widget<PlacesTab>(find.byType(PlacesTab, skipOffstage: false)).ctx.active, isFalse);
  });

  testWidgets('위 바 비침: 스크롤 0~200(5 간격) — 본문은 바 아랫변에서 잘리고, s*=47에서 바 불투명, 111에서 제목', (tester) async {
    await _open(tester);
    final pos = _pos(tester);
    const barBottom = 47.0 + 56;
    for (var s = 0.0; s <= 200; s += 5) {
      pos.jumpTo(s);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      // 본문 스크롤 상자의 위 끝 = 바 아랫변(그 위로는 그리지 않음 — ClipRect)
      final view = tester.getRect(_mainScroll.first);
      expect(view.top, barBottom);
      for (final f in [find.byType(TripHeaderTicket, skipOffstage: false), find.byType(TodoRow, skipOffstage: false), find.byType(TabStrip)]) {
        if (f.evaluate().isEmpty) continue;
        final r = tester.getRect(f).intersect(view);
        if (r.height <= 0) continue;
        expect(rectsOverlap(r, const Rect.fromLTRB(0, 0, 390, barBottom)), isFalse, reason: 's=$s $f 가 바 밑으로 비침');
      }
      final bar = tester.widget<TopBar>(find.byType(TopBar));
      expect(bar.backgroundOpacity, s >= 47 ? 1 : 0, reason: 's=$s 바 바탕');
      expect(bar.showTitle, s >= 111, reason: 's=$s 가운데 제목');
    }
  });

  testWidgets('할 일 칩: 투표 안 한 곳 → 투표 보기(칩 사각에서) · 내가 맡은 것 → 준비물 탭 + 포커스 · 햅틱 0', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _open(tester);
    await tester.tap(find.text('내가 맡은 것'));
    await settle(tester);
    final check = tester.widget<CheckTab>(find.byType(CheckTab));
    expect(check.ctx.focus, (target: TodoId.mine, seq: 1));
    await tester.tap(find.text('투표 안 한 곳'));
    await settle(tester);
    final top = RouteWatch.branch(1).stack.last;
    expect(top, isA<HeroFadeRoute<void>>());
    expect((top as HeroFadeRoute<void>).sourceRect, isNotNull);
    expect(app.branchNav(1).canPop(), isTrue);
    expect(rec, isEmpty, reason: '할 일 칩은 화면 이동(탭 바꿈은 코드가 함 — TabStrip 고름이 아님)');
  });

  testWidgets('당겨서 새로 고침: trip(1) 다시 받음 · 일정 캐시가 있으면 함께 무효 · 문턱 light', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _open(tester);
    // 일정 탭이 구독 중인 것처럼(구독 중인 키만 무효화 때 다시 받음)
    final sub = app.container.listen(planProvider(1), (_, _) {});
    addTearDown(sub.close);
    await settle(tester);
    app.api.calls.clear();
    final g = await tester.startGesture(const Offset(200, 400));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await settle(tester);
    expect(_gets(app, '/trips/1'), greaterThanOrEqualTo(1));
    expect(_gets(app, '/trips/1/plan'), greaterThanOrEqualTo(1));
    expect(rec, [Haptic.light]);
  });

  testWidgets('없는 여행 → X tripNotFound(위 바 ← ⋯ · 알약 유지)', (tester) async {
    await _open(tester, path: '/trips/99');
    await settle(tester);
    expect(find.text('이 여행을 볼 수 없어요'), findsOneWidget);
    expect(find.bySemanticsLabel('뒤로'), findsWidgets);
    expect(ChromeController.instance.hidden, 0);
  });

  testWidgets('오류(데이터 없음) → ErrorView + [다시 시도] → 내용', (tester) async {
    var fail = true;
    final app = await pumpW3App(
      tester,
      api: _api(),
      location: '/trips',
      fetch: (k) => k == ResKey.trip(1) && fail ? Future<Object?>.error(const ApiError(500, ApiCode.server, '잠시 문제가 생겼어요')) : null,
    );
    await app.go('/trips/1');
    await settle(tester);
    expect(find.text('다시 시도'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('다시 시도'));
    await settle(tester);
    expect(find.byType(TripHeaderTicket), findsOneWidget);
  });

  testWidgets('?invite=1 → 첫 프레임 뒤 R5 한 번 · ?focus=unvoted → 데이터가 온 뒤 투표 보기 한 번', (tester) async {
    final app = await _open(tester, path: '/trips/1?invite=1');
    await settle(tester);
    expect(find.text('함께하는 사람 3명'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.go('/trips/1?focus=unvoted');
    await settle(tester);
    expect(RouteWatch.branch(1).stack.last, isA<HeroFadeRoute<void>>());
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(RouteWatch.branch(1).stack.last, isNot(isA<HeroFadeRoute<void>>()), reason: '한 번만');
  });

  testWidgets('높이 고정: 할 일이 모두 끝나도(폴링) 할 일 줄 44·탭 줄 y 그대로, 같은 자리에 모두 마쳤어요', (tester) async {
    final app = await _open(tester);
    final before = (tester.getRect(find.byType(TodoRow)), tester.getRect(find.byType(TabStrip)));
    final d = app.api.serverTrip(1);
    for (final p in (d['places']! as List).cast<Map<String, Object?>>()) {
      p['myVote'] ??= 'like';
    }
    for (final c in (d['checklist']! as List).cast<Map<String, Object?>>()) {
      if (c['scope'] == 'shared') c['done'] = true;
    }
    await tester.pump(const Duration(seconds: 6)); // 폴링 5초
    await settle(tester);
    expect(find.text('할 일을 모두 마쳤어요'), findsOneWidget);
    expect(tester.getRect(find.byType(TodoRow)), before.$1);
    expect(tester.getRect(find.byType(TabStrip)), before.$2);
  });

  testWidgets('SM14 자리: TicketAnchors.hold면 머리 티켓을 그리지 않고 자리는 유지 → release면 보임', (tester) async {
    await _open(tester);
    final rect = await TicketAnchors.rectOf(1);
    expect(rect, isNotNull);
    expect(rect!.top, 47 + 103);
    TicketAnchors.hold(1);
    await tester.pump();
    final vis = tester.widget<Visibility>(find.ancestor(of: find.byType(BoardingTicket), matching: find.byType(Visibility)).first);
    expect(vis.visible, isFalse);
    expect(tester.getRect(find.byType(TripHeaderTicket)).top, 47 + 103);
    TicketAnchors.release(1);
    await tester.pump();
    expect(tester.widget<Visibility>(find.ancestor(of: find.byType(BoardingTicket), matching: find.byType(Visibility)).first).visible, isTrue);
  });

  testWidgets('완료(/done) 밑에서 만들어지면 덮인 채 기다렸다가 걷힐 때 첫 진입 연출', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    unawaited(showDone(app.rootContext, const DoneState.joined(tripId: 1, trip: Trip(id: 1, title: '도쿄 먹방', city: '도쿄'), members: []), base: '/trips/1'));
    await settle(tester);
    final band = tester.state<TripBandState>(find.byType(TripBand, skipOffstage: false));
    expect(band.widget.play, isFalse, reason: '덮인 동안 연출을 소모하지 않음');
    expect(band.looping, isFalse);
    await tester.binding.handlePopRoute(); // 완료만 걷기(뒤로) — 완료의 주 버튼은 맥락마다 다른 곳으로 감(W1)
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final band2 = tester.state<TripBandState>(find.byType(TripBand));
    expect(band2.widget.play, isTrue, reason: '걷힌 뒤 첫 진입 연출');
  });

  testWidgets('띠 루프: 들어온 뒤 한 바퀴(24초) 돌고 쉰다 · 바 뒤로 숨으면 멈춤', (tester) async {
    await _open(tester);
    final band = tester.state<TripBandState>(find.byType(TripBand));
    await tester.pump(const Duration(seconds: 2));
    expect(band.looping, isTrue);
    _pos(tester).jumpTo(200);
    await tester.pump();
    expect(band.looping, isFalse, reason: '띠가 바 뒤로 숨음');
    _pos(tester).jumpTo(0);
    await tester.pump();
    expect(band.looping, isTrue, reason: '다시 보이면 한 바퀴');
    await tester.pump(kBandLoopRound + const Duration(seconds: 1));
    await tester.pump();
    expect(band.looping, isFalse, reason: '한 바퀴 뒤 쉼');
  });

  testWidgets('움직임 줄이기: 한 번 그린 뒤 진행 중 애니메이션 0(루프 없음)', (tester) async {
    setReduceMotion(tester);
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    app.router.go('/trips/1');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(TripHeaderTicket), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('글자 배율 2.0 넘침 없음 · 다크', (tester) async {
    setTextScale(tester, 2.0);
    await _open(tester, themeMode: ThemeMode.dark);
    expect(tester.takeException(), isNull);
    _pos(tester).jumpTo(300);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('오프라인: 띠 36이 바 아래, 본문도 36 내려가고 탭 줄은 띠 아래에 붙음', (tester) async {
    final app = await _open(tester);
    app.api.offline.set(true);
    await settle(tester);
    expect(tester.getRect(_mainScroll.first).top, 47 + 56 + 36);
    expect(tester.getRect(find.byType(TripHeaderTicket)).top, 47 + 103 + 36);
    _pos(tester).jumpTo(400);
    await tester.pump();
    expect(tester.getRect(find.byType(TabStrip)).top, 47 + 56 + 36);
    expectNotCoveredByBand(tester, find.bySemanticsLabel('여행 메뉴').last);
  });

  testWidgets('R5·R6 열기 · 탭 다시 누름(여행 탭) → 목록 · 햅틱 0', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _open(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^함께하는 사람 3명')));
    await settle(tester);
    expect(find.text('함께하는 사람 3명'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('여행 메뉴').last);
    await settle(tester);
    expect(find.text('여행 정보'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    expect(app.location, '/trips');
    expect(rec, isEmpty);
  });
}
