// 시트·메뉴(명세 §5.4): 떠 있는 한 장의 자리·높이, 화면 끝 판, 키보드 규칙(375×667 · 300), 확인·입력 시트 기다림,
// 끌어 닫기, PillSheet 알약 자리 주 버튼, PillMenu 자리·알약 구멍, PreviewMenu 배치, 시트 쌓기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/data/api/api_error.dart';
import 'package:tripin/features/auth/login_sheet.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/icons/tripin_icon.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/sheets/confirm_sheet.dart';
import 'package:tripin/ui/sheets/pill_menu.dart';
import 'package:tripin/ui/sheets/pill_sheet.dart';
import 'package:tripin/ui/sheets/preview_menu.dart';
import 'package:tripin/ui/sheets/prompt_sheet.dart';
import 'package:tripin/ui/widgets/icon_btn.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';
import '../support/golden.dart';

Future<void> _open(WidgetTester tester, Future<Object?> Function() f) async {
  unawaited(f());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('AppSheet: 떠 있는 한 장 — x 16 · 폭 358 · 아래 끝 802(알약 아래 끝) · 고정 460', (tester) async {
    final app = await pumpApp(tester);
    await _open(tester, () => showAppSheet<void>(app.rootContext, title: '제목', height: const SheetHeight.fixed(460), body: (_) => const SizedBox(height: 40)));
    expect(tester.getRect(find.byType(AppSheetBody)), const Rect.fromLTWH(16, 802 - 460, 358, 460));
    expect(find.text('제목'), findsOneWidget);
  });

  testWidgets('AppSheet: fraction 0.6 = 0.6 × maxSheetH(743), 0.92는 화면 끝 판(폭 전체·면 아래 끝 844 · 본문은 아래 안전 영역 34 위)', (tester) async {
    final app = await pumpApp(tester);
    await _open(tester, () => showAppSheet<void>(app.rootContext, title: 'a', height: const SheetHeight.fraction(0.6), body: (_) => const SizedBox()));
    final r = tester.getRect(find.byType(AppSheetBody));
    expect(r.height, closeTo(0.6 * 743, 0.01));
    expect(r.bottom, 802);
    Navigator.of(app.rootContext).pop();
    await tester.pumpAndSettle();
    await _open(tester, () => showAppSheet<void>(app.rootContext, title: 'b', height: const SheetHeight.fraction(0.92), showClose: true, body: (_) => const SizedBox()));
    final e = tester.getRect(find.byType(AppSheetBody));
    expect(e.left, 0);
    expect(e.width, 390);
    // 면(바탕·모서리 자르기)은 화면 끝까지, 본문은 홈 표시줄(아래 안전 영역 34) 위에서 끝난다(2026-12-08 — 버튼이 홈 표시줄과 겹치던 것)
    final surface = tester.getRect(find.ancestor(of: find.byType(AppSheetBody), matching: find.byType(ClipRRect)).first);
    expect(surface.bottom, 844);
    expect(surface.height, closeTo(0.92 * (844 - 47 - 12), 0.01));
    expect(e.bottom, 844 - 34);
    expect(e.height, closeTo(0.92 * (844 - 47 - 12) - 34, 0.01));
    await tester.tap(find.byWidgetPredicate((w) => w is TIconButton && w.label == '닫기').last);
    await tester.pumpAndSettle();
    expect(find.byType(AppSheetBody), findsNothing);
  });

  testWidgets('키보드 규칙(SE 375×667 · 키보드 300): A2 로그인 시트 넘침 0 · 입력칸이 키보드 위 · 높이 = 키보드 위 − 8 − (위 안전 영역 + 12)', (tester) async {
    final app = await pumpApp(tester, size: const Size(375, 667), padding: const EdgeInsets.only(top: 20));
    await _open(tester, () => showLoginSheet(app.rootContext, LoginReason.view));
    await chooseNickname(tester);
    setKeyboard(tester, 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final sheet = tester.getRect(find.byType(AppSheetBody));
    expect(sheet.bottom, 667 - 300 - 8);
    expect(sheet.height, 667 - 300 - 8 - (20 + 12));
    expectAboveKeyboard(tester, find.byType(EditableText));
    // 바닥 버튼은 시트 아래 끝(키보드 위)에 붙음
    expectAboveKeyboard(tester, find.text('시작하기'));
  });

  testWidgets('키보드 규칙: PromptSheet(P3·R9 꼴) 넘침 0 · 포커스된 칸이 키보드 위', (tester) async {
    final app = await pumpApp(tester, size: const Size(375, 667), padding: const EdgeInsets.only(top: 20));
    await _open(tester, () => showPromptSheet(app.rootContext, title: '어떤 장소인가요?', sub: '가게 이름과 지점을 적어 주세요.', label: '장소 이름', initial: '규카츠', max: 60, warning: '이름을 바꾸면 위치를 다시 찾아요. 못 찾으면 지도에서 빠질 수 있어요.'));
    setKeyboard(tester, 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expectAboveKeyboard(tester, find.byType(EditableText));
    expectAboveKeyboard(tester, find.text('저장'));
  });

  testWidgets('A2 높이 고정(kLoginSheetHeight — 단계가 바뀌어도 같음): 390×844 + 키보드 336 → 441로 줄어듦(§5.4 예)', (tester) async {
    final app = await pumpApp(tester);
    await _open(tester, () => showLoginSheet(app.rootContext, LoginReason.start));
    expect(tester.getRect(find.byType(AppSheetBody)).height, kLoginSheetHeight);
    await chooseNickname(tester);
    expect(tester.getRect(find.byType(AppSheetBody)).height, kLoginSheetHeight, reason: '닉네임 단계로 바뀌어도 높이 그대로');
    setKeyboard(tester, 336);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppSheetBody)).height, 844 - 336 - 8 - 59);
  });

  testWidgets('ConfirmSheet: [확인] 기다림(loading) → 끝나면 닫힘(true) · 열 때 햅틱 없음', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    final gate = Completer<void>();
    bool? result;
    unawaited(showConfirmSheet(app.rootContext, title: '여행에서 뺄까요?', sub: '모든 멤버의 투표도 함께 사라져요.', confirm: '빼기', danger: true, onConfirm: () => gate.future).then((v) => result = v));
    await tester.pumpAndSettle();
    expect(rec, isEmpty);
    await tester.tap(find.text('빼기'));
    await tester.pump();
    expect(find.byType(ConfirmSheetBody), findsOneWidget); // 먼저 닫지 않음
    // 기다리는 동안 바깥 누름으로 닫히지 않음
    await tester.tapAt(const Offset(195, 100));
    await tester.pump();
    expect(find.byType(ConfirmSheetBody), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmSheetBody), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('ConfirmSheet: onConfirm 실패 → 열린 채 버튼이 돌아오고 토스트 + error 햅틱', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpApp(tester);
    unawaited(showConfirmSheet(app.rootContext, title: 't', confirm: '확인하기', onConfirm: () async => throw const ApiError(500, ApiCode.server, '')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인하기'));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmSheetBody), findsOneWidget);
    expect(ToastController.instance.currentText, kServerText);
    expect(rec, [Haptic.error]);
  });

  testWidgets('PromptSheet: 400이면 입력칸 오류(한글 서버 문구), 성공이면 값과 함께 닫힘', (tester) async {
    final app = await pumpApp(tester);
    var fail = true;
    String? got;
    unawaited(showPromptSheet(app.rootContext, title: '이름 바꾸기', label: '이름', initial: '우산', onSubmit: (v) async {
      if (fail) throw const ApiError(400, ApiCode.badRequest, '', {'error': '이름을 확인해 주세요'});
    }).then((v) => got = v));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '  큰 우산 ');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('이름을 확인해 주세요'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(got, '큰 우산');
  });

  testWidgets('끌어 닫기: 손잡이를 30% 넘게 끌면 닫힘, 조금 끌면 제자리로', (tester) async {
    final app = await pumpApp(tester);
    await _open(tester, () => showAppSheet<void>(app.rootContext, title: '끌기', height: const SheetHeight.fixed(400), body: (_) => const SizedBox(height: 600)));
    final top = tester.getRect(find.byType(AppSheetBody)).top;
    await tester.dragFrom(Offset(195, top + 10), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppSheetBody)).top, top);
    await tester.dragFrom(Offset(195, top + 10), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheetBody), findsNothing);
  });

  testWidgets('PillSheet(알약 + 에서): 주 버튼 342×48이 알약 자리(아래 64) 안 · 오른쪽 위 닫기', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('장소 더하기'));
    await tester.pumpAndSettle();
    final cta = tester.getRect(find.byType(PillCtaButton));
    expect(cta, const Rect.fromLTWH(24, 746, 342, 48));
    expect(find.byWidgetPredicate((w) => w is TIconButton && w.label == '닫기'), findsOneWidget);
    await tester.tap(find.byType(PillCtaButton));
    await tester.pumpAndSettle();
    expect(find.byType(PillCtaButton), findsNothing);
  });

  testWidgets('PillSheet 변신 시간축: 0ms 알약 그림이 보이고 · 420ms 뒤 주 버튼이 보임', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('장소 더하기'));
    await tester.pump();
    // 시작 순간: 시트 안 알약 그림(유령)에 탭 글자가 있다
    expect(find.text('장소'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 420));
    await tester.pump(const Duration(milliseconds: 16));
    final op = tester.widget<Opacity>(find.ancestor(of: find.byType(PillCtaButton), matching: find.byType(Opacity)).first);
    expect(op.opacity, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('PillMenu: 아래 끝 = 알약 위 − 8(730), 줄 52 · 알약 자리 누르면 메뉴만 닫힘(탭은 그대로)', (tester) async {
    final app = await pumpApp(tester);
    var picked = 0;
    await _open(tester, () => showPillMenu(app.rootContext, entries: [MenuAction(TI.info, '여행 정보', () => picked++), const MenuHeader('묶음')]));
    final list = tester.getRect(find.byType(MenuList));
    expect(list.bottom, 730);
    expect(list.height, 52 + 56);
    expect(list.left, 16);
    await tester.tapAt(_pillCenter(tester));
    await tester.pumpAndSettle();
    expect(find.byType(MenuList), findsNothing);
    expect(app.location, startsWith('/places'));
    await _open(tester, () => showPillMenu(app.rootContext, entries: [MenuAction(TI.info, '여행 정보', () => picked++)]));
    await tester.tap(find.text('여행 정보'));
    await tester.pumpAndSettle();
    expect(picked, 1);
    expect(find.byType(MenuList), findsNothing);
  });

  testWidgets('PillMenu: 알약이 없는 화면(몰입 보기 등)에서는 아래 끝 = 아래 안전 영역 + 8', (tester) async {
    final app = await pumpApp(tester);
    await app.push('/connect');
    expect(ChromeController.instance.pillVisible, isFalse);
    await _open(tester, () => showPillMenu(app.rootContext, entries: [MenuAction(TI.info, 'a', () {})]));
    expect(tester.getRect(find.byType(MenuList)).bottom, 844 - 34 - 8);
  });

  testWidgets('PreviewMenu: 카드 240×427 가운데 + 그 아래 8에 목록, 작은 화면은 비율 지키며 줄임(최소 폭 180)', (tester) async {
    final big = previewMenuLayout(const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 47, bottom: 34)), 52.0 * 4);
    expect(big.card.size, const Size(240, 427));
    expect(big.card.center.dx, 195);
    expect(big.list.top, big.card.bottom + 8);
    final small = previewMenuLayout(const MediaQueryData(size: Size(375, 667), padding: EdgeInsets.only(top: 20)), 52.0 * 5);
    expect(small.card.width, greaterThanOrEqualTo(180));
    expect(small.card.height / small.card.width, closeTo(427 / 240, 0.001));
    expect(small.list.bottom, lessThanOrEqualTo(667 - 8 + 0.5));
    final app = await pumpApp(tester);
    var opened = 0;
    await _open(
      tester,
      () => showPreviewMenu(app.rootContext, preview: const ColoredBox(color: Colors.orange), from: const Rect.fromLTWH(20, 300, 169, 300), entries: [MenuAction(TI.info, '정보', () {})], onPreviewTap: () => opened++),
    );
    final one = previewMenuLayout(const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 47, bottom: 34)), 52);
    expect(tester.getRect(find.byType(MenuList)).top, one.list.top);
    await tester.tapAt(big.card.center);
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(find.byType(MenuList), findsNothing);
  });

  testWidgets('시트 위에 시트(최대 2장): 위 시트를 닫으면 아래가 다시 보임 · 루트 PopupRoute 목록', (tester) async {
    final app = await pumpApp(tester);
    await _open(tester, () => showAppSheet<void>(app.rootContext, title: '아래', height: const SheetHeight.fixed(500), body: (_) => const SizedBox()));
    await _open(tester, () => showAppSheet<void>(app.rootContext, title: '위', height: const SheetHeight.fixed(300), body: (_) => const SizedBox()));
    expect(RouteWatch.root.popups.length, 2);
    Navigator.of(app.rootContext).pop();
    await tester.pumpAndSettle();
    expect(find.text('아래'), findsOneWidget);
    expect(find.text('위'), findsNothing);
    RouteWatch.root.removePopups();
    await tester.pumpAndSettle();
    expect(RouteWatch.root.popups, isEmpty);
  });
}

Offset _pillCenter(WidgetTester tester) => tester.getRect(find.byType(PillTabBar)).center;
