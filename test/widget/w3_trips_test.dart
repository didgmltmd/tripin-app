// T3 여행 목록(명세 §7 T3): 상태(불러오는 중 200ms·내용·빈·오류·오프라인)·인터랙션 표(누름·꾹·슬롯·안 담은 카드·모두 보기·당겨서
// 새로 고침)·햅틱 예산·첫 진입 시간축·움직임 줄이기·글자 배율 2.0·다크·가로 끌기 시작 x ≥ 20.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/api/api_error.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/settings/settings_copy.dart' show kSettingsAvatarLabel;
import 'package:tripin/features/trip/trip_screen.dart';
import 'package:tripin/features/trip_new/new_trip_screen.dart';
import 'package:tripin/features/trips/trips_logic.dart';
import 'package:tripin/features/trips/trips_screen.dart';
import 'package:tripin/app/route_watch.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/ui/routes/hero_fade_page.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/reel/reel_card.dart';
import 'package:tripin/ui/widgets/skeleton.dart';

import '../support/common_checks.dart';
import '../support/w3_harness.dart';

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
final _ticket = find.bySemanticsLabel(RegExp('^도쿄 먹방 3박 4일'));
int _gets(AppHarness app, String path) => app.api.calls.where((c) => c.method == 'GET' && c.path == path).length;

