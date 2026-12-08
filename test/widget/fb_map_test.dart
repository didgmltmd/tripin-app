// 지도 위젯 시험(명세 §6.3): 핀 두 번 누름 → 확대 불변 + onPinTap 두 번(핀 누름 판정 층) / 핀 밖 두 번 누름은 확대 /
// 불러오는 중·실패(3장 연속)·핀 0개 상태 / hold·drop / pinPoint / StaticMap / PinBitmaps 캐시.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/map/pin_bitmaps.dart';
import 'package:tripin/ui/map/static_map.dart';

import '../support/golden.dart';
import '../support/samples.dart';

const _pts = [
  MapPoint(id: 1, lat: 35.6595, lng: 139.7005, kind: PinKind.reel, category: PlaceCategory.restaurant),
  MapPoint(id: 2, lat: 35.7148, lng: 139.7967, kind: PinKind.reel, category: PlaceCategory.sight),
];

Future<void> _loadTiles(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    PaperTileProvider.debugFetch = fakeTile;
    // 앞 시험이 받아 둔 타일이 캐시에 남지 않게(시험마다 처음부터)
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });
  tearDown(() => PaperTileProvider.debugFetch = null);

  testWidgets('핀을 200ms 간격으로 두 번 누름 → 확대 불변 + onPinTap 두 번, 핀 밖 두 번 누름은 확대', (tester) async {
    setPhone(tester);
    final ctl = PaperMapController();
    final taps = <int>[];
    await tester.pumpWidget(goldenApp(SizedBox(height: 600, child: PaperMap(points: _pts, controller: ctl, onPinTap: taps.add))));
    await _loadTiles(tester);
    final z0 = ctl.zoom!;
    final tip = ctl.pinPoint(1)!;
    final head = tip + pinHeadFromTip(PinKind.reel, 40);
    await tester.tapAt(head);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(head);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(taps, [1, 1]);
    expect(ctl.zoom, z0);
    // 핀 밖(빈 지도)은 flutter_map 두 번 눌러 확대
    await tester.tapAt(const Offset(30, 400));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(const Offset(30, 400));
    await tester.pumpAndSettle();
    expect(ctl.zoom! > z0, isTrue);
  });

  testWidgets('hold면 그리지도 누르지도 않음, drop이면 다시(떨어짐 연출), select·highlight·focus·fit', (tester) async {
    setPhone(tester);
    final ctl = PaperMapController();
    final taps = <int>[];
    await tester.pumpWidget(goldenApp(SizedBox(height: 600, child: PaperMap(points: _pts, controller: ctl, onPinTap: taps.add))));
    await _loadTiles(tester);
    ctl.hold(1);
    await tester.pump();
    final head = ctl.pinPoint(1)! + pinHeadFromTip(PinKind.reel, 40);
    await tester.tapAt(head);
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, isEmpty);
    ctl.drop(1);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    await tester.tapAt(head);
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, [1]);
    ctl.select(2);
    ctl.highlight(1);
    ctl.focus(2);
    await tester.pumpAndSettle();
    expect(ctl.zoom, 15);
    ctl.fit();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('불러오는 중(첫 타일 전) / 첫 묶음 실패면 실패 상자 + 다시 시도 → 받음', (tester) async {
    final sem = tester.ensureSemantics();
    setPhone(tester);
    final never = Completer<Uint8List>();
    PaperTileProvider.debugFetch = (url) => never.future;
    await tester.pumpWidget(goldenApp(const SizedBox(height: 300, child: PaperMap(points: _pts))));
    await tester.pump();
    expect(find.bySemanticsLabel('지도를 불러오는 중'), findsOneWidget);
    PaperTileProvider.debugFetch = (url) async => throw StateError('없음');
    // 앞 지도의 '받는 중' 타일이 캐시에 남아 있으면 그 결과를 기다리므로 비운다
    await tester.pumpWidget(const SizedBox());
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await tester.pumpWidget(goldenApp(const SizedBox(height: 300, child: PaperMap(key: Key('b'), points: _pts))));
    await _loadTiles(tester);
    expect(find.text('지도를 불러오지 못했어요'), findsOneWidget);
    PaperTileProvider.debugFetch = fakeTile;
    await tester.tap(find.text('다시 시도'));
    await _loadTiles(tester);
    expect(find.text('지도를 불러오지 못했어요'), findsNothing);
    expect(find.bySemanticsLabel('지도를 불러오는 중'), findsNothing);
    sem.dispose();
  });

  testWidgets('핀 0개 — 일본 본섬 + 가운데 카드', (tester) async {
    setPhone(tester);
    final ctl = PaperMapController();
    await tester.pumpWidget(goldenApp(SizedBox(height: 400, child: PaperMap(points: const [], controller: ctl, emptyLabel: '장소를 찾으면 여기에 핀이 꽂혀요'))));
    await _loadTiles(tester);
    expect(find.text('장소를 찾으면 여기에 핀이 꽂혀요'), findsOneWidget);
    expect(ctl.zoom, kJapanZoom);
    expect(find.text('© OpenStreetMap'), findsOneWidget);
  });

  testWidgets('StaticMap — 높이 고정, 상자 전체가 누름, 이름', (tester) async {
    setPhone(tester);
    var taps = 0;
    await tester.pumpWidget(goldenApp(Column(children: [
      StaticMap(points: _pts, height: 160, onTap: () => taps++, semanticsLabel: '위치 지도'),
    ])));
    await _loadTiles(tester);
    expect(tester.getSize(find.byType(StaticMap)).height, 160);
    await tester.tap(find.byType(StaticMap));
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, 1);
  });

  test('PinBitmaps — 같은 키는 같은 그림(캐시), 고름·다크는 다른 그림, reelPoint는 좌표 없으면 null', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final b = PinBitmaps();
    const p = MapPoint(id: 1, lat: 1, lng: 2, kind: PinKind.number, num: 3);
    final a1 = b.imageFor(p, dpr: 2, dark: false);
    final a2 = b.imageFor(p, dpr: 2, dark: false);
    expect(identical(a1, a2), isTrue);
    expect(identical(b.imageFor(p, dpr: 2, dark: true), a1), isFalse);
    expect(identical(b.imageFor(p, dpr: 2, dark: false, selected: true), a1), isFalse);
    expect(a1.width, greaterThan(28 * 2));
    b.dispose();
    final saves = fixtureSaves();
    expect(reelPoint(saves.first), isNotNull);
    expect(reelPoint(saves.last), isNull);
    expect(Uint8List(0), isEmpty);
  });
}
