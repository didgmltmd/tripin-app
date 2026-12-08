// 토큰·도우미(명세 §3·§6.2): 타일 요청 머리 ASCII, 색 행렬 20칸, 움직임 상수, 루트 경로 글자, 낱말 이음, 새로 들어온 키.
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/config/user_agent.dart';
import 'package:tripin/ui/graphics/route_line.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/motion/arrivals.dart';
import 'package:tripin/ui/motion/motion.dart';
import 'package:tripin/ui/theme/tokens.dart';
import 'package:tripin/ui/theme/tripin_colors.dart';
import 'package:tripin/ui/theme/tripin_text.dart';

void main() {
  test('타일 공급자 — 모든 요청 머리 값이 ASCII, User-Agent가 TripinApp', () {
    for (final dark in [false, true]) {
      for (final mini in [false, true]) {
        final p = PaperTileProvider(dark: dark, mini: mini);
        expect(p.headers['User-Agent'], startsWith('TripinApp/'));
        expect(p.headers.values.every(isAsciiHeaderValue), isTrue);
        expect(tileMatrix(dark: dark, mini: mini).length, 20);
      }
    }
  });

  test('움직임 토큰 — 웹 DUR_MS·STAGGER와 같은 값', () {
    expect([Dur.fast, Dur.exit, Dur.base, Dur.pop, Dur.slow, Dur.flash, Dur.draw, Dur.scene, Dur.scan, Dur.wait].map((d) => d.inMilliseconds),
        [150, 200, 250, 350, 450, 600, 700, 1200, 1600, 1800]);
    expect(Stagger.of(3), const Duration(milliseconds: 180));
    expect(Stagger.of(20), const Duration(milliseconds: 480));
    expect(Stagger.of(9, step: Stagger.item, max: Stagger.maxItem), const Duration(milliseconds: 200));
    // 스프링은 1.2초 안에 멈춘다(장면 예산)
    for (final s in [Springs.enter, Springs.pop, Springs.soft, Springs.page]) {
      expect(springSettle(s).inMilliseconds, lessThan(1200));
    }
  });

  test('글자 단계 — 크기/줄 높이/굵기(§3.3)', () {
    final t = TripinText.base;
    expect([t.hero.fontSize, t.hero.fontSize! * t.hero.height!, t.hero.fontWeight], [34, 40, FontWeight.w800]);
    expect(t.code.letterSpacing, closeTo(1.68, 0.001));
    expect([t.micro.fontSize, t.micro.fontSize! * t.micro.height!], [12, 16]);
    expect(t.body2Strong.fontWeight, FontWeight.w600);
  });

  test('색 토큰 — 라이트·다크 핵심 값(§3.1)', () {
    expect(TripinColors.light.bg, const Color(0xFFFAF8F4));
    expect(TripinColors.dark.bg, const Color(0xFF17171C));
    expect(TripinColors.light.accent, const Color(0xFFD2401E));
    expect(TripinColors.dark.accent, const Color(0xFFFF7A50));
    expect(TripinColors.light.shadow1.length, 2);
    expect(TripinColors.dark.shadow1, isEmpty);
    expect(TripinColors.dark.outline, isNotNull);
    expect(T.contentBottom, isNotNull);
    expect(kBackEdge, 20);
  });

  test('루트 경로 글자 — 웹 routePath와 같은 꼴(두 점 호 · 꺾은선 · 3차)', () {
    expect(routePathData(const [Offset(0, 0), Offset(100, 0)], curve: 0), 'M0 0L100 0');
    expect(routePathData(const [Offset(0, 0), Offset(100, 0)], curve: 1), 'M0 0Q50 -35 100 0');
    expect(routePathData(const [Offset(46, 98), Offset(92, 58), Offset(146, 86)], curve: 0.6),
        'M46 98C50.6 94 82 59.2 92 58C102 56.8 140.6 83.2 146 86');
  });

  test('keepAll — 낱말 안에만 단어 이음을 넣는다', () {
    final s = TripinText.keepAll('시부야 규카츠 원탑');
    expect(s.replaceAll('\u2060', ''), '시부야 규카츠 원탑');
    expect(s.split(' ').length, 3);
    expect(s.contains('\u2060 '), isFalse);
  });

  test('Arrivals — 처음 키는 새것이 아니고, 나중에 온 키만 hold 동안 새것', () {
    fakeAsync((fa) {
      final a = Arrivals<int>();
      expect(a.update([1, 2, 3]), isEmpty);
      expect(a.update([4, 1, 2, 3]), {4});
      expect(a.isFresh(4), isTrue);
      fa.elapse(Dur.scene);
      expect(a.isFresh(4), isFalse);
      a.dispose();
    });
    final w = ChangeWatch<int>();
    expect(w.changed(3), isFalse);
    expect(w.changed(3), isFalse);
    expect(w.changed(4), isTrue);
  });
}
