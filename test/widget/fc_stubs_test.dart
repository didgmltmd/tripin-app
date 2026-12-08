// S1 → 탭 셸 → 모든 stub 화면으로 가는 길(명세 §11.2 F 완료 기준) + V1 계약 슬롯이 stub 맥락으로 그려지고 불림.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/trip_map_screen.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/features/join/join_screen.dart';
import 'package:tripin/features/link/link_screen.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/places/howto_sheet.dart';
import 'package:tripin/features/places/places_screen.dart';
import 'package:tripin/features/settings/settings_screen.dart';
import 'package:tripin/features/status/status_screen.dart';
import 'package:tripin/features/trip/tabs/check_tab.dart';
import 'package:tripin/features/trip/tabs/places_tab.dart';
import 'package:tripin/features/trip/tabs/plan_tab.dart';
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/trip/trip_sheets_w4.dart';
import 'package:tripin/features/trip/trip_viewer.dart';
import 'package:tripin/features/trip_new/open_new_trip.dart';
import 'package:tripin/features/trips/trips_screen.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/widgets/segmented.dart';

import '../support/app_harness.dart';

Future<void> _closeTop(WidgetTester tester, AppHarness app) async {
  RouteWatch.root.removePopups();
  await settle(tester);
}

/// V1 슬롯을 다 채운 시험 맥락
class _SlotCtx extends ViewerContext {
  _SlotCtx(this.saves);
  final List<Save> saves;
  int settled = 0;
  ViewerControls? ctl;

  @override
  ViewerKind get kind => ViewerKind.vote;
  @override
  String get heroScope => 'trip-1';
  @override
  ResKey get pollKey => ResKey.saves;
  @override
  Duration get pollEvery => const Duration(seconds: 4);
  @override
  List<ViewerItem> items(WidgetRef ref) => [for (final s in saves) ViewerItem(save: s)];
  @override
  String topLabel(int index, int total) => '남은 곳 ${total - index}';
  @override
  Widget topCenter(BuildContext c, WidgetRef ref, int index, int total) => Text('가운데 $index/$total', key: const Key('center'));
  @override
  Widget? topTrailing(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) {
    this.ctl = ctl;
    return const Text('되돌리기', key: Key('trailing'));
  }

