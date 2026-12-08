// W2 서명 동작 시간축·움직임 줄이기 시험(명세 §8.2 SM2·SM3·SM6·SM7, §8.3 상한, §8.6).
// 지정 ms에서 값(화면 바뀜 시각·비행 수·핀 숨김)을 잰다. 움직임 줄이기면 비행 0·바로 끝 모습.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/places/places_screen.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/fly_pin.dart' show PinHolds;
import 'package:tripin/ui/map/paper_tile_provider.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/samples.dart';

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void _reduce(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Map<String, Object?> _place(Map<String, Object?> j, Map<String, Object?> place) =>
    {...j, 'place': {...(j['place']! as Map).cast<String, Object?>(), ...place}};

void main() {
  setUp(() => PaperTileProvider.debugFetch = fakeTile);
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    PinHolds.instance.value = const {};
  });

  testWidgets('SM2: 0~250ms 접힘(몰입 보기 그대로) → 250ms에 지도 보기로 + 그 핀 숨김 → 800ms 안에 꽂힘(숨김 풀림)', (tester) async {
    final app = await pumpApp(tester, location: '/places?view=list');
    await settle(tester);
    final ids = [for (final s in app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.where((s) => s.place.status == PlaceStatus.found)) s.id];
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: ids), initialIndex: 1));
    await settle(tester);
    final id = ids[1];
    await tester.tap(find.bySemanticsLabel('지도에서 보기').last);
    await _frames(tester, 160);
    expect(find.byType(ViewerScreen), findsOneWidget, reason: '250ms 전에는 몰입 보기 위에서 접힘');
    expect(PinHolds.instance.isHeld(id), isTrue);
    await _frames(tester, 160);
    expect(find.byType(ViewerScreen), findsNothing, reason: '250ms에 화면이 지도로');
    expect(app.location, contains('view=map'));
    await _frames(tester, 560);
    expect(FlightHost.current!.activeCount, 0, reason: '전체 800ms 상한');
    expect(PinHolds.instance.isHeld(id), isFalse, reason: '그 핀이 꽂힘');
    await settle(tester);
  });

  testWidgets('SM2 움직임 줄이기: 비행 없이 지도로 바로', (tester) async {
    _reduce(tester);
    final app = await pumpApp(tester, location: '/places?view=list');
    await settle(tester);
    final s = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.first;
    unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [s.id]), initialIndex: 0));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('지도에서 보기').last);
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    await settle(tester);
    expect(find.byType(ViewerScreen), findsNothing);
    expect(app.location, contains('view=map'));
  });

  testWidgets('SM6 시간축: 0ms 진짜 카드가 그대로 보임 · 20ms 간격 비행 · 600ms에 모두 착지 · 움직임 줄이기는 비행 0', (tester) async {
    await pumpApp(tester, location: '/places?view=list');
    await settle(tester);
    await tester.tap(find.text('지도'));
    await tester.pump();
    final host = FlightHost.current!;
    // 처음 지도는 한 프레임 기다려 pinPoint를 잡고 날린다
    await _frames(tester, 48);
    final started = host.activeCount;
    expect(started, inInclusiveRange(1, 8));
    await _frames(tester, 600);
    expect(host.activeCount, 0);
    expect(PinHolds.instance.value, isEmpty);
  });

  testWidgets('SM6 움직임 줄이기: 150ms 크로스페이드, 비행 0', (tester) async {
    _reduce(tester);
    final app = await pumpApp(tester, location: '/places?view=list');
    await settle(tester);
    await tester.tap(find.text('지도'));
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    await tester.pump(const Duration(milliseconds: 150));
    expect(app.location, contains('view=map'));
    expect(FlightHost.current!.activeCount, 0);
    // (지도 타일을 받는 동안 PaperMap의 기다림 점은 움직임 줄이기에서도 깜빡임으로 남는다 — F 부품)
  });

  testWidgets('SM7 보류: 목록 보기에서 찾는 중 → 찾음이 된 핀은 숨겨 두었다가 SM6 끝(600ms) 뒤 떨어짐', (tester) async {
    final api = FakeApi.fromFixtures();
    final idx = api.serverSaves.indexWhere((j) => j['id'] == 6);
    final orig = api.serverSaves[idx];
    api.serverSaves[idx] = _place(orig, {'status': 'analyzing', 'lat': null, 'lng': null});
    await pumpApp(tester, api: api, location: '/places?view=list');
    await settle(tester);
    api.serverSaves[idx] = orig; // 폴링으로 찾음
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester);
    await tester.tap(find.text('지도'));
    await tester.pump();
    await _frames(tester, 300);
    expect(PinHolds.instance.isHeld(6), isTrue, reason: 'SM6 동안 보류 핀은 숨김');
    await _frames(tester, 420);
    expect(PinHolds.instance.isHeld(6), isFalse, reason: 'SM6 끝에 떨어짐');
    await settle(tester);
    expect(find.byType(PlacesScreen), findsOneWidget);
  });

  testWidgets('SM3 움직임 줄이기: 핀 없이 시트만(비행 0)', (tester) async {
    _reduce(tester);
    final app = await pumpApp(tester, api: FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json'), location: '/places?view=list');
    await settle(tester);
    final s = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.firstWhere((x) => x.id == 9);
    unawaited(startAddToTrip(app.branchContext(0), s, fromPoint: const Offset(200, 400), doubleTap: true));
    await tester.pump();
    expect(FlightHost.current!.activeCount, 0);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect(find.text('어느 여행에 담을까요?'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
