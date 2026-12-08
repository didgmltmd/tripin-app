// 도시 그림 9종 × 5변형 골든(라이트·다크). 웹 덤프 SVG와 견주어 보는 검토 자료.
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/graphics/city/city_art.dart';
import 'package:tripin/util/format.dart';

import '../support/golden.dart';

Widget _sheet() => SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final k in CityKey.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      SizedBox(width: 180, height: 79, child: CityArt(cityKey: k)),
                      const SizedBox(width: 6),
                      SizedBox(width: 79, height: 79, child: CityArt(cityKey: k, variant: CityVariant.square)),
                      const SizedBox(width: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(width: 56, height: 56, child: CityArt(cityKey: k, variant: CityVariant.badge)),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      SizedBox(width: 180, height: 52, child: CityArt(cityKey: k, variant: CityVariant.wide)),
                      const SizedBox(width: 6),
                      SizedBox(width: 180, height: 33, child: CityArt(cityKey: k, variant: CityVariant.strip)),
                    ]),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

void main() {
  for (final dark in [false, true]) {
    testWidgets('도시 그림 9×5 ${dark ? '다크' : '라이트'}', (tester) async {
      setPhone(tester, size: const Size(390, 1330));
      await tester.pumpWidget(goldenApp(_sheet(), dark: dark));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await shotGolden(tester, find.byType(MaterialApp), 'city_art_${dark ? 'dark' : 'light'}');
    });
  }
}