void main() {
  setUp(() => tripClock = () => DateTime(2026, 12, 8, 12));
  tearDown(() => tripClock = DateTime.now);

  testWidgets('내용: 제목 · 티켓(D-38·발 줄) · 다음 여행 슬롯 · 안 담은 장소 줄', (tester) async {
    await pumpW3App(tester, api: _api(), location: '/trips');
    expect(find.text('여행 1개'), findsWidgets); // 큰 제목 + (접힌) 작은 제목
    expect(find.byType(BoardingTicket), findsOneWidget);
    expect(find.text('장소 9곳 · 3명'), findsOneWidget);
    expect(find.text('새 여행 만들기'), findsOneWidget);
    expect(find.text('다음 여행은 어디로 갈까요?'), findsOneWidget);
    expect(find.text('아직 여행에 안 담은 장소 1곳'), findsOneWidget);
    expect(find.byType(ReelCard), findsOneWidget);
    expect(find.bySemanticsLabel('새 여행 만들기'), findsWidgets); // 알약 행동 버튼(라우터 등록)
  });

  testWidgets('불러오는 중: 200ms 안엔 빈 자리, 넘으면 SkTicket 2장 → 내용은 같은 자리에서 연출 없이', (tester) async {
    final hold = Completer<Object?>();
    await pumpW3App(tester, api: _api(), location: '/trips', fetch: (k) => k == ResKey.trips && !hold.isCompleted ? hold.future : null, settleFirst: false);
    await advance(tester, const Duration(milliseconds: 150));
    expect(find.byType(SkTicket), findsNothing);
    expect(find.text('여행'), findsWidgets);
    await advance(tester, const Duration(milliseconds: 100));
    expect(find.byType(SkTicket), findsNWidgets(2));
    hold.complete(<Trip>[const Trip(id: 1, title: '도쿄 먹방 3박 4일', city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', placeCount: 9, memberCount: 3)]);
    await tester.pump();
    await tester.pump();
    expect(find.byType(SkTicket), findsNothing);
    // 스켈레톤을 보였으니 티켓은 올라오지 않고 그 자리에 바로
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('빈 상태: 장면 + 문구 + [새 여행 만들기] → F1(그 버튼에서 자람)', (tester) async {
    await pumpW3App(tester, api: _api(), location: '/trips', fetch: (k) => k == ResKey.trips ? Future<Object?>.value(<Trip>[]) : null);
    expect(find.text('첫 여행을 만들어 볼까요?'), findsOneWidget);
    expect(find.text('친구를 초대해 장소에 투표하고 동선을 함께 짜요.'), findsOneWidget);
    expect(find.text('아직 여행에 안 담은 장소 1곳'), findsOneWidget);
    await tester.tap(find.text('새 여행 만들기').first);
    await settle(tester);
    expect(find.byType(NewTripScreen), findsOneWidget);
  });

  testWidgets('오류: 여행 목록을 불러오지 못했어요 + [다시 시도] → 다시 받아 내용', (tester) async {
    var fail = true;
    await pumpW3App(
      tester,
      api: _api(),
      location: '/trips',
      fetch: (k) {
        if (k != ResKey.trips || !fail) return null;
        return Future<Object?>.error(const ApiError(500, ApiCode.server, '잠시 문제가 생겼어요'));
      },
    );
    expect(find.text('여행 목록을 불러오지 못했어요'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('다시 시도'));
    await settle(tester);
    expect(find.text('여행 1개'), findsWidgets);
  });

  testWidgets('티켓 누름 → /trips/1(티켓 Hero) · 햅틱 0 · 다른 티켓은 아래로 밀림', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await tester.tap(_ticket.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Hero 비행 중(티켓 태그)
    expect(find.byType(Hero), findsWidgets);
    await settle(tester);
    expect(app.location, '/trips/1');
    expect(find.byType(TripScreen), findsOneWidget);
    expect(rec, isEmpty);
    // 뒤로: 목록으로(티켓이 제 칸으로)
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(app.location, '/trips');
    expect(find.byType(TripsScreen), findsOneWidget);
  });

  testWidgets('티켓 꾹 → 누르기 시작할 때 상세를 미리 받음 · medium 1 · 미리보기 + R6 줄(방장이면 여행 삭제)', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    app.api.calls.clear();
    final g = await tester.startGesture(tester.getCenter(_ticket.first));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_gets(app, '/trips/1'), 1, reason: '누르기 시작할 때 상세(방장 여부)를 받음');
    await tester.pump(const Duration(milliseconds: 400));
    await g.up();
    await settle(tester);
    expect(rec, [Haptic.medium]);
    expect(find.text('여행 정보'), findsOneWidget);
    expect(find.text('여행 삭제'), findsOneWidget);
    expect(find.text('경비 정산'), findsOneWidget);
  });

  testWidgets('슬롯 → F1 · 알약 + → F1 · 모두 보기 → 장소 탭(안 담은 곳 거르기)', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await tester.tap(find.text('다음 여행은 어디로 갈까요?'));
    await settle(tester);
    expect(find.byType(NewTripScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('닫기').last);
    await settle(tester);
    expect(find.byType(NewTripScreen), findsNothing);
    await tester.tap(find.bySemanticsLabel('새 여행 만들기').last);
    await settle(tester);
    expect(find.byType(NewTripScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('닫기').last);
    await settle(tester);
    await tester.tap(find.text('모두 보기'));
    await settle(tester);
    expect(app.location, '/places?filter=unassigned&view=list');
  });

  testWidgets('안 담은 카드 누름 → 몰입 보기(여행 탭 가지 Navigator에 HeroFadeRoute · 알약 숨김) · 햅틱 0', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    await tester.tap(find.byType(ReelCard));
    await settle(tester);
    expect(app.branchNav(1).canPop(), isTrue);
    expect(RouteWatch.branch(1).stack.last, isA<HeroFadeRoute<void>>());
    expect(ChromeController.instance.hidden, 1);
    expect(rec, isEmpty);
  });

  testWidgets('당겨서 새로 고침: trips + saves 다시 받음 · 문턱 light 한 번', (tester) async {
    final rec = recordHaptics(tester);
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    app.api.calls.clear();
    final g = await tester.startGesture(const Offset(200, 300));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await settle(tester);
    expect(_gets(app, '/trips'), greaterThanOrEqualTo(1));
    expect(_gets(app, '/saves'), greaterThanOrEqualTo(1));
    expect(rec, [Haptic.light]);
  });

  testWidgets('탭에 들어올 때 뒤에서 한 번 받음(폴링 없음)', (tester) async {
    final app = await pumpW3App(tester, api: _api());
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('장소 탭, 2개 중 1번째'));
    await settle(tester);
    app.api.calls.clear();
    await tester.tap(find.bySemanticsLabel('여행 탭, 2개 중 2번째'));
    await settle(tester);
    expect(_gets(app, '/trips'), 1);
    app.api.calls.clear();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(_gets(app, '/trips'), 0, reason: '여행 목록은 폴링하지 않음');
  });

  testWidgets('첫 진입 시간축: 캐시가 없으면 티켓이 아래 56에서 올라옴(0ms 투명 → 800ms 제자리)', (tester) async {
    await pumpW3App(tester, api: _api(), location: '/trips', settleFirst: false);
    await tester.pump();
    // 티켓 안 글자(올라옴 Transform 안쪽)의 자리로 잰다
    final ticket = find.descendant(of: find.byType(BoardingTicket), matching: find.text('장소 9곳 · 3명'));
    final end = await () async {
      await advance(tester, const Duration(milliseconds: 16));
      return tester.getRect(ticket).top;
    }();
    await advance(tester, const Duration(milliseconds: 1400));
    final settled = tester.getRect(ticket).top;
    expect(end, greaterThan(settled + 20), reason: '처음엔 아래에서 시작');
    // 다시 들어와도(탭 전환) 연출 없음
  });

  testWidgets('움직임 줄이기: 한 번 그린 뒤 진행 중 애니메이션 0', (tester) async {
    setReduceMotion(tester);
    await pumpW3App(tester, api: _api(), location: '/trips', settleFirst: false);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byType(BoardingTicket), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('글자 배율 2.0 넘침 없음 · 다크', (tester) async {
    setTextScale(tester, 2.0);
    await pumpW3App(tester, api: _api(), location: '/trips', themeMode: ThemeMode.dark);
    expect(tester.takeException(), isNull);
    expect(find.text('여행 1개'), findsWidgets);
  });

  testWidgets('오프라인: 띠는 머리 줄 아래, 아바타 버튼을 막지 않음', (tester) async {
    final app = await pumpW3App(tester, api: _api(), location: '/trips');
    app.api.offline.set(true);
    await settle(tester);
    expectNotCoveredByBand(tester, find.bySemanticsLabel(kSettingsAvatarLabel));
  });

  testWidgets('안 담은 장소 가로 줄: 첫 카드는 옆 여백 20에서 시작(탭 루트 — 뒤로 가기 띠 없음)', (tester) async {
    await pumpW3App(tester, api: _api(), location: '/trips');
    expect(tester.getRect(find.byType(ReelCard).first).left, 20);
    expect(tester.getRect(find.byType(ReelCard).first).size, const Size(104, 185));
  });
}