  @override
  Widget? topExtra(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => const SizedBox(key: Key('extra'), height: 40);
  @override
  Widget? overlayFooter(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => const SizedBox(key: Key('footer'), height: 56);
  @override
  Widget? endCard(BuildContext c, WidgetRef ref, ViewerControls ctl) => const Center(child: Text('투표 완료', key: Key('end')));
  @override
  void onSettled(BuildContext c, ViewerItem item, int index) => settled++;
}

void main() {
  testWidgets('S1 → 탭 셸 → 모든 URL stub(장소·여행·여행 상세·연결·초대·옮기기·상태 9·완료·설정·갤러리)', (tester) async {
    final app = await pumpApp(tester);
    expect(find.byType(PlacesScreen), findsOneWidget);
    expect(find.byType(PillTabBar), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    expect(find.byType(TripsScreen), findsOneWidget);
    await app.go('/trips/1?tab=check');
    expect(find.byType(TripScreen), findsOneWidget);
    expect(find.byType(CheckTab), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(TabStrip), matching: find.text('일정')));
    await settle(tester);
    expect(find.byType(PlanTab), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(TabStrip), matching: find.text('장소')));
    await settle(tester);
    expect(find.byType(PlacesTab), findsOneWidget);
    // 가입 직후(from=start)인데 이미 연결이 있으면 F4는 코드를 만들지 않고 돌아간다(명세 §7 F4 — W1 구현, I 통합에서 기대값 바꿈)
    await app.push('/connect?from=start');
    await settle(tester);
    expect(find.byType(ConnectScreen), findsNothing);
    await app.push('/connect');
    expect(tester.widget<ConnectScreen>(find.byType(ConnectScreen)).fromStart, isFalse);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.push('/join?t=TEST_INVITE');
    expect(tester.widget<JoinScreen>(find.byType(JoinScreen)).token, 'TEST_INVITE');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.push('/link?t=TEST_LINK');
    expect(tester.widget<LinkScreen>(find.byType(LinkScreen)).token, 'TEST_LINK');
    await tester.binding.handlePopRoute();
    await settle(tester);
    for (final k in ['offline', 'server', 'tripNotFound', 'unknownRoute', 'linkExpired', 'linkInvalid', 'linkUsed', 'inviteInvalid', 'codeExpired']) {
      await app.push('/status/$k');
      expect(tester.widget<StatusScreen>(find.byType(StatusScreen)).kind.name, k);
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
    await app.push('/done', extra: const DoneState.connected(username: 'jiwoo.trip'));
    expect(find.byType(DoneScreen), findsOneWidget);
    await tester.binding.handlePopRoute(); // 완료만 걷기(뒤로) — 완료의 주 버튼은 맥락마다 다른 곳으로 감(W1)
    await settle(tester);
    await app.push(kSettingsPath);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(ChromeController.instance.hidden, 1);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await app.push('/dev/gallery');
    expect(find.text('그래픽 갤러리'), findsOneWidget);
  });

  testWidgets('명령형 stub 전부가 열리고 닫힌다(V1·V2·M1·P3·P4·P5·P6·F1·T4 push·R2~R9)', (tester) async {
    final app = await pumpApp(tester);
    final c0 = app.branchContext(0);
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    final save = saves.first;

    unawaited(showHowtoSheet(c0));
    await settle(tester);
    expect(find.text('장소 더하기'), findsWidgets);
    await _closeTop(tester, app);

    final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final s in saves) s.id]);
    unawaited(openViewer(c0, ctx, initialIndex: 1));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsOneWidget);
    expect(find.text('장소 · 2 / ${saves.length}'), findsOneWidget);
    final vctx = tester.element(find.byType(ViewerScreen));
    unawaited(openPlaceFace(vctx, ctx, ViewerItem(save: save)));
    await settle(tester);
    expect(find.byType(PlaceFaceScreen), findsOneWidget);
    unawaited(showPlaceMenu(vctx, ctx, ViewerItem(save: save)));
    await settle(tester);
    await _closeTop(tester, app);
    unawaited(showPickTrip(vctx, save));
    await settle(tester);
    expect(find.text('어느 여행에 담을까요?'), findsOneWidget);
    await _closeTop(tester, app);
    unawaited(promptPlaceName(vctx, save));
    await settle(tester);
    expect(find.text('어떤 장소인가요?'), findsOneWidget);
    await _closeTop(tester, app);
    unawaited(confirmRemovePlace(vctx, onConfirm: () async {}));
    await settle(tester);
    expect(find.text('여행에서 뺄까요?'), findsOneWidget);
    await _closeTop(tester, app);
    // 장소 면 → 여행 상세(지금 가지에 push)
    unawaited(openTripScreen(tester.element(find.byType(PlaceFaceScreen)), 1));
    await settle(tester);
    expect(find.byType(TripScreen), findsOneWidget);
    expect(ChromeController.instance.hidden, 0); // 장소 면 위 여행 상세에서 알약이 다시 보임
    expect(find.bySemanticsLabel('장소 담기'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TripScreen), findsNothing); // 뒤로 = 장소 면
    expect(ChromeController.instance.hidden, 1);
    app.branchNav(0).popUntil((r) => r.isFirst);
    await settle(tester);

