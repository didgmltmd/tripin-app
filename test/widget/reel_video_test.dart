// 몰입 보기 릴스 영상(Save.videoUrl) 위젯 시험 — 가짜 플레이어(ReelPlayback.debugPlayer)와 가짜 파일(ReelVideoStore.debugFetch).
// - 열자마자 자동 재생(소리 끔) · 재생 원 자리에 소리 버튼 · 한 번 누름 = 멈춤/재생 + 가운데 멈춤 표시 · 이야기 막대 = 재생 진행
// - 다음 장으로 넘기면 앞 장은 멈추고 처음으로, 새 장이 재생 · 시트가 위에 뜨면 멈췄다가 닫히면 이어서 · 다음 장 영상 미리 받기
// - 영상을 못 받으면 예전 모습(프레임 사진 + 재생 원) · 움직임 줄이기면 자동 재생하지 않음 · videoUrl이 없는 저장은 그대로
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_page.dart' show showCaptionSheet;
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/reel/session_image.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/fake_reel_video.dart';
import '../support/samples.dart';

Future<AppHarness> _app(WidgetTester tester, {Set<int> noVideo = const {}, bool reduce = false}) async {
  final api = FakeApi.fromFixtures();
  for (var i = 0; i < api.serverSaves.length; i++) {
    final id = api.serverSaves[i]['id'] as int;
    api.serverSaves[i] = {
      ...api.serverSaves[i],
      'frames': ['/api/saves/$id/frames/0', '/api/saves/$id/frames/1', '/api/saves/$id/frames/2'],
      'videoUrl': noVideo.contains(id) ? null : '/api/saves/$id/video',
      'duration': 20,
    };
  }
  final app = await pumpApp(tester, api: api, location: '/places?view=list');
  if (reduce) tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  await app.container.read(sessionProvider.notifier).refresh();
  await settle(tester);
  return app;
}

List<Save> _saves(AppHarness app) => app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;

Future<void> _open(WidgetTester tester, AppHarness app, List<int> ids, {int index = 0}) async {
  unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: ids), initialIndex: index));
  await settle(tester);
  await tester.pump(const Duration(milliseconds: 300));
  await settle(tester);
}

