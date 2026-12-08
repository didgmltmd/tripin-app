// 갤러리 구획 골든(부품 골든): 갤러리의 구획을 하나씩 라이트·다크로 찍는다(구획 높이를 재서 그 높이로).
// 가짜 사진(SessionImage.debugFetch)·가짜 타일(PaperTileProvider.debugFetch)로 네트워크 없이.
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/dev/gallery_screen.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/reel/session_image.dart';
import 'package:tripin/ui/widgets/rows.dart';

import '../support/golden.dart';
import '../support/samples.dart';

Future<void> _settleAsync(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    SessionImage.debugFetch = (url) => fakePhoto(url);
    PaperTileProvider.debugFetch = fakeTile;
  });
  tearDown(() {
    SessionImage.debugFetch = null;
    PaperTileProvider.debugFetch = null;
  });

  for (final s in kGallerySections) {
    for (final dark in [false, true]) {
      final tag = dark ? 'dark' : 'light';
      testWidgets('갤러리 ${s.id} $tag', (tester) async {
        final key = GlobalKey();
        Widget body() => Align(
              alignment: Alignment.topCenter,
              child: Column(
                key: key,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [const SizedBox(height: 8), SectionHeader(s.title), Builder(builder: s.builder), const SizedBox(height: 16)],
              ),
            );
        setPhone(tester, size: const Size(390, 4000), padding: EdgeInsets.zero);
        await tester.pumpWidget(goldenApp(body(), dark: dark));
        await _settleAsync(tester);
        final h = tester.getSize(find.byKey(key)).height;
        setPhone(tester, size: Size(390, h.ceilToDouble()), padding: EdgeInsets.zero);
        await tester.pump();
        await _settleAsync(tester);
        expect(tester.takeException(), isNull);
        await shotGolden(tester, find.byType(MaterialApp), 'gallery_${s.id}_$tag');
      });
    }
  }
}
