// W2 몰입 보기(V1)·장소 면(V2)·M1·P3·P4·P5 위젯 시험(명세 §7 V1·V2·M1·P3·P4·P5, §8.2 SM3·SM7·SM18, §10.4).
// 배치(위 줄·레일·덮개 아래 끝·재생 원) · 상태 블록 · 높이 고정(위치 블록 160·바닥 줄) · 글자 배율 · 쓰기 흐름(FakeApi) · 햅틱.
import 'dart:async';
import 'dart:io' show sleep;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/place/location_block.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/place/place_bottom_bar.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/player_sheet.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/fly_pin.dart' show PinHolds;
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/samples.dart';

Map<String, Object?> _place(Map<String, Object?> j, Map<String, Object?> place, [Map<String, Object?> extra = const {}]) =>
    {...j, 'place': {...(j['place']! as Map).cast<String, Object?>(), ...place}, ...extra};

Future<AppHarness> _app(WidgetTester tester, {FakeApi? api, ThemeMode mode = ThemeMode.light}) async {
  final app = await pumpApp(tester, api: api, location: '/places?view=list', themeMode: mode);
  await app.container.read(sessionProvider.notifier).refresh();
  await settle(tester);
  return app;
}

List<Save> _saves(AppHarness app) => app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;

Future<void> _open(WidgetTester tester, AppHarness app, List<int> ids, {int index = 0}) async {
  unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: ids), initialIndex: index));
  await settle(tester);
}