void main() {
  setUp(() {
    PaperTileProvider.debugFetch = fakeTile;
    SessionImage.debugFetch = (url) => fakePhoto(url);
    installFakeReelVideo();
  });
  tearDown(() {
    PaperTileProvider.debugFetch = null;
    SessionImage.debugFetch = null;
    uninstallFakeReelVideo();
  });

  testWidgets('열자마자 소리 끈 채 자동 재생 · 재생 원 자리(y 153)에 소리 버튼 · 화면을 꽉 채움', (tester) async {
    final app = await _app(tester);
    final id = _saves(app).first.id;
    await _open(tester, app, [id]);

    final p = fakeReelPlayers[id]!;
    expect(p.playing, isTrue, reason: '누르지 않아도 재생');
    expect(p.volume, 0, reason: '처음은 소리 끔');
    expect(find.bySemanticsLabel('원본 릴스 재생'), findsOneWidget, reason: '재생 원은 없고 레일의 [원본]만');
    final sound = tester.getRect(find.bySemanticsLabel('소리 켜기'));
    expect(sound.top, 47 + 112 - 6);
    expect(sound.left, 24 - 6);
    final video = tester.getRect(find.byKey(const ValueKey('fake-video')));
    final screen = tester.getRect(find.byType(ViewerScreen));
    expect(video.height, greaterThanOrEqualTo(screen.height), reason: '세로를 채움');
    expect(video.width, greaterThanOrEqualTo(screen.width), reason: '가로를 채움(넘치는 쪽은 잘림)');
    expect(find.descendant(of: find.byType(ViewerScreen), matching: find.text('0:20')), findsOneWidget);
  });

  testWidgets('소리 버튼: 켜면 볼륨 1 · 이름이 소리 끄기로 · 다음 릴스도 켜진 채', (tester) async {
    final app = await _app(tester);
    final ids = [for (final s in _saves(app).take(2)) s.id];
    await _open(tester, app, ids);
    await tester.tap(find.bySemanticsLabel('소리 켜기'));
    await settle(tester);
    expect(fakeReelPlayers[ids[0]]!.volume, 1);
    expect(find.bySemanticsLabel('소리 끄기'), findsOneWidget);

    await tester.fling(find.byType(ViewerScreen), const Offset(0, -500), 1500);
    await settle(tester);
    expect(fakeReelPlayers[ids[1]]!.volume, 1, reason: '켠 소리는 다음 릴스에도 이어진다');
    expect(fakeReelPlayers[ids[1]]!.playing, isTrue);
  });

  testWidgets('한 번 누름 = 멈춤(가운데 표시) → 다시 누름 = 재생 · 이야기 막대가 진행만큼 참', (tester) async {
    final app = await _app(tester);
    final id = _saves(app).first.id;
    await _open(tester, app, [id]);
    final p = fakeReelPlayers[id]!;

    p.at(const Duration(seconds: 5));
    await tester.pump();
    final bar = tester.widget<FractionallySizedBox>(find.descendant(of: find.byType(ViewerScreen), matching: find.byType(FractionallySizedBox)).first);
    expect(bar.widthFactor, closeTo(0.25, 0.001));

    final center = tester.getCenter(find.byType(ViewerScreen));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 400)); // 두 번 누름 대기가 지나야 한 번 누름으로 확정
    await settle(tester);
    expect(p.playing, isFalse);
    final mark = find.byWidgetPredicate((w) => w is AnimatedOpacity && w.child is ExcludeSemantics && w.opacity == 1);
    expect(mark, findsOneWidget, reason: '가운데 멈춤 표시');

    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(p.playing, isTrue);
  });

  testWidgets('다음 장으로 넘김: 앞 장은 멈추고 처음으로, 새 장이 재생 · 그다음 장 영상을 미리 받음', (tester) async {
    final app = await _app(tester);
    final ids = [for (final s in _saves(app).take(3)) s.id];
    await _open(tester, app, ids);
    expect(fakeReelFetched.any((u) => u.endsWith('/saves/${ids[1]}/video')), isTrue, reason: '열자마자 다음 장 영상을 미리 받는다');
    final first = fakeReelPlayers[ids[0]]!;
    first.at(const Duration(seconds: 7));

    await tester.fling(find.byType(ViewerScreen), const Offset(0, -500), 1500);
    await settle(tester);
    expect(first.playing, isFalse);
    expect(first.log.contains('seek0') || first.disposed, isTrue, reason: '앞 장은 처음으로 되감기거나 정리된다');
    expect(fakeReelPlayers[ids[1]]!.playing, isTrue);
    expect(fakeReelFetched.any((u) => u.endsWith('/saves/${ids[2]}/video')), isTrue);
  });

  testWidgets('시트가 위에 뜨면 멈추고(되감지 않음) 닫히면 이어서 재생', (tester) async {
    final app = await _app(tester);
    final save = _saves(app).first;
    await _open(tester, app, [save.id]);
    final p = fakeReelPlayers[save.id]!;
    p.at(const Duration(seconds: 9));

    unawaited(showCaptionSheet(tester.element(find.byType(ViewerScreen)), save));
    await settle(tester);
    expect(p.playing, isFalse);
    expect(p.position, const Duration(seconds: 9), reason: '잠깐 가려진 것은 되감지 않는다');

    Navigator.of(tester.element(find.text('캡션'))).pop();
    await settle(tester);
    expect(p.playing, isTrue);
  });

  testWidgets('영상을 못 받으면 예전 모습: 프레임 사진 + 재생 원, 소리 버튼 없음', (tester) async {
    final app = await _app(tester);
    final id = _saves(app).first.id;
    fakeReelMissing = {id};
    await _open(tester, app, [id]);
    expect(fakeReelPlayers[id], isNull);
    expect(find.bySemanticsLabel('소리 켜기'), findsNothing);
    expect(find.bySemanticsLabel('원본 릴스 재생'), findsNWidgets(2), reason: '재생 원 + 레일 [원본]');
    expect(find.byKey(const ValueKey('fake-video')), findsNothing);
  });

  testWidgets('플레이어 준비가 실패해도 예전 모습으로 돌아가고 플레이어를 정리한다', (tester) async {
    final app = await _app(tester);
    final id = _saves(app).first.id;
    fakeReelFailInit = true;
    await _open(tester, app, [id]);
    expect(fakeReelPlayers[id]!.disposed, isTrue);
    expect(find.bySemanticsLabel('소리 켜기'), findsNothing);
    expect(find.bySemanticsLabel('원본 릴스 재생'), findsNWidgets(2));
  });

  testWidgets('videoUrl이 없는 저장은 그대로(영상을 받지 않음)', (tester) async {
    final app = await _app(tester, noVideo: {for (final s in fixtureSaves()) s.id});
    final id = _saves(app).first.id;
    await _open(tester, app, [id]);
    expect(fakeReelFetched, isEmpty);
    expect(fakeReelPlayers, isEmpty);
    expect(find.bySemanticsLabel('원본 릴스 재생'), findsNWidgets(2));
  });

  testWidgets('움직임 줄이기: 자동 재생하지 않고 멈춤 표시 → 누르면 재생', (tester) async {
    final app = await _app(tester, reduce: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final id = _saves(app).first.id;
    await _open(tester, app, [id]);
    final p = fakeReelPlayers[id]!;
    expect(p.playing, isFalse);
    await tester.tapAt(tester.getCenter(find.byType(ViewerScreen)));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(p.playing, isTrue);
  });

  testWidgets('몰입 보기를 닫으면 플레이어를 정리한다', (tester) async {
    final app = await _app(tester);
    final id = _saves(app).first.id;
    await _open(tester, app, [id]);
    final p = fakeReelPlayers[id]!;
    await tester.tap(find.bySemanticsLabel('뒤로').last);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(p.disposed, isTrue);
  });
}
