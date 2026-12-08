// W4 시험 도우미: 여행 상세(탭)를 FakeApi로 띄우기 · 타일 없음/가짜 타일 · 글자 배율·움직임 줄이기·보조 기술 켜기.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/reel/session_image.dart';

import 'app_harness.dart';
import 'fake_api.dart';
import 'samples.dart';

/// 위젯 시험: 타일은 즉시 실패(지도는 '불러오지 못했어요' 상자 — 네트워크·해독 없이 바로 멈춤)
void w4NoTiles() {
  setUp(() => PaperTileProvider.debugFetch = (_) async => throw StateError('시험: 타일 없음'));
  tearDown(() => PaperTileProvider.debugFetch = null);
}

/// 골든: 가짜 타일·사진(해독은 runAsync로 기다림)
void w4FakeTiles() {
  setUp(() {
    PaperTileProvider.debugFetch = fakeTile;
    SessionImage.debugFetch = (url) => fakePhoto(url);
  });
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    SessionImage.debugFetch = null;
  });
}

/// 진짜 비동기(타일·사진 해독)를 조금씩 돌리며 그림
Future<void> w4Decode(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// 글자 배율·움직임 줄이기·보조 기술(VoiceOver)을 켬(끝나면 원래대로)
void w4Access(WidgetTester tester, {double? textScale, bool reduceMotion = false, bool accessibleNavigation = false}) {
  if (textScale != null) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  if (reduceMotion || accessibleNavigation) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
      disableAnimations: reduceMotion,
      reduceMotion: reduceMotion,
      accessibleNavigation: accessibleNavigation,
      supportsAnnounce: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
}

/// 여행 상세(/trips/1?tab=…)를 연다. 데이터가 오고 그림이 멈출 때까지.
Future<AppHarness> openTripTab(
  WidgetTester tester,
  String tab, {
  FakeApi? api,
  ThemeMode themeMode = ThemeMode.light,
  Size size = kPhoneSize,
  EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  String query = '',
}) async {
  final app = await pumpApp(tester, api: api, themeMode: themeMode, size: size, padding: padding);
  await app.go('/trips/1?tab=$tab$query');
  await settle(tester);
  return app;
}

const kPhoneSize = Size(390, 844);

/// 지금 떠 있는 시험 바인딩의 오류(없으면 null)를 모두 비움
Object? w4TakeAll(WidgetTester tester) {
  Object? first;
  for (var e = tester.takeException(); e != null; e = tester.takeException()) {
    first ??= e;
  }
  return first;
}

/// 몇 ms 동안 프레임을 16ms씩
Future<void> w4Advance(WidgetTester tester, int ms) async {
  var t = 0;
  while (t < ms) {
    final step = ms - t < 16 ? ms - t : 16;
    await tester.pump(Duration(milliseconds: step));
    t += step;
  }
}

/// unawaited 짧게
void w4Fire(Future<void> f) => unawaited(f);

/// R2 후보를 만든다: 저장 목록에 이 여행에 없는 장소를 더함(같은 도시 2 · 도시 모름 1 · 다른 도시 2)
void w4AddCandidates(FakeApi api) {
  final base = Map<String, Object?>.from(api.serverSaves.first);
  Map<String, Object?> make(int id, String title, String? city, String cat, {String? area}) {
    final place = Map<String, Object?>.from(base['place']! as Map)
      ..['city'] = city
      ..['area'] = area
      ..['category'] = cat
      ..['name'] = title
      ..['nameLocal'] = null
      ..['cuisine'] = null;
    return {...base, 'id': id, 'title': title, 'caption': title, 'subtitle': null, 'tripIds': <int>[], 'createdAt': 1765000000000 + id, 'place': place};
  }

  api.serverSaves.addAll([
    make(21, '이치란 라멘 시부야', '도쿄', 'restaurant', area: '시부야'),
    make(22, '블루보틀 기요스미', '도쿄', 'cafe', area: '기요스미'),
    make(23, '이름 모를 골목 카페', null, 'cafe'),
    make(24, '도톤보리 글리코', '오사카', 'sight', area: '난바'),
    make(25, '구로몬 시장', '오사카', 'restaurant', area: '닛폰바시'),
  ]);
}

/// 그 위젯이 화면 가운데쯤 오게 스크롤(탭 본문은 알약에 가리지 않게)
Future<void> w4Show(WidgetTester tester, Finder f, {double alignment = 0.45}) async {
  final ctx = tester.element(f.first);
  await Scrollable.ensureVisible(ctx, alignment: alignment);
  await tester.pump();
}