    unawaited(openNewTrip(c0, addSaveId: save.id));
    await settle(tester);
    expect(find.text('새 여행'), findsWidgets);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await app.go('/trips/1');
    final c1 = app.branchContext(1);
    for (final open in <Future<void> Function()>[
      () => showMembersSheet(c1, 1),
      () => showTripMenu(c1, 1),
      () => showTripInfo(c1, 1),
      () => showPickSaves(c1, 1),
      () => showAssignee(c1, 1, const ChecklistItem(id: 1, title: '우산')),
      () => showItemMenu(c1, 1, const ChecklistItem(id: 1, title: '우산')),
      () => promptItemName(c1, 1, const ChecklistItem(id: 1, title: '우산')),
    ]) {
      unawaited(open());
      await settle(tester);
      expect(RouteWatch.root.popups.length, 1);
      await _closeTop(tester, app);
    }
    unawaited(openTripMap(c1, 1));
    await settle(tester);
    expect(find.byType(TripMapScreen), findsOneWidget);
    expect(ChromeController.instance.hidden, 1);
    await tester.binding.handlePopRoute();
    await settle(tester);
    unawaited(openTripViewer(c1, 1, orderTpIds: const [], initialIndex: 0));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    unawaited(openVoteViewer(c1, 1, sourceRect: const Rect.fromLTWH(20, 272, 120, 36)));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    unawaited(openRouteViewer(c1, 1, dayIndex: 0, stopIndex: 0));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(readonlyViewerContext(saves: saves).items(_FakeRef()).length, saves.length);
  });

  testWidgets('V1 계약 슬롯: topCenter·topTrailing(88×44)·topExtra(40)·overlayFooter·endCard가 그려지고 pointerDown·nextIfIdle·onSettled가 불림', (tester) async {
    final app = await pumpApp(tester);
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.take(3).toList();
    final ctx = _SlotCtx(saves);
    unawaited(openViewer(app.branchContext(0), ctx, initialIndex: 0));
    await settle(tester);
    expect(find.byKey(const Key('center')), findsOneWidget);
    expect(find.byKey(const Key('trailing')), findsOneWidget);
    final trailingBox = tester.getRect(find.ancestor(of: find.byKey(const Key('trailing')), matching: find.byType(SizedBox)).first);
    expect(trailingBox.size, const Size(88, 44));
    expect(trailingBox.top, 47 + 14);
    expect(tester.getRect(find.byKey(const Key('extra'))).top, 47 + 14 + 44);
    expect(tester.getRect(find.byKey(const Key('footer'))).bottom, 844 - 34 - 16);
    expect(ctx.settled, 1);
    final ctl = ctx.ctl!;
    expect(ctl.count, 4); // 3장 + 끝 카드
    // 손이 닿아 있으면 넘기지 않음
    final g = await tester.startGesture(const Offset(200, 400));
    await tester.pump();
    expect(ctl.pointerDown.value, isTrue);
    ctl.nextIfIdle(const Duration(milliseconds: 450));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ctl.index, 0);
    await g.up();
    await tester.pump();
    expect(ctl.pointerDown.value, isFalse);
    // 손을 뗀 뒤 450ms → 다음 장
    ctl.nextIfIdle(const Duration(milliseconds: 450));
    await tester.pump(const Duration(milliseconds: 460));
    await settle(tester);
    expect(ctl.index, 1);
    expect(ctx.settled, 2);
    // 끝 카드
    ctl.jumpTo(3);
    await settle(tester);
    expect(find.byKey(const Key('end')), findsOneWidget);
    // VoiceOver(접근성 탐색)면 nextIfIdle은 아무것도 안 함
    ctl.jumpTo(0);
    await settle(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    ctl.nextIfIdle(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
    await settle(tester);
    expect(ctl.index, 0);
    await ctl.close();
    await settle(tester);
    expect(find.byType(ViewerScreen), findsNothing);
  });

  test('SheetHeight·maxSheetHeight 계산(844)', () {
    final g = SheetGeometry.of(const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 47, bottom: 34)));
    expect(g.maxSheetH, 743);
    expect(g.bottom, 802);
    expect(g.heightFor(const SheetHeight.fixed(900)), 743);
  });
}

class _FakeRef implements WidgetRef {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
