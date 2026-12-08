// 지도 손동작 재발 방지(로드맵 2026-12-08 2절 #1~#3, 1단계 지도): PaperMap 하나로 잰다.
// - 핀 위에서 시작한 끌기가 지도를 움직임(판정 층이 포인터를 독점하지 않음) · 한 손가락이 핀 위인 핀치도 확대
// - 핀치는 손가락 중심(그 아래 좌표가 그대로) · 놓으면 관성으로 더 감 · 관성·앱 애니메이션은 손가락이 닿으면 멈춤
// - 묶음 그림과 누름 판정이 같은 계산(묶음 원 누름 = 확대, 묶인 핀의 원래 자리는 지도 것)
// - 빈 곳 한 번 누름 = onMapTap(핀 누름·두 번 누름은 아님) · [전체 보기] · '© OpenStreetMap' 누름 = 저작권 안내
// - 타일: 일부 실패는 지도를 덮지 않고 알약 → [다시 시도] / 첫 묶음이 모두 실패할 때만 실패 상자 / 화면 밖으로 나간 받기는 끊음
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show InteractiveFlag, MapCamera, TileCoordinates, TileLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/copy.dart' show kMapPartialFailText, kOsmAttribution, kOsmCopyrightUrl;
import 'package:tripin/data/models/models.dart';
import 'package:tripin/platform/launcher.dart' show debugOpenExternal;
import 'package:url_launcher/url_launcher.dart' show LaunchMode;
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/map/map_float.dart';
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/map/pin_hit_layer.dart';
import 'package:tripin/ui/map/pin_layer.dart';
import 'package:tripin/ui/map/pin_placement.dart';
import 'package:tripin/ui/widgets/skeleton.dart' show WaitDots;

import '../support/golden.dart';
import '../support/samples.dart';

const _pts = [
  MapPoint(id: 1, lat: 35.6595, lng: 139.7005, kind: PinKind.reel, category: PlaceCategory.restaurant),
  MapPoint(id: 2, lat: 35.7148, lng: 139.7967, kind: PinKind.reel, category: PlaceCategory.sight),
];

/// 가짜 타일 받기·해독은 진짜 비동기라 조금씩 돌린다. untilLoaded면 '불러오는 중' 상자가 걷힐 때까지(바쁜 PC에서도 약 10초까지).
/// (상자가 덮여 있으면 손동작이 지도에 닿지 않는다 — 시험이 PC 부하에 흔들리지 않게)
Future<void> _loadTiles(WidgetTester tester, {bool untilLoaded = true}) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
    if (i >= 3 && (!untilLoaded || find.byType(WaitDots).evaluate().isEmpty)) break;
  }
}

/// 조건이 맞을 때까지 진짜 비동기를 조금씩 돌림(최대 약 10초)
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 40 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

MapCamera _cam(WidgetTester tester) => MapCamera.of(tester.element(find.byType(PinLayer)));

Widget _app(PaperMapController ctl, {List<MapPoint> points = _pts, List<int>? taps, VoidCallback? onMapTap, bool reduceMotion = false, double? initialZoom}) =>
    goldenApp(
      SizedBox(
        height: 600,
        child: PaperMap(points: points, controller: ctl, onPinTap: taps?.add ?? (_) {}, onMapTap: onMapTap, initialZoom: initialZoom),
      ),
      reduceMotion: reduceMotion,
    );

Future<PaperMapController> _pump(WidgetTester tester, {List<MapPoint> points = _pts, List<int>? taps, VoidCallback? onMapTap, double? initialZoom}) async {
  setPhone(tester);
  final ctl = PaperMapController();
  await tester.pumpWidget(_app(ctl, points: points, taps: taps, onMapTap: onMapTap, initialZoom: initialZoom));
  await _loadTiles(tester);
  return ctl;
}

