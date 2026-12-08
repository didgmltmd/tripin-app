// W2 장소 탭(T1 목록·T2 지도·P6 장소 더하기) 위젯 시험(명세 §7 T1·T2·P6, §8.2 SM5·SM6, §10.4).
// 상태(불러오는 중·빈·오류·오프라인·거르기 0) · 문구(웹 그대로) · 높이 고정(칩 줄·알약) · 글자 배율 2.0 · 다크 · 움직임 줄이기
// · SM6 칩 줄 하나 + y 단조 + 600ms 상한 · SM5 새 저장 토스트·떨어짐 · 햅틱 예산 · 뒤로 가기 띠.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/places/howto_sheet.dart';
import 'package:tripin/features/places/places_grid.dart';
import 'package:tripin/features/places/places_map.dart' show mapChipsTop;
import 'package:tripin/features/places/places_screen.dart';
import 'package:tripin/features/settings/settings_copy.dart' show kSettingsAvatarLabel;
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/fly_pin.dart' show PinHolds;
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/map/pin_hit_layer.dart';
import 'package:tripin/ui/widgets/offline_band.dart';
import 'package:tripin/ui/widgets/pressable.dart';
import 'package:tripin/ui/widgets/skeleton.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/common_checks.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/samples.dart';

Future<AppHarness> _places(WidgetTester tester, {FakeApi? api, String view = 'list', ThemeMode mode = ThemeMode.light, bool session = true}) async {
  final app = await pumpApp(tester, api: api, location: '/places?view=$view', themeMode: mode);
  if (session) {
    await app.container.read(sessionProvider.notifier).refresh();
    await tester.pump();
  }
  await settle(tester);
  return app;
}

/// 지도 타일·핀 사진을 진짜 비동기로 돌림 — 지도의 '불러오는 중' 상자가 걷힐 때까지(바쁜 PC에서도 약 10초까지).
/// 상자가 덮여 있으면 손동작이 지도에 닿지 않아 시험이 PC 부하에 흔들린다.
Future<void> _decodeMap(WidgetTester tester) async {
  final waiting = find.descendant(of: find.byType(PaperMap), matching: find.byType(WaitDots));
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 200));
    if (i >= 3 && waiting.evaluate().isEmpty) break;
  }
}

/// 캐러셀 왼쪽 20에 멈춘 카드의 저장 id
int _leftCard(WidgetTester tester) {
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('car:')).evaluate()) {
    final key = e.widget.key! as ValueKey<String>;
    if ((tester.getRect(find.byKey(key)).left - 20).abs() < 1) return int.parse(key.value.substring(4));
  }
  fail('왼쪽에 멈춘 카드가 없음');
}

/// 칩·알약 줄 아래, 캐러셀 위에서 핀(머리)·조작 요소와 겹치지 않는 빈 지도 자리(전역 좌표)
Offset _blankMap(WidgetTester tester) {
  final layer = tester.widget<PinHitLayer>(find.byType(PinHitLayer));
  final box = tester.getRect(find.byType(PinHitLayer));
  final top = mapChipsTop(tester.element(find.byType(PaperMap))) + 52 + 40 + 30;
  final bottom = 844 - 34 - 8 - 64 - 12 - 185 - 70.0;
  for (var y = top; y < bottom; y += 23) {
    for (var x = 60.0; x < 330; x += 31) {
      final local = Offset(x, y) - box.topLeft;
      final clear = [for (var dy = -40.0; dy <= 40; dy += 20) for (var dx = -40.0; dx <= 40; dx += 20) local + Offset(dx, dy)]
          .every((q) => layer.markAt(q, box.size) == null);
      if (clear) return Offset(x, y);
    }
  }
  fail('빈 지도 자리를 못 찾음');
}

Map<String, Object?> _place(Map<String, Object?> j, Map<String, Object?> place) =>
    {...j, 'place': {...(j['place']! as Map).cast<String, Object?>(), ...place}};

