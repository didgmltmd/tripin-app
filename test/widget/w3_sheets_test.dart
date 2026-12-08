// R4 여행 정보 · R5 함께하는 사람 · R6 여행 메뉴(명세 §7 R4·R5·R6): 문구·없는 값·높이 고정·공유(성공/취소/못 씀 → 복사)·
// 방장 여부별 준비 중 줄·열 때 햅틱 0·배율 2.0.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/platform/share.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/trips/trips_logic.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';

import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

Future<AppHarness> _trip(WidgetTester tester, {FakeApi? api}) async {
  final app = await pumpW3App(tester, api: api ?? _api(), location: '/trips');
  await app.go('/trips/1');
  return app;
}

void main() {
  final restore = debugTextSharer;
  setUp(() => tripClock = () => DateTime(2026, 12, 8, 12));
  tearDown(() {
    tripClock = DateTime.now;
    debugTextSharer = restore;
    debugResetTripMenu();
  });

  testWidgets('R4: 여섯 줄(라벨 + 값, 없으면 정하지 않았어요) + 여행 정보 수정 준비 중 · 높이 560 고정(값이 없어도 같음) · 햅틱 0', (tester) async {
    final rec = recordHaptics(tester);
    final app = await _trip(tester);
    unawaited(showTripInfo(app.rootContext, 1));
    await settle(tester);
    for (final w in ['도시', '날짜', '속도', '숙소', '관심사', '식비']) {
      expect(find.text(w), findsWidgets);
    }
    expect(find.descendant(of: find.byType(AppSheetBody), matching: find.text('1월 15일 (금) – 1월 18일 (월) · 3박 4일')), findsOneWidget);
    expect(find.text('적당히 · 하루 4곳'), findsOneWidget);
    expect(find.text('맛집, 카페, 야경'), findsOneWidget);
    expect(find.text('여행 정보 수정'), findsOneWidget);
    final full = tester.getRect(find.byType(AppSheetBody));
    await tester.binding.handlePopRoute();
    await settle(tester);
    // 값이 없는 여행(캐시에 없는 id) — 같은 높이
    unawaited(showTripInfo(app.rootContext, 777));
    await settle(tester);
    expect(find.text('정하지 않았어요'), findsNWidgets(6));
    expect(tester.getRect(find.byType(AppSheetBody)), full);
    expect(rec, isEmpty);
  });

  testWidgets('R5: 제목·미니 티켓·멤버(나·방장)·안내·카카오 준비 중 · 공유 성공이면 표시 없음', (tester) async {
    final calls = <String>[];
    debugTextSharer = ({required text, required subject, origin}) async {
      calls.add('$subject|$text|${origin != null}');
      return ShareResultStatus.success;
    };
    final rec = recordHaptics(tester);
    final app = await _trip(tester);
    unawaited(showMembersSheet(app.rootContext, 1));
    await settle(tester);
    expect(find.text('함께하는 사람 3명'), findsOneWidget);
    expect(find.text('지우'), findsOneWidget);
    expect(find.text('나'), findsOneWidget);
    expect(find.text('방장'), findsOneWidget);
    expect(find.text('링크를 받은 친구는 투표와 준비물 체크를 같이 할 수 있어요.'), findsOneWidget);
    expect(find.text('카카오톡으로 보내기'), findsOneWidget);
    await tester.tap(find.text('초대 링크 보내기'));
    await settle(tester);
    expect(calls, ['도쿄 먹방 3박 4일|도쿄 먹방 3박 4일 같이 계획해요\nhttp://127.0.0.1:3100/join?t=TEST_INVITE|true']);
    expect(find.text('초대 링크를 복사했어요'), findsNothing);
    expect(rec, isEmpty);
  });

  testWidgets('R5: 공유를 못 쓰면(unavailable·플러그인 없음) 복사 + 토스트 + light · 취소면 아무것도', (tester) async {
    var status = ShareResultStatus.unavailable;
    debugTextSharer = ({required text, required subject, origin}) async => status;
    final rec = recordHaptics(tester);
    final app = await _trip(tester);
    unawaited(showMembersSheet(app.rootContext, 1));
    await settle(tester);
    await tester.tap(find.text('초대 링크 보내기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('초대 링크를 복사했어요'), findsOneWidget);
    expect(rec, [Haptic.light]);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    status = ShareResultStatus.dismissed;
    rec.clear();
    await tester.tap(find.text('초대 링크 보내기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('초대 링크를 복사했어요'), findsNothing);
    expect(rec, isEmpty);
  });

  testWidgets('R5 혼자: 아직 나 혼자예요', (tester) async {
    final api = _api();
    final d = api.serverTrip(1);
    d['members'] = [(d['members']! as List).first];
    await _trip(tester, api: api);
    await tester.tap(find.bySemanticsLabel('아직 나 혼자예요, 친구 초대하기'));
    await settle(tester);
    expect(find.text('아직 나 혼자예요'), findsOneWidget);
  });

  testWidgets('R6: 머리 = 여행 이름 · 여행 정보 → R4 · 방장이면 여행 삭제, 멤버면 여행 나가기 + 경비 정산 · 따로 다니는 시간', (tester) async {
    final app = await _trip(tester);
    unawaited(showTripMenu(app.rootContext, 1));
    await settle(tester);
    expect(find.text('도쿄 먹방 3박 4일'), findsWidgets);
    expect(find.text('여행 삭제'), findsOneWidget);
    expect(find.text('여행 나가기'), findsNothing);
    expect(find.text('경비 정산'), findsOneWidget);
    expect(find.text('따로 다니는 시간'), findsOneWidget);
    await tester.tap(find.text('여행 정보'));
    await settle(tester);
    expect(find.text('정하지 않았어요'), findsNothing);
    expect(find.text('맛집, 카페, 야경'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    final d = app.api.serverTrip(1);
    (d['trip']! as Map)['isOwner'] = false;
    await app.container.read(cacheProvider).load<Object?>(ResKey.trip(1), force: true);
    unawaited(showTripMenu(app.rootContext, 1));
    await settle(tester);
    expect(find.text('여행 나가기'), findsOneWidget);
    expect(find.text('여행 삭제'), findsNothing);
  });

  testWidgets('R6: 상세를 못 받으면 방장 줄(삭제·나가기) 없이 연다', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    // 다시 시도까지 모두 실패
    for (var i = 0; i < 3; i++) {
      app.api.failNext('GET', '/trips/1', status: 500);
    }
    unawaited(showTripMenu(app.rootContext, 1));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('여행 정보'), findsOneWidget);
    expect(find.text('여행 삭제'), findsNothing);
    expect(find.text('여행 나가기'), findsNothing);
    expect(find.text('경비 정산'), findsOneWidget);
  });

  testWidgets('글자 배율 2.0: R4·R5·R6 넘침 없음', (tester) async {
    setTextScale(tester, 2.0);
    final app = await _trip(tester);
    for (final open in [
      () => showTripInfo(app.rootContext, 1),
      () => showMembersSheet(app.rootContext, 1),
      () => showTripMenu(app.rootContext, 1),
    ]) {
      unawaited(open());
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
  });
}