/// 튕겨 관성이 생긴 뒤 손가락을 대고 가만히 있으면 지도가 그 자리에 멈춰 있는지
Future<void> _expectFlingStopsOnTouch(WidgetTester tester, PaperMapController ctl) async {
  final start = _blank(tester);
  final c0 = ctl.center!;
  await tester.flingFrom(start, const Offset(-160, 0), 1600);
  await tester.pump();
  final c1 = ctl.center!;
  expect(c1.longitude, greaterThan(c0.longitude), reason: '끄는 동안 움직임');
  await tester.pump(const Duration(milliseconds: 80));
  final c2 = ctl.center!;
  expect(c2.longitude, greaterThan(c1.longitude + 1e-5), reason: '손을 뗀 뒤에도 같은 방향으로 더 감(관성)');
  final g = await tester.startGesture(_blank(tester), pointer: 21);
  await tester.pump(const Duration(milliseconds: 16));
  final held = ctl.center!;
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(ctl.center!.longitude, closeTo(held.longitude, 1e-9), reason: '손가락이 닿은 채면 더 흐르지 않음');
  await g.up();
  await tester.pumpAndSettle();
}

Offset _head(PaperMapController ctl, int id) => ctl.pinPoint(id)! + pinHeadFromTip(PinKind.reel, 40);

double _opacityOf(WidgetTester tester, Finder f) =>
    tester.widget<AnimatedOpacity>(find.ancestor(of: f, matching: find.byType(AnimatedOpacity)).first).opacity;

/// 핀(머리 반경 22)과 넉넉히 떨어진 빈 지도 자리
Offset _blank(WidgetTester tester) {
  final layer = tester.widget<PinHitLayer>(find.byType(PinHitLayer));
  final size = tester.getSize(find.byType(PinHitLayer));
  final cam = _cam(tester);
  for (var y = 120.0; y < 520; y += 37) {
    for (var x = 60.0; x < 340; x += 41) {
      final p = Offset(x, y);
      if (layer.markAt(p, size) == null && layer.points.every((q) => (cam.latLngToScreenOffset(q.latLng) - p).distance > 70)) return p;
    }
  }
  fail('빈 자리를 못 찾음');
}

