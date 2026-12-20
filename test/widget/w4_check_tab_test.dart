// T4c 준비물 탭(W4): 배치·높이 고정 · SM19 시간축(원 → 체크 선 → 줄 긋기, 100% 도장 heavy + 80ms success) · 친구 체크로 100% = 조용히
// · 밀기 [이름 바꾸기][삭제] · 끝까지 밀기 삭제(실패 되살림) · ⋯/꾹 = R8 · 담당 칩 = R7 · 항목 추가 · 알약 + · 할 일 포커스 · 혼자 · 키보드
// · 글자 2.0 · 다크·줄이기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/tabs/check_parts.dart';
import 'package:tripin/features/trip/tabs/check_tab.dart';
import 'package:tripin/features/trip/trip_tab_ctx.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/widgets/rows.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

/// 손가락으로 왼쪽으로 천천히 밀기(한 번에 크게 옮기면 Slidable이 밀기로 보지 않음)
Future<void> _swipe(WidgetTester tester, String title, double dx) async {
  await w4Show(tester, find.text(title)); // 머리 티켓(W3) 아래로 내려간 행이 알약에 가리지 않게(I 통합)
  final g = await tester.startGesture(tester.getCenter(find.text(title)));
  for (var moved = 0.0; moved < dx; moved += 17) {
    await g.moveBy(const Offset(-17, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
}

Finder _row(String title) => find.ancestor(of: find.text(title), matching: find.byType(CheckRow));
CheckProgress _p(WidgetTester tester, String title) =>
    tester.widget<CheckCircle28>(find.descendant(of: _row(title), matching: find.byType(CheckCircle28))).p;
List<Map<String, Object?>> _list(FakeApi api) => (api.serverTrip(1)['checklist']! as List).cast<Map<String, Object?>>();

void main() {
  w4NoTiles();

  testWidgets('내용: 요약 88 · 섹션 문구 · 함께 64 / 내 56 · 챙긴 사람 · 담당 칩 · 준비 중', (tester) async {
    await openTripTab(tester, 'check');
    expect(find.text(' / 11'), findsOneWidget);
    expect(find.text('챙겼어요'), findsOneWidget);
    expect(tester.getSize(find.byType(CheckSummary)).height, kCheckSummaryH);
    expect(find.text('함께 챙길 것'), findsOneWidget);
    expect(find.text('모두에게 보여요'), findsOneWidget);
    expect(find.text('내 준비물'), findsOneWidget);
    expect(find.text('나만 보여요'), findsOneWidget);
    expect(tester.getSize(_row('보조배터리')).height, kCheckRowShared);
    expect(tester.getSize(_row('엔화 환전')).height, kCheckRowPersonal);
    expect(find.text('민준님이 챙겼어요'), findsOneWidget);
    expect(find.text('내가 챙겼어요'), findsWidgets);
    expect(find.bySemanticsLabel('담당: 민준'), findsOneWidget);
    expect(find.bySemanticsLabel('담당: 나'), findsNWidgets(2));
    expect(find.bySemanticsLabel('담당: 서연'), findsNWidgets(2));
    expect(find.text('항목 추가'), findsNWidgets(2));
    expect(find.byType(SoonRow), findsNothing, reason: '준비 중 줄이던 준비물 채우기는 실제 버튼');
    expect(find.text(kAutoChecklistLabel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SM19 체크: 원(0~150) → 체크 선(150~300) → 줄 긋기(300~450) · light · 높이·아래 y 불변 · \'내가 챙겼어요\'', (tester) async {
    final app = await openTripTab(tester, 'check');
    final rec = recordHaptics(tester);
    final row = _row('보조배터리');
    final below = _row('상비약');
    final y0 = tester.getRect(below).top;
    await tester.tap(find.text('보조배터리'));
    await tester.pump();
    expect(rec, [Haptic.light]);
    expect(_p(tester, '보조배터리').fill, lessThan(0.2));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_p(tester, '보조배터리').fill, closeTo(1, 0.05));
    expect(_p(tester, '보조배터리').mark, lessThan(0.1));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_p(tester, '보조배터리').mark, closeTo(1, 0.05));
    expect(_p(tester, '보조배터리').strike, lessThan(0.1));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_p(tester, '보조배터리').strike, closeTo(1, 0.05));
    await settle(tester);
    expect(app.api.calls.where((c) => c.method == 'PATCH' && c.path == '/checklist/3'), hasLength(1));
    expect(find.descendant(of: row, matching: find.text('내가 챙겼어요')), findsOneWidget);
    expect(tester.getSize(row).height, kCheckRowShared);
    expect(tester.getRect(below).top, y0);
    expect(find.text('6'), findsWidgets);
    // 다시 누름 = 취소(selection, 150ms에 사라짐)
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('보조배터리'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(_p(tester, '보조배터리').strike, 0);
    expect(rec.last, Haptic.selection);
    await settle(tester);
  });

  testWidgets('SM19 내 체크로 100%: 막대가 찬 뒤 \'준비 완료\' 도장 쾅 — heavy(닿는 순간) + 80ms 뒤 success', (tester) async {
    final api = FakeApi.fromFixtures();
    for (final i in _list(api)) {
      if (i['id'] != 3) {
        i['done'] = true;
        i['doneByName'] = '지우';
      }
    }
    await openTripTab(tester, 'check', api: api);
    expect(find.byType(PassportStamp), findsNothing);
    final rec = recordHaptics(tester);
    await tester.tap(find.text('보조배터리'));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(PassportStamp), findsOneWidget);
    expect(find.text('다 챙겼어요'), findsOneWidget);
    expect(rec, [Haptic.light, Haptic.heavy, Haptic.success]);
    await settle(tester);
  });

  testWidgets('친구 체크(폴링)로 100%: 도장이 150ms 페이드로 조용히(햅틱 0)', (tester) async {
    final api = FakeApi.fromFixtures();
    for (final i in _list(api)) {
      if (i['id'] != 3) i['done'] = true;
    }
    await openTripTab(tester, 'check', api: api);
    final rec = recordHaptics(tester);
    final item = _list(api).firstWhere((i) => i['id'] == 3);
    item['done'] = true;
    item['doneByName'] = '서연';
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    expect(find.byType(PassportStamp), findsOneWidget);
    await settle(tester);
    expect(rec, isEmpty);
    expect(find.text('서연님이 챙겼어요'), findsOneWidget);
  });

  testWidgets('행 왼쪽 밀기(40% 문턱 selection) → [이름 바꾸기][삭제] · [삭제] → 접힘 + 토스트 + light', (tester) async {
    final app = await openTripTab(tester, 'check');
    final rec = recordHaptics(tester);
    await _swipe(tester, '상비약', 170);
    await settle(tester);
    expect(rec, [Haptic.selection]);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('이름 바꾸기'), findsOneWidget);
    expect(find.bySemanticsLabel('삭제'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('삭제'));
    await settle(tester);
    expect(app.api.calls.where((c) => c.method == 'DELETE' && c.path == '/checklist/4'), hasLength(1));
    expect(find.text('상비약'), findsNothing);
    expect(find.text('삭제했어요'), findsOneWidget);
    expect(rec, contains(Haptic.light));
  });

  testWidgets('끝까지 밀기(70%) = 바로 삭제 / 실패하면 그 자리에 되살아남 + 토스트 + error', (tester) async {
    final app = await openTripTab(tester, 'check');
    app.api.latency = const Duration(milliseconds: 400);
    app.api.failNext('DELETE', '/checklist/4', status: 500);
    final rec = recordHaptics(tester);
    await _swipe(tester, '상비약', 330);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester);
    expect(app.api.calls.where((c) => c.method == 'DELETE' && c.path == '/checklist/4'), hasLength(1));
    expect(find.text('상비약'), findsOneWidget, reason: '실패하면 되살아남');
    expect(tester.getSize(_row('상비약')).height, kCheckRowShared);
    expect(rec, contains(Haptic.error));
  });

  testWidgets('⋯ = R8(머리 = 항목 이름 · 이름 바꾸기 · 삭제) / 꾹 = R8 + medium / 이름 바꾸기 → R9 → 토스트', (tester) async {
    final app = await openTripTab(tester, 'check');
    final rec = recordHaptics(tester);
    await tester.longPress(find.text('보조배터리'));
    await settle(tester);
    expect(rec, [Haptic.medium]);
    expect(find.text('이름 바꾸기'), findsOneWidget);
    expect(find.text('삭제'), findsOneWidget);
    await tester.tap(find.text('이름 바꾸기'));
    await settle(tester);
    expect(find.text('항목 이름 바꾸기'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, '보조배터리 2개');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await settle(tester, max: const Duration(milliseconds: 1200)); // 토스트(2.2초)가 남아 있을 때 본다 — 여행 상세 띠 루프가 settle을 3초 끝까지 돌림(I 통합)
    expect(app.api.calls.where((c) => c.method == 'PATCH' && c.path == '/checklist/3'), hasLength(1));
    expect(find.text('이름을 바꿨어요'), findsOneWidget);
    expect(find.text('보조배터리 2개'), findsOneWidget);
  });

  testWidgets('담당 칩 → R7(제목 조사) → 민준 고름 → 닫힘 + 토스트 / 실패면 라디오 되돌림·시트 유지', (tester) async {
    final app = await openTripTab(tester, 'check');
    await tester.tap(find.bySemanticsLabel('담당: 서연').first);
    await settle(tester);
    expect(findText('보조배터리는 누가 챙길까요?'), findsOneWidget);
    app.api.failNext('PATCH', '/checklist/3', status: 500);
    await tester.tap(find.bySemanticsLabel('민준'));
    await settle(tester);
    expect(findText('보조배터리는 누가 챙길까요?'), findsOneWidget, reason: '실패하면 시트 그대로');
    await tester.tap(find.bySemanticsLabel('민준'));
    await settle(tester, max: const Duration(milliseconds: 1200)); // 토스트(2.2초)가 남아 있을 때 본다 — 여행 상세 띠 루프가 settle을 3초 끝까지 돌림(I 통합)
    expect(findText('보조배터리는 누가 챙길까요?'), findsNothing);
    expect(find.text('민준님이 챙기기로 했어요'), findsOneWidget);
    expect(find.bySemanticsLabel('담당: 민준'), findsNWidgets(2));
  });

  testWidgets('항목 추가: [완료] = 저장하고 열린 채(새 행 위에 펼쳐짐) · 바깥 누름 = 저장하고 닫힘 · selection', (tester) async {
    final app = await openTripTab(tester, 'check');
    final rec = recordHaptics(tester);
    await w4Show(tester, find.text('항목 추가').first);
    await tester.tap(find.text('항목 추가').first);
    await tester.pump();
    final field = find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText));
    expect(field, findsOneWidget);
    await tester.enterText(field, '우산');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    final post = app.api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/checklist').toList();
    expect(post, hasLength(1));
    expect(post.first.body.toString(), contains('우산'));
    expect(find.text('우산'), findsOneWidget);
    expect(find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText)), findsOneWidget, reason: '열린 채 다음 입력');
    expect(rec, [Haptic.selection]);
    await tester.enterText(find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText)), '선크림');
    // 바깥 누름(누를 것이 없는 섹션 안내 글)
    await tester.tap(find.text('나만 보여요'));
    await settle(tester);
    expect(find.text('선크림'), findsOneWidget);
    expect(find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText)), findsNothing);
    expect(app.api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/checklist'), hasLength(2));
  });

  testWidgets('항목 추가: 누름·[완료]가 아닌 포커스 잃음(라우트·탭 바뀜 등)은 저장하지 않고 덜 쓴 글을 칸에 남김 → 다시 누르면 이어 씀', (tester) async {
    final app = await openTripTab(tester, 'check');
    await w4Show(tester, find.text('항목 추가').first);
    await tester.tap(find.text('항목 추가').first);
    await tester.pump();
    Finder field() => find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText));
    await tester.enterText(field(), '선크');
    await tester.pump();
    // 누름이 아닌 포커스 잃음(라우트 바뀜이 푸는 것과 같은 길)
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    int posts() => app.api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/checklist').length;
    expect(posts(), 0, reason: '덜 쓴 글이 함께 챙길 것(일행에게 보임)으로 저장되면 안 됨');
    expect(field(), findsOneWidget, reason: '칸은 열린 채 글을 남김');
    expect(tester.widget<EditableText>(field()).controller.text, '선크');
    expect(tester.widget<EditableText>(field()).focusNode.hasFocus, isFalse);
    // 다시 눌러 이어 쓰고 [완료] → 저장
    await tester.tap(field());
    await tester.pump();
    expect(tester.widget<EditableText>(field()).focusNode.hasFocus, isTrue);
    await tester.enterText(field(), '선크림');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(posts(), 1);
    expect(find.text('선크림'), findsOneWidget);
    // 빈 칸으로 포커스를 잃으면 닫힘
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    expect(field(), findsNothing);
    expect(posts(), 1);
  });

  testWidgets('알약 +(준비물 추가) → \'함께 챙길 것\' 끝 입력칸이 열림', (tester) async {
    await openTripTab(tester, 'check');
    await tester.tap(find.bySemanticsLabel('준비물 추가'));
    await settle(tester);
    expect(find.descendant(of: find.byType(CheckAdder).first, matching: find.byType(EditableText)), findsOneWidget);
  });

  testWidgets('키보드(375×667 · 300): 입력칸이 키보드 위 16, 넘침 0', (tester) async {
    await openTripTab(tester, 'check', size: const Size(375, 667), padding: const EdgeInsets.only(top: 20));
    await tester.tap(find.bySemanticsLabel('준비물 추가'));
    await settle(tester);
    setKeyboard(tester, 300);
    await tester.pump();
    await settle(tester);
    expect(w4TakeAll(tester), isNull);
    final adder = find.byType(CheckAdder).first;
    expectAboveKeyboard(tester, adder);
    expect(tester.getRect(adder).bottom, lessThanOrEqualTo(667 - 300 - 16 + 0.5));
  });

  testWidgets('혼자인 여행: 담당 칩 없음 + \'친구를 초대하면 나눠 맡을 수 있어요\'', (tester) async {
    final api = FakeApi.fromFixtures();
    (api.serverTrip(1)['members']! as List).removeWhere((m) => (m as Map)['id'] != 1);
    await openTripTab(tester, 'check', api: api);
    expect(find.text('친구를 초대하면 나눠 맡을 수 있어요'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^담당')), findsNothing);
    expect(tester.getSize(_row('보조배터리')).height, kCheckRowShared);
  });

  testWidgets('할 일 포커스(mine): 내가 맡은 행으로 스크롤 + 번쩍 한 번', (tester) async {
    setPhone(tester);
    final api = FakeApi.fromFixtures();
    final container = ProviderContainer(overrides: fakeDataOverrides(api));
    addTearDown(container.dispose);
    final add = ValueNotifier(0);
    addTearDown(add.dispose);
    TripTabCtx ctx(int seq) => TripTabCtx(
          tripId: 1,
          me: const User(id: 1, nickname: '지우'),
          active: true,
          firstPlay: false,
          focus: (target: TodoId.mine, seq: seq),
          openPickSaves: ({Rect? from}) {},
          openTripInfo: () {},
          switchTab: (_) {},
          addItemRequests: add,
          stickyTop: 103,
        );
    Widget host(int seq) => UncontrolledProviderScope(
          container: container,
          child: goldenApp(CustomScrollView(slivers: [const SliverToBoxAdapter(child: SizedBox(height: 900)), CheckTab(ctx: ctx(seq))])),
        );
    await tester.pumpWidget(host(1));
    unawaited(container.read(cacheProvider).load<TripDetail>(ResKey.trip(1)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final r = tester.getRect(_row('돼지코 (110V 어댑터)'));
    expect(r.top, greaterThan(0));
    expect(r.bottom, lessThan(844));
    final flash = tester.widget<CheckRow>(_row('돼지코 (110V 어댑터)')).flash;
    expect(flash, greaterThan(0));
    expect(tester.widget<CheckRow>(_row('보조배터리')).flash, 0);
    await tester.pumpAndSettle();
  });

  testWidgets('글자 배율 2.0: 넘침 0, 행은 아래로만 늘어남', (tester) async {
    w4Access(tester, textScale: 2);
    await openTripTab(tester, 'check');
    expect(w4TakeAll(tester), isNull);
    expect(tester.getSize(_row('보조배터리')).height, greaterThanOrEqualTo(kCheckRowShared));
    expect(tester.getSize(find.byType(CheckSummary)).height, greaterThanOrEqualTo(kCheckSummaryH));
  });

  testWidgets('다크 + 움직임 줄이기: 체크는 바로 끝 모습, 진행 중 애니메이션 0', (tester) async {
    w4Access(tester, reduceMotion: true);
    await openTripTab(tester, 'check', themeMode: ThemeMode.dark);
    await tester.tap(find.text('보조배터리'));
    await tester.pump();
    expect(_p(tester, '보조배터리').strike, 1);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(w4TakeAll(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('오프라인: 체크 실패 → 되돌림 + 토스트 + error', (tester) async {
    final app = await openTripTab(tester, 'check');
    app.api.latency = const Duration(milliseconds: 400);
    app.api.failNext('PATCH', '/checklist/3', offline: true);
    final rec = recordHaptics(tester);
    await tester.tap(find.text('보조배터리'));
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(tester.widget<CheckRow>(_row('보조배터리')).item.done, isFalse);
    expect(rec, [Haptic.light, Haptic.error]);
    expect(find.textContaining('인터넷'), findsWidgets);
  });

  testWidgets('불러오는 중: 200ms 전엔 빈 자리, 뒤엔 스켈레톤(요약 88 + 행)', (tester) async {
    final api = FakeApi.fromFixtures();
    final gate = Completer<void>();
    final app = await pumpApp(tester, api: api);
    api.gate = (m, p) => p == '/trips/1' ? gate.future : Future.value();
    app.router.go('/trips/1?tab=check');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(CheckSkeleton), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CheckSkeleton), findsOneWidget);
    gate.complete();
    await settle(tester);
    expect(find.byType(CheckSkeleton), findsNothing);
    expect(find.byType(CheckSummary), findsOneWidget);
  });
}