void main() {
  setUp(() => PaperTileProvider.debugFetch = fakeTile);
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    PinHolds.instance.value = const {};
  });

  group('V1 몰입 보기', () {
    testWidgets('배치: 위 줄 y 61(←·장소 · 1 / 5) · 재생 원 y 159 · 레일 아래 끝 610 · 덮개 아래 끝 794 · 띠 ≤ 0.40', (tester) async {
      final app = await _app(tester);
      final ids = [for (final s in _saves(app).where((s) => s.place.status == PlaceStatus.found)) s.id];
      await _open(tester, app, ids);
      expect(find.text('장소 · 1 / 5'), findsOneWidget);
      expect(tester.getRect(find.bySemanticsLabel('뒤로').last).top, 61);
      final play = tester.getRect(find.bySemanticsLabel('원본 릴스 재생').first);
      expect(play.top, 47 + 112 - 6);
      final rail = tester.getRect(find.bySemanticsLabel('더보기').last);
      expect(rail.bottom, closeTo(844 - 34 - 200, 0.5));
      final title = tester.getRect(find.byKey(const ValueKey('viewer-title')));
      expect(title.top, greaterThan(844 * 0.6 - 1), reason: '띠가 화면의 40%를 넘음');
      final more = tester.getRect(find.text('더보기').last);
      expect(more.bottom, lessThanOrEqualTo(844 - 34 - 16 + 4));
    });

    testWidgets('세로 넘기기: 다음 장 → 위 가운데 숫자 · 마지막 뒤 끝 카드 \'릴스 n개를 다 봤어요\' + [릴스 더 보내기]', (tester) async {
      final app = await _app(tester);
      final ids = [for (final s in _saves(app).where((s) => s.place.status == PlaceStatus.found)) s.id];
      await _open(tester, app, ids, index: 3);
      await tester.fling(find.byType(ViewerScreen), const Offset(0, -500), 1500);
      await settle(tester);
      expect(find.text('장소 · 5 / 5'), findsOneWidget);
      await tester.fling(find.byType(ViewerScreen), const Offset(0, -500), 1500);
      await settle(tester);
      expect(find.text('릴스 5개를 다 봤어요'), findsOneWidget);
      expect(find.text('릴스 더 보내기'), findsOneWidget);
    });

    testWidgets('재생 원 누름: 플레이어 시트(0.92, 화면 끝 판) · 웹뷰 없는 곳은 여기서 재생할 수 없어요 + [인스타에서 열기]', (tester) async {
      final app = await _app(tester);
      await _open(tester, app, [_saves(app).first.id]);
      await tester.tap(find.bySemanticsLabel('원본 릴스 재생').first);
      await settle(tester);
      expect(find.byType(PlayerBody), findsOneWidget);
      expect(find.text('여기서 재생할 수 없어요'), findsOneWidget);
      expect(find.text('인스타에서 열기'), findsOneWidget);
    });

    testWidgets('상태 블록: 맞나요?(이름 추측) → [맞아요] 기다림 → PATCH → 토스트 + light', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves[0] = _place(api.serverSaves[0], {'status': 'no_location', 'lat': null, 'lng': null}, {'placeGuess': '규카츠 모토무라', 'placeConfirmed': null});
      final app = await _app(tester, api: api);
      final s = _saves(app).firstWhere((x) => x.id == api.serverSaves[0]['id']);
      await _open(tester, app, [s.id]);
      expect(find.text('‘규카츠 모토무라’ 맞나요?'), findsOneWidget);
      expect(find.text('맞으면 이 이름으로 다시 찾아볼게요'), findsOneWidget);
      final rec = recordHaptics(tester);
      await tester.tap(find.text('맞아요'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.calls.where((c) => c.method == 'PATCH').length, 1);
      expect(ToastController.instance.currentText, '‘규카츠 모토무라’ 이름으로 다시 찾아볼게요');
      expect(rec, [Haptic.light]);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('위치를 다시 찾는 중이에요'), findsOneWidget);
      await tester.pump(const Duration(seconds: 13)); // '다시 찾는 중' 보류 시간(12초)이 끝나게
    });

    testWidgets('상태 블록이 바뀌어도 덮개 띠 윗변(제목 y)이 그대로', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves[0] = _place(api.serverSaves[0], {'status': 'analyzing', 'lat': null, 'lng': null});
      final app = await _app(tester, api: api);
      final id = api.serverSaves[0]['id']! as int;
      await _open(tester, app, [id]);
      expect(find.text('장소 찾는 중'), findsOneWidget);
      final before = tester.getRect(find.byKey(const ValueKey('viewer-title'))).top;
      api.serverSaves[0] = _place(api.serverSaves[0], {'status': 'found', 'lat': 35.6588, 'lng': 139.7006});
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('장소 찾는 중'), findsNothing);
      expect(tester.getRect(find.byKey(const ValueKey('viewer-title'))).top, before);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('레일 [지도]: 좌표 없으면 warning + 아직 지도에 없는 곳이에요', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves[0] = _place(api.serverSaves[0], {'status': 'no_location', 'lat': null, 'lng': null});
      final app = await _app(tester, api: api);
      await _open(tester, app, [api.serverSaves[0]['id']! as int]);
      final rec = recordHaptics(tester);
      await tester.tap(find.bySemanticsLabel('지도에서 보기').last);
      await tester.pump();
      expect(rec, [Haptic.warning]);
      expect(ToastController.instance.currentText, '아직 지도에 없는 곳이에요');
      await settle(tester);
    });

    testWidgets('글자 배율 2.0(몰입 보기 상한 1.6): 넘침 없음 · 레일 글자 숨김', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = await _app(tester);
      await _open(tester, app, [_saves(app).first.id]);
      expect(tester.takeException(), isNull);
      expect(find.text('정보'), findsNothing, reason: '1.4 넘으면 레일 글자 숨김');
      expect(find.bySemanticsLabel('장소 정보'), findsWidgets);
    });

    testWidgets('V2 위에 덮이면 V1 덮개가 사라짐(SM18) · 장소 면 → 뒤로 = V1', (tester) async {
      final app = await _app(tester);
      final s = _saves(app).first;
      await _open(tester, app, [s.id]);
      await tester.tap(find.bySemanticsLabel('장소 정보').last);
      await settle(tester);
      expect(find.byType(PlaceFaceScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(PlaceFaceScreen), findsNothing);
      expect(find.byType(ViewerScreen), findsOneWidget);
    });
  });

  group('SM3 담기', () {
    testWidgets('두 번 누름 → medium + 핀 + 120ms 뒤 P5 → 티켓 누름 → 성공 success + 토스트 + 시트 닫힘', (tester) async {
      final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
      final app = await _app(tester, api: api);
      await app.container.read(cacheProvider).load<List<Trip>>(ResKey.trips);
      await _open(tester, app, [9]);
      final rec = recordHaptics(tester);
      await tester.tapAt(const Offset(160, 360));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(160, 360));
      await tester.pump();
      expect(rec, [Haptic.medium]);
      expect(FlightHost.current!.activeCount, 1, reason: '핀이 튀어나옴');
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('어느 여행에 담을까요?'), findsNothing, reason: '120ms 전에는 시트 없음');
      // 시트가 다 열릴 때까지(120 + 420ms) — 핀이 까딱이며 기다리는 루프라 pumpAndSettle은 쓰지 않음
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('어느 여행에 담을까요?'), findsOneWidget);
      expect(FlightHost.current!.activeCount, 1, reason: '시트가 열려도 핀은 기다림(점프 안 됨)');
      // 서버 쪽 목록도 담김으로(FakeApi는 담기 뒤 saves의 tripIds를 바꾸지 않음 — 폴링이 되돌리지 않게)
      api.gate = (m, p) async {
        if (m == 'POST' && p == '/trips/1/places') {
          final i = api.serverSaves.indexWhere((j) => j['id'] == 9);
          api.serverSaves[i] = {...api.serverSaves[i], 'tripIds': [1]};
        }
      };
      await tester.tap(find.text('도쿄 먹방 3박 4일'));
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(api.calls.where((c) => c.method == 'POST' && c.path == '/trips/1/places').length, 1);
      expect(rec, [Haptic.medium, Haptic.success]);
      expect(ToastController.instance.currentText, '도쿄 먹방 3박 4일에 담았어요');
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('어느 여행에 담을까요?'), findsNothing);
      expect(find.bySemanticsLabel('여행 1곳에 담김, 여행에 담기'), findsOneWidget, reason: '레일 [담기]가 담김 n으로');
    });

    testWidgets('핀 뒤 120ms는 앱 시계로 잰다 — 여행 목록 받기가 실제로 오래 걸려도(기기 부하) 시트는 가짜 시간 120ms에 열림', (tester) async {
      final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
      final app = await _app(tester, api: api);
      await _open(tester, app, [9]);
      expect(app.container.read(cacheProvider).peek<List<Trip>>(ResKey.trips), isNull, reason: '캐시가 비어 받기를 기다리는 길');
      var slow = 0;
      api.gate = (m, p) async {
        if (m == 'GET' && p == '/trips') {
          slow++;
          sleep(const Duration(milliseconds: 80)); // 실제 시간만 흐름(가짜 시간 0) — 실제 시간으로 재면 시트가 80ms 당겨짐
        }
      };
      await tester.tapAt(const Offset(160, 360));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(160, 360));
      await tester.pump();
      expect(FlightHost.current!.activeCount, 1, reason: '핀이 튀어나옴');
      await tester.pump(kAddPinLead - const Duration(milliseconds: 1));
      expect(find.byType(PickTripBody), findsNothing, reason: '119ms: 아직 시트 없음');
      expect(slow, 1, reason: '시트를 열기 전에 여행 목록을 한 번 받음(실제 시간 80ms)');
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(PickTripBody), findsOneWidget, reason: '120ms: 시트 열림');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });

    testWidgets('P5 실패: 기다림 풀림 + 토스트 + error, 시트 그대로', (tester) async {
      final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
      final app = await _app(tester, api: api);
      final save = _saves(app).firstWhere((s) => s.id == 9);
      unawaited(showPickTrip(app.branchContext(0), save));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await settle(tester);
      api.failNext('POST', '/trips/1/places');
      final rec = recordHaptics(tester);
      await tester.tap(find.text('도쿄 먹방 3박 4일'));
      await settle(tester);
      expect(rec, [Haptic.error]);
      expect(find.text('어느 여행에 담을까요?'), findsOneWidget);
    });

    testWidgets('P5 높이 = 96 + 88 × min(여행+1, 4) + 24 · 담김 여행은 누를 수 없음', (tester) async {
      final app = await _app(tester);
      await app.container.read(cacheProvider).load<List<Trip>>(ResKey.trips);
      final save = _saves(app).first; // 여행 1에 담김
      unawaited(showPickTrip(app.branchContext(0), save));
      await settle(tester);
      expect(pickTripHeight(app.branchContext(0), 1), 96 + 88 * 2 + 24);
      expect(find.bySemanticsLabel('도쿄 먹방 3박 4일, 담김'), findsOneWidget);
      await tester.tap(find.text('도쿄 먹방 3박 4일'));
      await settle(tester);
      expect(app.api.calls.where((c) => c.method == 'POST').length, 0);
    });

    testWidgets('장소 없는 릴스 두 번 누름(저장 맥락): warning + 토스트, P5 없음', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves[0] = _place(api.serverSaves[0], {'status': 'not_place', 'lat': null, 'lng': null});
      final app = await _app(tester, api: api);
      await _open(tester, app, [api.serverSaves[0]['id']! as int]);
      final rec = recordHaptics(tester);
      await tester.tapAt(const Offset(160, 360));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(160, 360));
      await tester.pump(const Duration(milliseconds: 400));
      expect(rec, [Haptic.warning]);
      expect(ToastController.instance.currentText, '장소를 찾으면 여행에 담을 수 있어요');
      expect(find.text('어느 여행에 담을까요?'), findsNothing);
    });
  });

  group('V2 장소 면', () {
    testWidgets('위치 블록 160 · 바닥 줄 높이가 상태(찾음 → 찾는 중 → 못 찾음)에 따라 바뀌지 않음', (tester) async {
      final api = FakeApi.fromFixtures();
      final app = await _app(tester, api: api);
      final id = api.serverSaves[0]['id']! as int;
      final ctx = saveViewerContext(filter: null, orderSaveIds: [id]);
      unawaited(openPlaceFace(app.branchContext(0), ctx, ViewerItem(save: _saves(app).firstWhere((s) => s.id == id))));
      await settle(tester);
      Rect loc() => tester.getRect(find.byType(LocationBlock));
      Rect bar() => tester.getRect(find.byType(SaveBottomBar));
      final l0 = loc(), b0 = bar();
      expect(l0.height, 160);
      for (final st in [
        {'status': 'analyzing', 'lat': null, 'lng': null},
        {'status': 'no_location', 'lat': null, 'lng': null},
      ]) {
        api.serverSaves[0] = _place(api.serverSaves[0], st);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 300));
        expect(loc().height, 160, reason: '$st');
        expect(loc().top, l0.top, reason: '$st');
        expect(bar(), b0, reason: '$st');
      }
    });

    testWidgets('바닥 줄: 안 담김 → 아직 여행에 안 담았어요 + [여행에 담기] / 담김 → {여행}에 담겨 있어요', (tester) async {
      final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
      final app = await _app(tester, api: api);
      await app.container.read(cacheProvider).load<List<Trip>>(ResKey.trips);
      final ctx = saveViewerContext(filter: null, orderSaveIds: [9, 1]);
      unawaited(openPlaceFace(app.branchContext(0), ctx, ViewerItem(save: _saves(app).firstWhere((s) => s.id == 9))));
      await settle(tester);
      expect(find.text('아직 여행에 안 담았어요'), findsOneWidget);
      expect(find.text('여행에 담기'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      unawaited(openPlaceFace(app.branchContext(0), ctx, ViewerItem(save: _saves(app).firstWhere((s) => s.id == 1))));
      await settle(tester);
      expect(find.bySemanticsLabel('도쿄 먹방 3박 4일에 담겨 있어요'), findsOneWidget);
      expect(find.text('새 여행 만들어 담기'), findsOneWidget, reason: '여행이 하나뿐이고 이미 담김');
    });

    testWidgets('글자 배율 2.0 · 다크: 넘침 없음', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = await _app(tester, mode: ThemeMode.dark);
      final s = _saves(app).first;
      unawaited(openPlaceFace(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), ViewerItem(save: s)));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(LocationBlock)).height, greaterThanOrEqualTo(160));
    });
  });

  group('M1 · P3 · P4', () {
    testWidgets('M1 꾹: medium + 미리보기 + 저장 맥락 줄(웹 문구)', (tester) async {
      await _app(tester);
      final rec = recordHaptics(tester);
      final g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('card:1'))));
      await tester.pump(const Duration(milliseconds: 400));
      await g.up();
      await settle(tester);
      expect(rec, [Haptic.medium]);
      for (final label in ['여행에 담기', '지도에서 보기', '이름 고치기', '인스타에서 열기', '저장 삭제']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('P3 이름 고치기: 웹 문구 · [저장] 기다림 → PATCH → 닫힘 + 토스트 + light', (tester) async {
      final app = await _app(tester);
      final s = _saves(app).first;
      unawaited(renamePlace(app.branchContext(0), s));
      await settle(tester);
      expect(find.text('어떤 장소인가요?'), findsOneWidget);
      expect(find.text('가게 이름과 지점을 적어 주세요.'), findsOneWidget);
      expect(find.text('이름을 바꾸면 위치를 다시 찾아요. 못 찾으면 지도에서 빠질 수 있어요.'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '규카츠 모토무라 신주쿠점');
      await tester.pump();
      final rec = recordHaptics(tester);
      await tester.tap(find.text('저장'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(app.api.calls.where((c) => c.method == 'PATCH').length, 1);
      expect(find.text('어떤 장소인가요?'), findsNothing);
      expect(ToastController.instance.currentText, '‘규카츠 모토무라 신주쿠점’ 이름으로 다시 찾아볼게요');
      expect(rec, [Haptic.light]);
      await tester.pump(const Duration(seconds: 13));
    });

    testWidgets('P4 여행에서 빼기: 웹 문구 · [빼기] 기다림 → onConfirm → 닫힘 + 여행에서 뺐어요 + light', (tester) async {
      final app = await _app(tester);
      var called = 0;
      final rec = recordHaptics(tester);
      final done = confirmRemovePlace(app.branchContext(0), onConfirm: () async => called++);
      await settle(tester);
      expect(find.text('여행에서 뺄까요?'), findsOneWidget);
      expect(find.text('모든 멤버의 투표도 함께 사라져요.'), findsOneWidget);
      await tester.tap(find.text('빼기'));
      await settle(tester);
      expect(await done, isTrue);
      expect(called, 1);
      expect(ToastController.instance.currentText, '여행에서 뺐어요');
      expect(rec, [Haptic.light]);
    });
  });
}