void main() {
  setUp(() {
    PaperTileProvider.debugFetch = fakeTile;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });
  tearDown(() => PaperTileProvider.debugFetch = null);

  test('손동작 플래그: 끌기·관성·두 손가락 이동·핀치·두 번 눌러 확대(회전 없음)', () {
    expect(InteractiveFlag.hasDrag(kPaperMapFlags), isTrue);
    expect(InteractiveFlag.hasFlingAnimation(kPaperMapFlags), isTrue);
    expect(InteractiveFlag.hasPinchMove(kPaperMapFlags), isTrue);
    expect(InteractiveFlag.hasPinchZoom(kPaperMapFlags), isTrue);
    expect(InteractiveFlag.hasDoubleTapZoom(kPaperMapFlags), isTrue);
    expect(InteractiveFlag.hasDoubleTapDragZoom(kPaperMapFlags), isTrue);
    expect(InteractiveFlag.hasRotate(kPaperMapFlags), isFalse);
  });

  testWidgets('핀 위에서 시작한 끌기가 지도를 움직임(핀 누름은 아님)', (tester) async {
    final taps = <int>[];
    final ctl = await _pump(tester, taps: taps);
    final tip0 = ctl.pinPoint(1)!;
    await tester.dragFrom(_head(ctl, 1), const Offset(-140, -60));
    await tester.pumpAndSettle();
    final tip1 = ctl.pinPoint(1)!;
    expect(tip1.dx, lessThanOrEqualTo(tip0.dx - 100), reason: '핀이 손가락을 따라 왼쪽으로');
    expect(tip1.dy, lessThanOrEqualTo(tip0.dy - 30), reason: '위로');
    expect(taps, isEmpty);
  });

  testWidgets('핀치는 손가락 중심: 한 손가락이 핀 위여도 확대되고, 두 손가락 가운데 좌표가 그대로', (tester) async {
    final taps = <int>[];
    final ctl = await _pump(tester, taps: taps);
    final z0 = ctl.zoom!;
    final a = _head(ctl, 1);
    final b = a + const Offset(130, 70);
    final focal = Offset.lerp(a, b, 0.5)!;
    final under = _cam(tester).screenOffsetToLatLng(focal);
    final g1 = await tester.startGesture(a, pointer: 11);
    final g2 = await tester.startGesture(b, pointer: 12);
    for (var i = 0; i < 10; i++) {
      await g1.moveBy(const Offset(-6, -3));
      await g2.moveBy(const Offset(6, 3));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 100));
    await g1.up();
    await g2.up();
    await tester.pumpAndSettle();
    expect(ctl.zoom! - z0, greaterThan(0.3), reason: '확대됨');
    final after = _cam(tester).latLngToScreenOffset(under);
    // 화면 가운데 기준 확대였다면 이 자리는 수십 pt 밀린다. 시험 손가락은 한 번에 하나씩 움직여 가운데가 몇 pt 흔들리므로 6 안.
    expect((after - focal).distance, lessThan(6), reason: '손가락 가운데 아래 좌표가 그대로(화면 가운데 기준 아님)');
    expect(taps, isEmpty);
  });

  testWidgets('놓으면 관성으로 더 감 · 관성 중 손가락을 대면 그 자리에서 멈춤', (tester) async {
    final ctl = await _pump(tester);
    await _expectFlingStopsOnTouch(tester, ctl);
  });

  testWidgets('관성 중 손가락: 최대 확대 18에서도 손가락을 대면 멈춤(확대 +ε가 잘려 끊기지 않던 것)', (tester) async {
    final ctl = await _pump(tester, points: const [MapPoint(id: 1, lat: 35.6595, lng: 139.7005, kind: PinKind.reel)], initialZoom: 18);
    expect(ctl.zoom, 18);
    await _expectFlingStopsOnTouch(tester, ctl);
    expect(ctl.zoom, closeTo(18, 1e-6), reason: '끊는 이동은 확대를 바꾸지 않음');
  });

  testWidgets('앱이 돌리던 카메라 애니메이션(focus)은 손가락이 닿으면 멈춤', (tester) async {
    final ctl = await _pump(tester);
    ctl.focus(2);
    await tester.pump(const Duration(milliseconds: 60));
    final g = await tester.startGesture(_blank(tester), pointer: 31);
    await tester.pump(const Duration(milliseconds: 16));
    final held = (ctl.center!, ctl.zoom!);
    await tester.pump(const Duration(milliseconds: 400));
    expect(ctl.center, held.$1);
    expect(ctl.zoom, held.$2);
    expect(ctl.zoom, isNot(15), reason: '애니메이션이 끝까지 가지 않음');
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('빈 곳 한 번 누름 = onMapTap(두 번 누름은 확대만), 핀 누름은 onPinTap만', (tester) async {
    final taps = <int>[];
    var blank = 0;
    final ctl = await _pump(tester, taps: taps, onMapTap: () => blank++);
    final p = _blank(tester);
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 400));
    expect(blank, 1);
    await tester.tapAt(_head(ctl, 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, [1]);
    expect(blank, 1, reason: '핀 누름은 빈 곳 누름이 아님');
    final z0 = ctl.zoom!;
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(p);
    await tester.pumpAndSettle();
    expect(ctl.zoom! > z0, isTrue);
    expect(blank, 1, reason: '두 번 누름은 선택을 풀지 않음');
  });

  testWidgets('[전체 보기]: 처음엔 숨김 → 지도를 옮기면 보임 → 누르면 모든 핀이 들어오고 다시 숨김', (tester) async {
    final ctl = await _pump(tester);
    final c0 = ctl.center!, z0 = ctl.zoom!;
    final btn = find.byKey(kMapFitAllKey);
    expect(_opacityOf(tester, btn), 0);
    await tester.dragFrom(_blank(tester), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, btn), 1);
    expect(tester.getSize(btn).height, 44, reason: '누름 자리 44(보이는 알약 36)');
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(ctl.center!.latitude, closeTo(c0.latitude, 1e-6));
    expect(ctl.center!.longitude, closeTo(c0.longitude, 1e-6));
    expect(ctl.zoom, closeTo(z0, 1e-6));
    expect(_opacityOf(tester, btn), 0);
  });

  testWidgets('묶음: 그림과 판정이 같은 계산 — 묶음 원 누름은 확대, 묶인 핀의 원래 자리는 지도 것', (tester) async {
    final grid = [
      for (var r = 0; r < 5; r++)
        for (var k = 0; k < 9; k++)
          MapPoint(id: 100 + r * 9 + k, lat: 34.6 + r * 0.3, lng: 135.4 + k * 0.55, kind: PinKind.reel, category: PlaceCategory.sight),
    ];
    final taps = <int>[];
    final ctl = await _pump(tester, points: grid, taps: taps);
    expect(ctl.zoom!, lessThanOrEqualTo(kClusterMaxZoom));
    final size = tester.getSize(find.byType(PinHitLayer));
    final cam = _cam(tester);
    final placement = placePins(points: grid, camera: cam, size: size, hidden: (_) => false);
    final clusters = placement.marks.whereType<PinCluster>().toList();
    expect(clusters, isNotEmpty, reason: '45개 · 확대 ≤ 11 → 묶음');
    final layer = tester.widget<PinHitLayer>(find.byType(PinHitLayer));
    // 묶인 핀의 원래 머리 자리 중 어떤 표시(핀·묶음)와도 겹치지 않는 곳 = 예전엔 '보이지 않는 누름 자리'였던 곳
    Offset? ghost;
    for (final c in clusters) {
      for (final m in c.members) {
        final h = cam.latLngToScreenOffset(m.latLng) + pinHeadFromTip(m.kind, m.size);
        if ((Offset.zero & size).deflate(30).contains(h) && placement.marks.every((x) => (x.hitCenter - h).distance > x.hitRadius + 4)) {
          ghost = h;
          break;
        }
      }
      if (ghost != null) break;
    }
    expect(ghost, isNotNull);
    expect(layer.markAt(ghost!, size), isNull);
    await tester.tapAt(ghost);
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, isEmpty, reason: '보이지 않는 핀은 눌리지 않음');
    // 묶음 원 누름 → 그 묶음이 들어오게 확대(핀 누름 아님)
    final target = clusters.firstWhere((c) => (Offset.zero & size).deflate(40).contains(c.center));
    expect(layer.markAt(target.center, size), isA<PinCluster>());
    final z0 = ctl.zoom!;
    await tester.tapAt(target.center);
    await tester.pumpAndSettle();
    expect(ctl.zoom!, greaterThanOrEqualTo(z0 + 1 - 1e-6));
    expect(taps, isEmpty);
  });

  testWidgets("'© OpenStreetMap'을 누르면 저작권 안내(openstreetmap.org/copyright) — 설정 '지도 데이터'와 같은 앱 안 브라우저", (tester) async {
    final opened = <(Uri, LaunchMode)>[];
    debugOpenExternal = (uri, mode) async {
      opened.add((uri, mode));
      return true;
    };
    addTearDown(() => debugOpenExternal = null);
    await _pump(tester);
    await tester.tap(find.text(kOsmAttribution));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened, [(Uri.parse(kOsmCopyrightUrl), LaunchMode.inAppBrowserView)]);
  });

  testWidgets('타일 일부 실패: 지도를 덮지 않고 위 알약(지도는 그대로 끌림) → 누르면 실패한 칸만 다시 받아 알약이 사라짐', (tester) async {
    PaperTileProvider.debugFetch = (url) async {
      if (url.codeUnits.fold<int>(0, (a, b) => a + b) % 3 == 0) throw StateError('시험: 이 칸 실패');
      return fakeTile(url);
    };
    final ctl = await _pump(tester);
    expect(find.text('지도를 불러오지 못했어요'), findsNothing, reason: '일부 실패로 지도 전체를 덮지 않음');
    final pill = find.text('$kMapPartialFailText · 다시 시도', findRichText: true);
    expect(pill, findsOneWidget);
    expect(_opacityOf(tester, pill), 1);
    final c0 = ctl.center!;
    await tester.dragFrom(_blank(tester), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(ctl.center, isNot(c0), reason: '지도는 그대로 끌린다');
    final fetched = <String>[];
    PaperTileProvider.debugFetch = (url) {
      fetched.add(url);
      return fakeTile(url);
    };
    await tester.tap(pill);
    await tester.pump();
    expect(find.byType(WaitDots), findsNothing, reason: '다시 시도 중에도 지도를 덮지 않음(불러오는 중 상자 없음)');
    await _until(tester, () => _opacityOf(tester, pill) == 0);
    expect(_opacityOf(tester, pill), 0);
    expect(fetched, isNotEmpty);
    expect(fetched.every((u) => u.codeUnits.fold<int>(0, (a, b) => a + b) % 3 == 0), isTrue, reason: '받아 둔 칸은 다시 받지 않음(실패한 칸만)');
  });

  testWidgets('첫 묶음이 모두 실패할 때만 지도 전체 실패 상자(받는 칸이 남아 있으면 불러오는 중)', (tester) async {
    final gate = Completer<void>();
    var n = 0;
    PaperTileProvider.debugFetch = (url) async {
      if (n++ > 0) await gate.future;
      throw StateError('시험: 실패');
    };
    final sem = tester.ensureSemantics();
    setPhone(tester);
    await tester.pumpWidget(goldenApp(const SizedBox(height: 300, child: PaperMap(points: _pts))));
    await _loadTiles(tester, untilLoaded: false);
    expect(find.text('지도를 불러오지 못했어요'), findsNothing, reason: '한 칸 실패로 실패 상자를 띄우지 않음(깜빡임 없음)');
    expect(find.bySemanticsLabel('지도를 불러오는 중'), findsOneWidget);
    gate.complete();
    await _until(tester, () => find.text('지도를 불러오지 못했어요').evaluate().isNotEmpty);
    expect(find.text('지도를 불러오지 못했어요'), findsOneWidget);
    sem.dispose();
  });

  testWidgets('화면 밖으로 나간 타일 받기는 끊는다(실패로 세지 않음)', (tester) async {
    PaperTileProvider.debugFetch = (url) => Completer<Uint8List>().future;
    final cancelled0 = PaperTileImage.debugCancelled;
    setPhone(tester);
    final ctl = PaperMapController();
    const tokyo = MapPoint(id: 1, lat: 35.6595, lng: 139.7005, kind: PinKind.reel);
    const osaka = MapPoint(id: 9, lat: 34.6937, lng: 135.5023, kind: PinKind.reel);
    await tester.pumpWidget(_app(ctl, points: const [tokyo], reduceMotion: true, initialZoom: 13));
    await _loadTiles(tester, untilLoaded: false);
    expect(PaperTileImage.debugInFlight, greaterThan(0));
    // 같은 확대로 멀리(오사카) 옮김(줄이기라 바로) → 도쿄 칸은 버려짐
    await tester.pumpWidget(_app(ctl, points: const [tokyo, osaka], reduceMotion: true, initialZoom: 13));
    ctl.focus(9, zoom: 13);
    await _loadTiles(tester, untilLoaded: false);
    expect(PaperTileImage.debugCancelled - cancelled0, greaterThan(0), reason: '버려진 칸의 받기를 끊음');
    expect(find.text('지도를 불러오지 못했어요'), findsNothing, reason: '끊은 받기는 실패가 아님');
  });

  testWidgets('끊은 받기: 기다리는 칸이 없으면 끊고, 늦게 끝나도 오류·실패로 세지 않음', (tester) async {
    final gate = Completer<Uint8List>();
    PaperTileProvider.debugFetch = (url) => gate.future;
    final cancelled0 = PaperTileImage.debugCancelled;
    final health = TileHealth();
    addTearDown(health.dispose);
    final provider = PaperTileProvider(dark: false, mini: false, health: health);
    final gone = Completer<void>();
    final img = provider.getImageWithCancelLoadingSupport(const TileCoordinates(3, 5, 4), TileLayer(urlTemplate: 'https://t.test/{z}/{x}/{y}.png'), gone.future);
    // flutter_map 타일 칸처럼 듣다가 떠난다
    final stream = img.resolve(ImageConfiguration.empty);
    final l = ImageStreamListener((info, _) => info.dispose(), onError: (_, _) {});
    stream.addListener(l);
    stream.removeListener(l);
    gone.complete();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(PaperTileImage.debugCancelled - cancelled0, 1, reason: '기다리는 칸이 없어 끊음');
    gate.complete((await tester.runAsync(() => fakeTile('x')))!);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(health.failed, isFalse);
    expect(health.loaded, isFalse);
  });

  testWidgets('MapFloat: 칩 위는 줄이, 칩 사이 틈은 아래(지도)가 받고, 줄이 굴러가는 중에는 줄이 받아 멈춤', (tester) async {
    setPhone(tester);
    var below = 0, chip = 0;
    final sc = ScrollController();
    addTearDown(sc.dispose);
    await tester.pumpWidget(goldenApp(Stack(
      children: [
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => below++)),
        Positioned(
          left: 0,
          right: 0,
          top: 100,
          height: 52,
          child: MapFloat(
            child: ListView.separated(
              controller: sc,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: 40,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => Center(
                child: GestureDetector(onTap: () => chip++, child: const SizedBox(width: 60, height: 36, child: ColoredBox(color: Color(0xFF888888)))),
              ),
            ),
          ),
        ),
      ],
    )));
    await tester.tapAt(const Offset(50, 126));
    await tester.pump();
    expect((chip, below), (1, 0), reason: '칩 위는 줄');
    await tester.tapAt(const Offset(84, 126));
    await tester.pump();
    expect((chip, below), (1, 1), reason: '칩 사이 틈(8)은 아래로');
    await tester.tapAt(const Offset(50, 104));
    await tester.pump();
    expect((chip, below), (1, 2), reason: '칩 위아래 빈 띠도 아래로');
    // 줄을 튕겨 굴러가는 중에 누르면: 줄이 받아 멈춘다(아래로 새지 않음)
    await tester.fling(find.byType(ListView), const Offset(-300, 0), 2500);
    await tester.pump(const Duration(milliseconds: 30));
    expect(sc.position.activity, isA<BallisticScrollActivity>());
    final g = await tester.startGesture(const Offset(84, 126));
    await tester.pump(const Duration(milliseconds: 16));
    final held = sc.offset;
    await tester.pump(const Duration(milliseconds: 200));
    expect(sc.offset, held, reason: '손가락이 닿으면 줄이 멈춤');
    await g.up();
    await tester.pumpAndSettle();
    expect(below, 2, reason: '굴러가는 줄을 멈춘 손가락은 아래로 새지 않음');
  });

  test('배치 판정: 핀 머리 반경 22 · 고른 핀은 1.15배(머리도 더 위)', () {
    const p = MapPoint(id: 1, lat: 0, lng: 0, kind: PinKind.reel);
    const a = PlacedPin(p, Offset(100, 100));
    const b = PlacedPin(p, Offset(100, 100), raised: true);
    expect(a.hitRadius, kPinHitRadius);
    expect(b.hitRadius, closeTo(kPinHitRadius * kPinRaisedScale, 1e-9));
    expect(b.head.dy, lessThan(a.head.dy));
    const placement = PinPlacement([a]);
    expect(placement.hitAt(a.head), same(a));
    expect(placement.hitAt(a.head + const Offset(30, 0)), isNull);
  });
}