void main() {
  setUp(() => PaperTileProvider.debugFetch = fakeTile);
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    PinHolds.instance.value = const {};
  });

  group('T1 목록', () {
    testWidgets('내용: 제목·연결 줄·칩·카드·장소 없는 릴스 줄(웹 문구)', (tester) async {
      await _places(tester);
      expect(find.bySemanticsLabel('장소 5곳'), findsOneWidget);
      expect(find.text('인스타 @jiwoo.trip 연결됨'), findsOneWidget);
      expect(find.text('전체'), findsOneWidget);
      expect(find.text('안 담은 곳'), findsOneWidget);
      expect(find.text('지도에 없는 곳'), findsOneWidget);
      expect(find.byKey(const ValueKey('card:1')), findsOneWidget);
      await tester.scrollUntilVisible(find.text('장소 없는 릴스 1개'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('장소 없는 릴스 1개'), findsOneWidget);
    });

    testWidgets('배치: 머리 줄 y 47 · 큰 제목 99 · 칩 줄 169(높이 52) · 첫 카드 221(169×300)', (tester) async {
      await _places(tester);
      expect(tester.getRect(find.byKey(kPlacesChipsKey)).top, 169);
      expect(tester.getRect(find.byKey(kPlacesChipsKey)).height, 52);
      final card = tester.getRect(find.byKey(const ValueKey('card:1')));
      expect(card.top, 221);
      expect(card.size, const Size(169, 300));
      expect(card.left, 20);
    });

    testWidgets('미연결·저장 있음: 연결 안내 글자 버튼 → /connect', (tester) async {
      await _places(tester, session: false);
      expect(find.text('인스타 연결하고 릴스 모으기'), findsOneWidget);
    });

    testWidgets('불러오는 중: 200ms 전 빈칸, 뒤 SkReelGrid(머리는 그대로)', (tester) async {
      final api = FakeApi.fromFixtures();
      final gate = Completer<void>();
      api.gate = (m, p) async {
        if (m == 'GET' && p == '/saves') await gate.future;
      };
      await pumpApp(tester, api: api, location: '/places?view=list', settleFirst: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkReelGrid), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(SkReelGrid), findsOneWidget);
      expect(find.text('장소'), findsWidgets);
      gate.complete();
      await settle(tester);
      expect(find.byType(SkReelGrid), findsNothing);
      expect(find.byKey(const ValueKey('card:1')), findsOneWidget);
    });

    testWidgets('빈 상태: 미연결·저장 0 → 내 장소 + 릴스를 보내면 여기 모여요 + [인스타 연결하기](알약 위)', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves.clear();
      await _places(tester, api: api, session: false);
      expect(find.text('내 장소'), findsWidgets);
      expect(find.text('릴스를 보내면 여기 모여요'), findsOneWidget);
      expect(find.text('처음 한 번 인스타 계정을 연결해 주세요.'), findsOneWidget);
      expect(find.byKey(kPlacesChipsKey), findsNothing);
      final btn = tester.getRect(find.text('인스타 연결하기'));
      expect(btn.bottom, lessThan(844 - 34 - 8 - 64), reason: '빈 상태 버튼이 알약에 가림');
    });

    testWidgets('빈 상태: 연결됨·저장 0 → 아직 저장한 장소가 없어요 + 3단계', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves.clear();
      await _places(tester, api: api);
      expect(find.text('아직 저장한 장소가 없어요'), findsOneWidget);
      expect(find.text('인스타에서 릴스를 열고'), findsOneWidget);
      expect(find.text('공유 버튼을 눌러'), findsOneWidget);
      expect(find.text('연결 코드를 보냈던 DM 방을 골라 보내요'), findsOneWidget);
    });

    testWidgets('오류(데이터 없음): 격자 자리 장소를 불러오지 못했어요 + 다시 시도', (tester) async {
      final api = FakeApi.fromFixtures();
      for (var i = 0; i < 5; i++) {
        api.failNext('GET', '/saves');
      }
      await pumpApp(tester, api: api, location: '/places?view=list', settleFirst: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('장소를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('장소'), findsWidgets);
    });

    testWidgets('거르기 0: 조건에 맞는 장소가 없어요 + [전체 보기] → 전체', (tester) async {
      final app = await _places(tester);
      await app.go('/places?view=list&filter=cat:cafe');
      await settle(tester);
      expect(find.text('조건에 맞는 장소가 없어요'), findsOneWidget);
      await tester.tap(find.text('전체 보기'));
      await settle(tester);
      expect(app.location, isNot(contains('filter')));
      expect(find.byKey(const ValueKey('card:1')), findsOneWidget);
    });

    testWidgets('칩 고르기: 주소에 replace + selection 한 번 + 거른 카드만(남는 카드 F9 전환 뒤)', (tester) async {
      final rec = recordHaptics(tester);
      final app = await _places(tester, api: FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json'));
      await tester.tap(find.text('안 담은 곳'));
      await settle(tester);
      expect(app.location, contains('filter=unassigned'));
      expect(rec, [Haptic.selection]);
      expect(find.byKey(const ValueKey('card:9')), findsOneWidget);
      expect(find.byKey(const ValueKey('card:1')), findsNothing);
    });

    testWidgets('오프라인: 띠가 머리 줄 바로 아래, 칩 줄이 36 내려감, 머리 줄 버튼을 덮지 않음', (tester) async {
      final app = await _places(tester);
      app.api.offlineMode = true;
      app.api.offline.set(true);
      await settle(tester);
      expect(tester.getRect(find.byType(OfflineBand).first).top, 47 + 52);
      expect(tester.getRect(find.byKey(kPlacesChipsKey)).top, 169 + 36);
      expectNotCoveredByBand(tester, find.bySemanticsLabel(kSettingsAvatarLabel));
    });

    testWidgets('글자 배율 2.0: 넘침 없음 · 격자 1열(카드 350 폭)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _places(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byKey(const ValueKey('card:1'))).width, 350);
    });

    testWidgets('다크: 예외 없이 그림', (tester) async {
      await _places(tester, mode: ThemeMode.dark);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('card:1')), findsOneWidget);
    });

    testWidgets('움직임 줄이기: 목록·지도 전환 뒤 진행 중 애니메이션 0', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _places(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.tap(find.text('지도'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await settle(tester);
      expect(find.byType(PlacesScreen), findsOneWidget);
      expect(FlightHost.current!.activeCount, 0);
    });

    testWidgets('SM5: 새 저장 → 토스트(웹 문구) + 맨 앞 칸에 위 40에서 떨어짐, 폴링 햅틱 0', (tester) async {
      final rec = recordHaptics(tester);
      final app = await _places(tester);
      final first = Map<String, Object?>.from(app.api.serverSaves.first);
      app.api.serverSaves.insert(0, {...first, 'id': 77, 'title': '오모테산도 카페', 'createdAt': (first['createdAt']! as int) + 100000, 'tripIds': <int>[]});
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160)); // 줄 바뀌는 카드 페이드 아웃 150ms 뒤 끼어듦
      expect(ToastController.instance.currentText, '오모테산도 카페를 저장했어요');
      final cell = find.byKey(const ValueKey('card:77'));
      expect(cell, findsOneWidget);
      final y0 = tester.getRect(cell).top;
      await tester.pump(const Duration(milliseconds: 400));
      final y1 = tester.getRect(cell).top;
      expect(y1, closeTo(221, 1));
      expect(y0, lessThan(y1), reason: '위에서 떨어지며 들어옴');
      expect(rec, isEmpty);
      await settle(tester);
    });

    testWidgets('SM1: 몰입 보기에서 멈춘 장의 칸이 화면 밖이면 격자가 그 자리로 jumpTo', (tester) async {
      final app = await _places(tester);
      await tester.tap(find.byKey(const ValueKey('card:1')));
      await settle(tester);
      final pc = PrimaryScrollController.of(tester.element(find.byType(PlacesGrid)));
      expect(pc.position.pixels, 0);
      // 마지막 장(아래 줄)으로 넘김
      final viewer = find.byType(ViewerScreen);
      for (var i = 0; i < 4; i++) {
        await tester.fling(viewer, const Offset(0, -500), 1500);
        await settle(tester);
      }
      expect(pc.position.pixels, greaterThan(0), reason: '격자가 그 칸으로 미리 내려가 있어야 Hero가 제 칸으로 감');
      expect(app.location, startsWith('/places'));
    });
  });

  group('SM6 목록 ↔ 지도', () {
    testWidgets('전환 중 프레임마다 칩 줄은 하나, y는 단조로 169 → 99, 600ms 안에 끝, selection 한 번', (tester) async {
      final rec = recordHaptics(tester);
      final app = await _places(tester);
      await tester.tap(find.text('지도'));
      final ys = <double>[];
      for (var t = 0; t < 700; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expectSingle(find.byKey(kPlacesChipsKey));
        ys.add(tester.getRect(find.byKey(kPlacesChipsKey)).top);
      }
      expect(ys.first, lessThanOrEqualTo(169));
      expect(ys.last, 99);
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i], lessThanOrEqualTo(ys[i - 1] + 0.01), reason: '칩 줄이 되돌아감(프레임 $i)');
      }
      expect(FlightHost.current!.activeCount, 0, reason: '600ms 상한');
      expect(rec, [Haptic.selection]);
      expect(app.location, contains('view=map'));
      await settle(tester);
      // 거꾸로
      await tester.tap(find.text('목록'));
      final back = <double>[];
      for (var t = 0; t < 700; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expectSingle(find.byKey(kPlacesChipsKey));
        back.add(tester.getRect(find.byKey(kPlacesChipsKey)).top);
      }
      expect(back.last, 169);
      for (var i = 1; i < back.length; i++) {
        expect(back[i], greaterThanOrEqualTo(back[i - 1] - 0.01));
      }
      expect(app.location, contains('view=list'));
    });

    testWidgets('진행 중 다시 누름: 비행은 끝 모습으로 점프, 보기는 바로 바뀜', (tester) async {
      await _places(tester);
      await tester.tap(find.text('지도'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(FlightHost.current!.activeCount, greaterThan(0));
      await tester.tap(find.text('목록'));
      await tester.pump();
      expect(FlightHost.current!.activeCount, 0);
      await settle(tester);
      expect(tester.getRect(find.byKey(kPlacesChipsKey)).top, 169);
    });
  });

  group('T2 지도', () {
    testWidgets('상태 알약: 찾는 중·지도에 없는 곳 n › → 목록 + 거르기 offmap', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves[1] = _place(api.serverSaves[1], {'status': 'analyzing', 'lat': null, 'lng': null});
      api.serverSaves[2] = _place(api.serverSaves[2], {'status': 'no_location', 'lat': null, 'lng': null});
      final app = await _places(tester, api: api, view: 'map');
      expect(find.text('릴스 1개에서 장소를 찾고 있어요'), findsOneWidget);
      expect(find.text('지도에 없는 곳 2'), findsOneWidget);
      expect(find.text('지도에 없는 곳'), findsNothing, reason: '지도 칩 줄에는 지도에 없는 곳 칩이 없음');
      await tester.tap(find.text('지도에 없는 곳 2'));
      await settle(tester);
      expect(app.location, contains('view=list'));
      expect(app.location, contains('filter=offmap'));
    });

    testWidgets('캐러셀: 아래 끝 = 알약 위 − 12, 카드 104×185, 왼쪽 20 · 토스트 기준선 = 캐러셀 위 − 8', (tester) async {
      await _places(tester, view: 'map');
      final first = tester.getRect(find.byKey(const ValueKey('car:1')));
      expect(first.size, const Size(104, 185));
      expect(first.left, 20);
      expect(first.bottom, 844 - 34 - 8 - 64 - 12);
    });

    testWidgets('핀 누름: 캐러셀이 그 카드로 + selection / 고른 핀 다시 누름: 몰입 보기(핀 원 사각에서)', (tester) async {
      await _places(tester, view: 'map');
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 200));
      }
      final rec = recordHaptics(tester);
      // 핀 판정 자체(반경 22·두 번 누름과 안 다툼)는 F 시험이 잰다 — 여기서는 판정 층이 부르는 화면 쪽 처리
      final layer = tester.widget<PinHitLayer>(find.byType(PinHitLayer));
      layer.onPinTap!(6);
      await tester.pump(const Duration(milliseconds: 500));
      await settle(tester);
      expect(rec, [Haptic.selection]);
      expect(tester.getRect(find.byKey(const ValueKey('car:6'))).left, 20, reason: '캐러셀이 그 카드로 굴러옴');
      layer.onPinTap!(6);
      await settle(tester);
      expect(find.byType(ViewerScreen), findsOneWidget);
      expect(rec, [Haptic.selection], reason: '화면 열기는 햅틱 없음');
    });

    // ---- 지도 손동작(로드맵 2026-12-08 #3): 줄의 빈 틈은 지도로 · 캐러셀은 확대를 바꾸지 않음 · 빈 곳 누름은 선택 풀기 ----

    testWidgets('캐러셀을 넘겨도 확대는 그대로(확대 15 강제 없음) + 멈춘 카드의 핀이 지도에 보임', (tester) async {
      await _places(tester, view: 'map');
      await _decodeMap(tester);
      final ctl = tester.widget<PaperMap>(find.byType(PaperMap)).controller!;
      final z0 = ctl.zoom!;
      expect((z0 - 15).abs(), greaterThan(0.5), reason: '처음 확대가 15가 아니어야 이 시험이 뜻이 있음');
      await tester.drag(find.byKey(const ValueKey('car:1')), const Offset(-130, 0));
      await settle(tester);
      expect(ctl.zoom, closeTo(z0, 1e-6), reason: '사용자가 둔 확대를 지킴');
      final id = _leftCard(tester);
      expect(id, isNot(1), reason: '다음 카드로 넘어감');
      final tip = ctl.pinPoint(id)!;
      expect(tip.dy, inInclusiveRange(mapChipsTop(tester.element(find.byType(PaperMap))), 844 - 34 - 8 - 64 - 12 - 185));
      expect(tip.dx, inInclusiveRange(0, 390));
    });

    testWidgets('지도 위 줄의 빈 틈(캐러셀 카드 사이·칩 줄 끝)에서 시작한 끌기는 지도를 움직임', (tester) async {
      await _places(tester, view: 'map');
      await _decodeMap(tester);
      final ctl = tester.widget<PaperMap>(find.byType(PaperMap)).controller!;
      final car = tester.getRect(find.byKey(const ValueKey('car:1')));
      final carousel = tester.state<ScrollableState>(find.ancestor(of: find.byKey(const ValueKey('car:1')), matching: find.byType(Scrollable)).first);
      final px0 = carousel.position.pixels;
      final c0 = ctl.center!;
      // 카드 사이 틈(10) 가운데에서 가로로
      await tester.dragFrom(Offset(car.right + 5, car.center.dy), const Offset(-120, 0));
      await settle(tester);
      expect(ctl.center!.longitude, greaterThan(c0.longitude + 1e-4), reason: '틈에서 끈 손가락은 지도를 옮김');
      expect(carousel.position.pixels, px0, reason: '캐러셀은 그대로');
      // 칩 줄 끝 빈 자리에서 세로로
      final row = tester.getRect(find.byKey(kPlacesChipsKey));
      final chipsRight = find
          .descendant(of: find.byKey(kPlacesChipsKey), matching: find.byType(Pressable))
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)).right)
          .fold<double>(0, (a, b) => a > b ? a : b);
      expect(chipsRight, lessThan(row.right - 40), reason: '칩 줄 끝에 빈 자리가 있어야');
      final c1 = ctl.center!;
      await tester.dragFrom(Offset(row.right - 20, row.center.dy), const Offset(0, 100));
      await settle(tester);
      expect(ctl.center!.latitude, greaterThan(c1.latitude + 1e-4), reason: '칩 줄 빈 자리에서 끈 손가락도 지도를 옮김');
      // 카드·칩 위는 여전히 그 줄 것: 카드를 끌면 캐러셀이 넘어간다
      await tester.drag(find.byKey(const ValueKey('car:1')), const Offset(-130, 0));
      await settle(tester);
      expect(carousel.position.pixels, greaterThan(px0));
    });

    testWidgets('지도 보기에서 거르기 칩을 바꾸면 새 핀 전체에 한 번 맞춤(옮겨 둔 카메라가 남아 [전체 보기]가 뜨지 않음)', (tester) async {
      await _places(tester, view: 'map', api: FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json'));
      await _decodeMap(tester);
      final ctl = tester.widget<PaperMap>(find.byType(PaperMap)).controller!;
      double fitAll() => tester.widget<AnimatedOpacity>(find.ancestor(of: find.byKey(kMapFitAllKey), matching: find.byType(AnimatedOpacity)).first).opacity;
      await tester.dragFrom(_blankMap(tester), const Offset(0, -200));
      await settle(tester);
      expect(fitAll(), 1, reason: '손으로 옮겨 전체 맞춤에서 벗어남');
      final moved = ctl.center!;
      await tester.tap(find.descendant(of: find.byKey(kPlacesChipsKey), matching: find.text('안 담은 곳')));
      await settle(tester);
      expect(fitAll(), 0, reason: '거른 핀 전체에 맞춰졌으니 [전체 보기]가 필요 없음');
      expect(ctl.center!.latitude, isNot(closeTo(moved.latitude, 1e-4)), reason: '카메라가 새 핀으로 옮겨감');
      // 다시 '전체'로: 이번에도 한 번 맞춤(핀 하나에 맞춘 카메라에서 다섯 핀 전체로)
      final one = ctl.center!;
      await tester.tap(find.descendant(of: find.byKey(kPlacesChipsKey), matching: find.text('전체')));
      await settle(tester);
      expect(fitAll(), 0);
      expect(ctl.center!.latitude, isNot(closeTo(one.latitude, 1e-4)));
    });

    testWidgets('빈 지도를 누르면 고른 핀이 풀림(다시 누르면 몰입 보기가 아니라 다시 고름)', (tester) async {
      await _places(tester, view: 'map');
      await _decodeMap(tester);
      final rec = recordHaptics(tester);
      final layer = tester.widget<PinHitLayer>(find.byType(PinHitLayer));
      layer.onPinTap!(6);
      await settle(tester);
      expect(rec, [Haptic.selection]);
      await tester.tapAt(_blankMap(tester));
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      layer.onPinTap!(6);
      await settle(tester);
      expect(find.byType(ViewerScreen), findsNothing, reason: '선택이 풀렸으니 몰입 보기가 아니라 다시 고름');
      expect(rec, [Haptic.selection, Haptic.selection]);
    });
  });

  group('P6 장소 더하기', () {
    testWidgets('미연결(계정 모름): 인스타 계정 연결하기가 주인공 + 주 버튼 [인스타 계정 연결하기] + 준비 중 두 줄', (tester) async {
      final app = await _places(tester, session: false);
      unawaited(showHowtoSheet(app.branchContext(0)));
      await settle(tester);
      expect(find.text('장소 더하기'), findsWidgets);
      expect(find.text('연결 코드를 DM으로 보내면 그다음부터 릴스가 여기 모여요'), findsOneWidget);
      expect(find.text('구글맵 저장 목록 가져오기'), findsOneWidget);
      expect(find.text('스크린샷 자동 저장'), findsOneWidget);
      expect(find.text('인스타 계정 연결하기'), findsNWidgets(2));
    });

    testWidgets('연결됨(계정 모름): DM 줄을 누르면 3단계가 그 자리에서 펼쳐짐(시트 높이 그대로) + [닫기]', (tester) async {
      final app = await _places(tester);
      unawaited(showHowtoSheet(app.branchContext(0)));
      await settle(tester);
      expect(find.text('@jiwoo.trip 계정으로 보낸 릴스가 저장돼요'), findsOneWidget);
      expect(find.text('닫기'), findsOneWidget);
      final sheet = tester.getRect(find.byType(HowtoBody));
      await tester.tap(find.text('DM으로 릴스 보내기'));
      await settle(tester);
      expect(find.text('공유 버튼을 눌러'), findsOneWidget);
      expect(tester.getRect(find.byType(HowtoBody)), sheet);
      await tester.tap(find.text('닫기'));
      await settle(tester);
      expect(find.byType(HowtoBody), findsNothing);
    });
  });

  group('햅틱 예산(§8.4)', () {
    testWidgets('T1 카드 열기 → V1 5장 넘기기 → V2 → ⋯ → 닫기: 0회', (tester) async {
      final rec = recordHaptics(tester);
      await _places(tester);
      await tester.tap(find.byKey(const ValueKey('card:1')));
      await settle(tester);
      for (var i = 0; i < 5; i++) {
        await tester.fling(find.byType(ViewerScreen), const Offset(0, -500), 1500);
        await settle(tester);
      }
      await tester.fling(find.byType(ViewerScreen), const Offset(0, 2000), 3000);
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('장소 정보').first);
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('더보기').last);
      await settle(tester);
      for (var i = 0; i < 3; i++) {
        await tester.binding.handlePopRoute();
        await settle(tester);
      }
      expect(rec, isEmpty);
    });

    testWidgets('T1 칩 고르기 → [지도] → 핀 고르기: selection 3회', (tester) async {
      final rec = recordHaptics(tester);
      await _places(tester, api: FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json'));
      await tester.tap(find.text('안 담은 곳'));
      await settle(tester);
      await tester.tap(find.text('지도'));
      await settle(tester);
      tester.widget<PinHitLayer>(find.byType(PinHitLayer)).onPinTap!(9);
      await settle(tester);
      expect(rec, [Haptic.selection, Haptic.selection, Haptic.selection]);
    });
  });
}
