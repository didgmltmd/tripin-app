// 앱 아이콘·스플래시(명세 §9.4): 브랜드 PNG가 정한 크기로 있고, 플랫폼 아이콘·실행 화면이 기본 Flutter 그림이 아니라 브랜드 핀이며,
// 생성기 부작용(flutter_launcher_icons의 pbxproj 값 바꿈, flutter_native_splash의 세로 고정 지움)이 남지 않았는지 잰다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _decode(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

Future<Color> _pixel(ui.Image img, int x, int y) async {
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (y * img.width + x) * 4;
  final b = data.buffer.asUint8List(data.offsetInBytes);
  return Color.fromARGB(b[i + 3], b[i], b[i + 1], b[i + 2]);
}

bool _near(Color a, Color b) =>
    ((a.r - b.r).abs() < 0.03) && ((a.g - b.g).abs() < 0.03) && ((a.b - b.b).abs() < 0.03) && ((a.a - b.a).abs() < 0.03);

void main() {
  const accent = Color(0xFFD2401E);
  const paper = Color(0xFFFAF8F4);

  testWidgets('assets/brand PNG 크기와 내용(아이콘 = 종이 바탕 + 주홍 핀, 투명 전경·스플래시)', (tester) async {
    await tester.runAsync(() async {
      final sizes = {
        'icon_1024.png': (1024, 1024),
        'icon_fg_android.png': (1024, 1024),
        'splash_pin.png': (384, 480),
        'splash_pin_dark.png': (384, 480),
        'splash_pin_android12.png': (960, 960),
      };
      for (final e in sizes.entries) {
        final img = await _decode('assets/brand/${e.key}');
        expect((img.width, img.height), e.value, reason: e.key);
      }
      final icon = await _decode('assets/brand/icon_1024.png');
      expect(_near(await _pixel(icon, 4, 4), paper), isTrue);
      expect(_near(await _pixel(icon, 330, 512), accent), isTrue); // 핀 머리 왼쪽(재생 삼각형 밖)
      final fg = await _decode('assets/brand/icon_fg_android.png');
      expect((await _pixel(fg, 4, 4)).a, 0);
    });
  });

  testWidgets('플랫폼 아이콘·실행 화면이 브랜드 그림(기본 Flutter 아이콘이 남지 않음)', (tester) async {
    await tester.runAsync(() async {
      final ios = await _decode('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png');
      expect(_near(await _pixel(ios, 4, 4), paper), isTrue);
      expect(_near(await _pixel(ios, 330, 512), accent), isTrue);
      for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        final p = 'android/app/src/main/res/mipmap-$d/ic_launcher.png';
        final img = await _decode(p);
        expect(_near(await _pixel(img, 1, 1), paper), isTrue, reason: p);
      }
      final launch = await _decode('ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png');
      expect((launch.width, launch.height), (288, 360)); // 96×120 @3x = S1 첫 프레임 BrandPin(size: 96)
    });
    expect(File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync(), contains('ic_launcher_foreground'));
    expect(File('android/app/src/main/res/values/colors.xml').readAsStringSync(), contains('#FAF8F4'));
    expect(File('ios/Runner/Base.lproj/LaunchScreen.storyboard').readAsStringSync(), contains('LaunchImage'));
  });

  test('생성기 부작용이 없다: pbxproj 값 · 매니페스트 세로 고정', () {
    final pbx = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(pbx, isNot(contains('ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = AppIcon')));
    expect(RegExp('ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;').allMatches(pbx).length, 3);
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:screenOrientation="portrait"'));
    // 실행 화면 색(라이트·다크)
    final light = File('android/app/src/main/res/values-v31/styles.xml').readAsStringSync();
    expect(light, contains('#FAF8F4'));
    final dark = File('android/app/src/main/res/values-night-v31/styles.xml').readAsStringSync();
    expect(dark, contains('#17171C'));
  });

  test('pubspec: 아이콘·스플래시 설정 블록(§9.4)', () {
    final p = File('pubspec.yaml').readAsStringSync();
    expect(p, contains('image_path: assets/brand/icon_1024.png'));
    expect(p, contains('adaptive_icon_foreground: assets/brand/icon_fg_android.png'));
    expect(p, contains('image_dark: assets/brand/splash_pin_dark.png'));
    expect(p, contains('image: assets/brand/splash_pin_android12.png'));
  });

}
