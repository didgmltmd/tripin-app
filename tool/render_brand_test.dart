// 앱 아이콘·스플래시 PNG 만들기(명세 §9.4) — 화면 캡처가 아니라 자산 생성. 손으로 그리지 않고 F의 BrandPin 그리기(BrandPinPainter)로 그린다.
//   flutter test tool/render_brand_test.dart          → assets/brand/*.png
//   dart run flutter_launcher_icons                    → iOS AppIcon · 안드로이드 mipmap·적응형 아이콘
//   dart run flutter_native_splash:create              → iOS LaunchScreen · 안드로이드 launch_background·12 스플래시
// toImage·toByteData·파일 쓰기는 tester.runAsync 안에서(가짜 비동기 영역에서 부르면 엔진 쪽 Future가 끝나지 않아 멈춤).
//
// | 파일                         | 크기             | 내용 |
// | icon_1024.png                | 1024×1024 불투명 | 종이색 #FAF8F4 바탕 + 가운데 로고 핀(accent #D2401E, 높이 600) |
// | icon_fg_android.png          | 1024×1024 투명   | 로고 핀 높이 440(적응형 아이콘 안전 영역) |
// | splash_pin.png · _dark.png   | 384×480 투명     | 로고 핀(라이트 #D2401E / 다크 #FF7A50) — 화면에는 96×120(@4x)으로 보임 = S1 첫 프레임 BrandPin(size: 96) |
// | splash_pin_android12.png     | 960×960 투명     | 안드로이드 12 실행 화면용(가운데 원 지름 640 안, 핀 높이 440) |
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/brand/logo.dart';
import 'package:tripin/ui/theme/tripin_colors.dart';

const _paper = Color(0xFFFAF8F4);
const _accent = Color(0xFFD2401E);
const _accentDark = Color(0xFFFF7A50);

/// 캔버스 size(px) 가운데에 높이 pinH(px)인 핀. bg가 있으면 바탕을 칠함.
Widget _art({required Size size, required double pinH, required Color fill, required Color glyph, Color? bg}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        width: size.width,
        height: size.height,
        color: bg,
        alignment: Alignment.center,
        child: SizedBox(
          width: pinH / 1.25,
          height: pinH,
          child: CustomPaint(painter: BrandPinPainter(fill: fill, glyph: glyph)),
        ),
      ),
    );

Future<void> _render(WidgetTester tester, String name, Widget art, Size size) async {
  final key = GlobalKey();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(Center(child: RepaintBoundary(key: key, child: art)));
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image img = await boundary.toImage(pixelRatio: 1);
    expect(img.width, size.width.round());
    expect(img.height, size.height.round());
    final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('assets/brand/$name');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
    img.dispose();
  });
}

void main() {
  test('브랜드 색이 테마 토큰과 같다(라이트 accent·종이 / 다크 accent·바탕)', () {
    expect(TripinColors.light.accent, _accent);
    expect(TripinColors.light.bg, _paper);
    expect(TripinColors.dark.accent, _accentDark);
    expect(TripinColors.dark.bg, const Color(0xFF17171C));
  });

  testWidgets('icon_1024.png — 종이색 바탕(불투명) + 핀 600', (tester) async {
    const s = Size(1024, 1024);
    await _render(tester, 'icon_1024.png', _art(size: s, pinH: 600, fill: _accent, glyph: TripinColors.light.onAccent, bg: _paper), s);
  });

  testWidgets('icon_fg_android.png — 투명 + 핀 440', (tester) async {
    const s = Size(1024, 1024);
    await _render(tester, 'icon_fg_android.png', _art(size: s, pinH: 440, fill: _accent, glyph: TripinColors.light.onAccent), s);
  });

  testWidgets('splash_pin.png · splash_pin_dark.png — 384×480(@4x = 96×120)', (tester) async {
    const s = Size(384, 480);
    await _render(tester, 'splash_pin.png', _art(size: s, pinH: 480, fill: _accent, glyph: TripinColors.light.onAccent), s);
    await _render(tester, 'splash_pin_dark.png', _art(size: s, pinH: 480, fill: _accentDark, glyph: TripinColors.dark.onAccent), s);
  });

  testWidgets('splash_pin_android12.png — 960×960 투명, 가운데 원(640) 안 핀 440', (tester) async {
    const s = Size(960, 960);
    await _render(tester, 'splash_pin_android12.png', _art(size: s, pinH: 440, fill: _accent, glyph: TripinColors.light.onAccent), s);
  });
}
