// 지도 골든(가짜 타일 — 색 행렬·핀 층·루트·저작권 표기·상태 상자). 라이트·다크.
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/map/paper_map.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/map/static_map.dart';

import '../support/golden.dart';
import '../support/samples.dart';

List<MapPoint> _points() => [for (final s in fixtureSaves()) ?reelPoint(s)];

const _route = [LatLngLite(35.6595, 139.7005), LatLngLite(35.6702, 139.7027), LatLngLite(35.7148, 139.7967)];

Widget _sheet() => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 360, child: PaperMap(points: _points(), onPinTap: (_) {}, emptyLabel: '장소를 찾으면 여기에 핀이 꽂혀요')),
          const SizedBox(height: 12),
          const StaticMap(
            points: [
              MapPoint(id: 1, lat: 35.6595, lng: 139.7005, kind: PinKind.number, num: 1),
              MapPoint(id: 2, lat: 35.6702, lng: 139.7027, kind: PinKind.number, num: 2),
              MapPoint(id: 3, lat: 35.7148, lng: 139.7967, kind: PinKind.stay),
            ],
            route: _route,
            height: 160,
            semanticsLabel: '하루 지도',
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 200, child: PaperMap(points: [], emptyLabel: '장소를 찾으면 여기에 핀이 꽂혀요')),
        ],
      ),
    );

void main() {
  setUp(() => PaperTileProvider.debugFetch = fakeTile);
  tearDown(() => PaperTileProvider.debugFetch = null);
  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('지도 $tag', (tester) async {
      setPhone(tester, size: const Size(390, 820));
      await tester.pumpWidget(goldenApp(_sheet(), dark: dark));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(tester.takeException(), isNull);
      await shotGolden(tester, find.byType(MaterialApp), 'map_$tag');
    });
  }
}
