// V1 여행 맥락(W4): vote(SM10 넘기며 투표 — 450ms 자동 넘김·손 대면 멈춤·되돌리기·끝 카드 도장·VoiceOver·실패) · route(SM11 이동 줄 그려짐)
// · trip(레일·⋯ 메뉴·덮개 투표 줄·빠진 장소). V1 화면은 W2 몫(지금 폴더는 F stub) — 슬롯 계약만 잰다.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/trip_contexts.dart';
import 'package:tripin/features/trip/trip_map_screen.dart';
import 'package:tripin/features/trip/trip_viewer.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/graphics/fly_pin.dart' show PinHolds;
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/graphics/route_line.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

ViewerControls _ctl(WidgetTester tester) => tester.state(find.byType(ViewerScreen)) as ViewerControls;
Finder _inViewer(Finder f) => find.descendant(of: find.byType(ViewerScreen), matching: f);

/// 투표 안 한 곳이 둘인 서버(7 + 3)
FakeApi _twoUnvoted() {
  final api = FakeApi.fromFixtures();
  final places = (api.serverTrip(1)['places']! as List).cast<Map<String, Object?>>();
  final p3 = places.firstWhere((p) => p['tripPlaceId'] == 3);
  p3['myVote'] = null;
  p3['votes'] = {'like': 1, 'dislike': 0, 'must': 0};
  return api;
}

Future<AppHarness> _openVote(WidgetTester tester, {FakeApi? api}) async {
  final app = await openTripTab(tester, 'places', api: api);
  unawaited(openVoteViewer(app.branchContext(1), 1, sourceRect: const Rect.fromLTWH(20, 272, 120, 36)));
  await settle(tester);
  return app;
}

void main() {
  w4NoTiles();

  testWidgets('vote: 열 때 내가 투표 안 한 곳(장소 탭 순) · 위 가운데 \'남은 곳 2\' · 레일 [정보][원본] · 큰 투표 줄', (tester) async {
    await _openVote(tester, api: _twoUnvoted());
    final v = tester.widget<ViewerScreen>(find.byType(ViewerScreen));
    expect(v.ctx, isA<VoteViewerContext>());
    expect(_ctl(tester).count, 3, reason: '두 곳 + 끝 카드');
    expect(_inViewer(find.bySemanticsLabel('남은 곳 2')), findsOneWidget);
    expect(_inViewer(find.bySemanticsLabel('장소 정보')), findsOneWidget);
    // 재생 원(사진 위)과 레일 [원본]이 같은 이름(명세 §7 V1 — 둘 다 플레이어 시트)
    expect(_inViewer(find.bySemanticsLabel('원본 릴스 재생')), findsWidgets);
    expect(_inViewer(find.bySemanticsLabel('지도에서 보기')), findsNothing);
    expect(_inViewer(find.text('되돌리기')), findsNothing);
    expect(tester.getSize(_inViewer(find.bySemanticsLabel(RegExp('^좋아요')))).height, 56);
  });

  testWidgets('SM10: 투표 → light · 450ms 뒤 다음 장(손 안 댐) · [되돌리기] 나타남 · \'남은 곳 1\'', (tester) async {
    final app = await _openVote(tester, api: _twoUnvoted());
    final rec = recordHaptics(tester);
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^좋아요'))));
    await tester.pump();
    expect(rec, [Haptic.light]);
    await tester.pump(const Duration(milliseconds: 440));
    expect(_ctl(tester).index, 0, reason: '450ms 전에는 넘기지 않음');
    expect(_inViewer(find.text('되돌리기')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 20));
    await settle(tester);
    expect(_ctl(tester).index, 1);
    expect(_inViewer(find.bySemanticsLabel('남은 곳 1')), findsOneWidget);
    expect(app.api.calls.where((c) => c.method == 'PUT' && c.path.endsWith('/vote')), hasLength(1));
  });

  testWidgets('SM10: 손을 대고 있으면 넘기지 않음', (tester) async {
    await _openVote(tester, api: _twoUnvoted());
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^글쎄'))));
    await tester.pump(const Duration(milliseconds: 100));
    final g = await tester.startGesture(const Offset(200, 400));
    await tester.pump(const Duration(milliseconds: 600));
    expect(_ctl(tester).index, 0);
    await g.up();
    await settle(tester);
    expect(_ctl(tester).index, 0);
  });

  testWidgets('SM10 [되돌리기]: 마지막 투표를 null로 + 그 장으로 + selection, 연속이면 쌓인 만큼', (tester) async {
    final app = await _openVote(tester, api: _twoUnvoted());
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^좋아요'))));
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(_ctl(tester).index, 1);
    final rec = recordHaptics(tester);
    await tester.tap(_inViewer(find.text('되돌리기')));
    await settle(tester);
    expect(rec, [Haptic.selection]);
    expect(_ctl(tester).index, 0);
    final puts = app.api.calls.where((c) => c.method == 'PUT' && c.path.endsWith('/vote')).toList();
    expect(puts.last.body.toString(), contains('null'));
    expect(_inViewer(find.bySemanticsLabel('남은 곳 2')), findsOneWidget);
    expect(_inViewer(find.text('되돌리기')), findsNothing);
  });

  testWidgets('SM10 끝 카드: 마지막을 넘기면 \'투표 완료\' 도장 쾅(heavy + 80ms success) + \'모든 장소에 투표했어요\' + [닫기]', (tester) async {
    await _openVote(tester);
    final rec = recordHaptics(tester);
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^꼭'))));
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(VoteEndCard), findsOneWidget);
    expect(find.text('모든 장소에 투표했어요'), findsOneWidget);
    expect(find.byType(PassportStamp), findsOneWidget);
    expect(rec, [Haptic.medium, Haptic.heavy, Haptic.success]);
    await tester.tap(find.text('닫기'));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsNothing);
  });

  testWidgets('SM10 VoiceOver: 자동 넘김 없음 + 결과 알림 \'좋아요 골랐어요, 남은 곳 1\'', (tester) async {
    w4Access(tester, accessibleNavigation: true);
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (msg) async {
      final m = msg as Map<Object?, Object?>;
      if (m['type'] == 'announce') said.add((m['data']! as Map)['message']! as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
    await _openVote(tester, api: _twoUnvoted());
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^좋아요'))));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(_ctl(tester).index, 0);
    expect(said, ['좋아요 골랐어요, 남은 곳 1']);
  });

  testWidgets('SM10 실패: 그 투표 되돌림 + 토스트 + error, 자동 넘김 취소, [되돌리기] 없음', (tester) async {
    final app = await _openVote(tester, api: _twoUnvoted());
    app.api.failNext('PUT', '/trips/1/places/7/vote', offline: true);
    app.api.latency = const Duration(milliseconds: 350);
    final rec = recordHaptics(tester);
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^좋아요'))));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(_ctl(tester).index, 0);
    expect(rec, [Haptic.light, Haptic.error]);
    expect(_inViewer(find.text('되돌리기')), findsNothing);
    expect(_inViewer(find.bySemanticsLabel('남은 곳 2')), findsOneWidget);
  });

  testWidgets('SM11 route: 위 줄 \'1일차 · 2 / 3\' · 이동 줄이 멈춘 뒤 700ms에 그려지고 끝 번호 핀이 떨어짐 · 레일 5개', (tester) async {
    final app = await openTripTab(tester, 'plan');
    unawaited(openRouteViewer(app.branchContext(1), 1, dayIndex: 0, stopIndex: 1));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final line = _inViewer(find.descendant(of: find.byType(RouteLegLine), matching: find.byType(RouteLine)));
    final p0 = tester.widget<RouteLine>(line).progress;
    await tester.pump(const Duration(milliseconds: 350));
    final p1 = tester.widget<RouteLine>(line).progress;
    expect(p0, lessThan(0.2));
    expect(p1, greaterThan(0.3));
    expect(p1, lessThan(0.9));
    expect(find.descendant(of: find.byType(RouteLegLine), matching: find.byType(PinDrop)), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(tester.widget<RouteLine>(line).progress, 1);
    expect(find.descendant(of: find.byType(RouteLegLine), matching: find.byType(PinDrop)), findsOneWidget);
    await settle(tester);
    expect(_inViewer(find.text('1일차 · 2 / 3')), findsOneWidget);
    expect(_inViewer(find.bySemanticsLabel('대중교통 17분 · 1.4km')), findsOneWidget);
    for (final l in ['길찾기', '지도에서 보기', '장소 정보', '원본 릴스 재생', '더보기']) {
      expect(_inViewer(find.bySemanticsLabel(l)), l == '원본 릴스 재생' ? findsWidgets : findsOneWidget, reason: l); // 재생 원 + 레일 [원본](§7 V1)
    }
    // 다음 장 = 3번째 정류장(대중교통 16분)
    _ctl(tester).next();
    await settle(tester);
    expect(_inViewer(find.bySemanticsLabel('대중교통 16분 · 1.4km')), findsOneWidget);
  });

  testWidgets('SM11 첫 장: \'숙소에서 출발 · 걸어서 3분 · 0.2km\' / 움직임 줄이기면 끝 모습', (tester) async {
    w4Access(tester, reduceMotion: true);
    final app = await openTripTab(tester, 'plan');
    unawaited(openRouteViewer(app.branchContext(1), 1, dayIndex: 0, stopIndex: 0));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final line = _inViewer(find.descendant(of: find.byType(RouteLegLine), matching: find.byType(RouteLine)));
    expect(tester.widget<RouteLine>(line).progress, 1);
    await settle(tester);
    expect(_inViewer(find.bySemanticsLabel('숙소에서 출발 · 걸어서 3분 · 0.2km')), findsOneWidget);
  });

  testWidgets('trip: 레일 [지도][정보][원본][⋯] · ⋯ = 여행 맥락 줄 · 덮개 투표 줄(bar 52) 누르면 PUT · 빠지면 흐림', (tester) async {
    final app = await openTripTab(tester, 'places');
    unawaited(openTripViewer(app.branchContext(1), 1, orderTpIds: const [7, 9], initialIndex: 0));
    await settle(tester);
    for (final l in ['지도에서 보기', '장소 정보', '원본 릴스 재생', '더보기']) {
      expect(_inViewer(find.bySemanticsLabel(l)), l == '원본 릴스 재생' ? findsWidgets : findsOneWidget, reason: l); // 재생 원 + 레일 [원본](§7 V1)
    }
    expect(find.text('여행 장소 · 1 / 2'), findsOneWidget);
    final bar = _inViewer(find.byType(TripVoteBar));
    expect(tester.getSize(bar).height, 52);
    await tester.tap(_inViewer(find.bySemanticsLabel(RegExp('^꼭'))));
    await settle(tester);
    expect(app.api.calls.where((c) => c.method == 'PUT' && c.path == '/trips/1/places/7/vote'), hasLength(1));
    await tester.tap(_inViewer(find.bySemanticsLabel('더보기')));
    await settle(tester);
    expect(find.text('여행에서 빼기'), findsOneWidget);
    expect(find.text('예약 링크 · 예약 오픈 알림'), findsOneWidget);
    await tester.tap(find.text('여행에서 빼기'));
    await settle(tester);
    await tester.tap(find.text('빼기'));
    await settle(tester);
    expect(find.byType(ViewerScreen), findsNothing, reason: '빼면 열린 몰입 보기가 닫힘');
    expect(find.text('여행에서 뺐어요'), findsOneWidget);
  });

  testWidgets('trip: 보는 중 다른 멤버가 장소를 빼면(폴링) 항목은 남고 removed + 투표 흐림', (tester) async {
    final app = await openTripTab(tester, 'places');
    unawaited(openTripViewer(app.branchContext(1), 1, orderTpIds: const [7, 9], initialIndex: 0));
    await settle(tester);
    (app.api.serverTrip(1)['places']! as List).removeWhere((p) => (p as Map)['tripPlaceId'] == 7);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    final v = tester.widget<ViewerScreen>(find.byType(ViewerScreen));
    expect(v.ctx, isA<TripViewerContext>());
    final items = (v.ctx as TripViewerContext).fill(null, const [7]);
    expect(items.single.removed, isTrue);
    expect(_ctl(tester).count, 2);
    await settle(tester);
  });

  testWidgets('SM2 trip [지도]: 사진이 원으로 접힌 뒤(250ms) R3 push · 그 핀은 비행이 끝날 때까지 숨김 → 내려앉으면 풀림', (tester) async {
    final app = await openTripTab(tester, 'places');
    unawaited(openTripViewer(app.branchContext(1), 1, orderTpIds: const [7, 9], initialIndex: 0));
    await settle(tester);
    await tester.tap(_inViewer(find.bySemanticsLabel('지도에서 보기')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(TripMapScreen), findsNothing, reason: '접히는 250ms 동안은 아직 몰입 보기');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.byType(TripMapScreen), findsOneWidget);
    expect(PinHolds.instance.isHeld(7), isTrue);
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(PinHolds.instance.isHeld(7), isFalse);
    await settle(tester);
    expect(find.text('도쿄 먹방 3박 4일 지도'), findsOneWidget);
  });

  testWidgets('SM2 움직임 줄이기: 비행 없이 R3로 바로(핀 숨김 없음)', (tester) async {
    w4Access(tester, reduceMotion: true);
    final app = await openTripTab(tester, 'places');
    unawaited(openTripViewer(app.branchContext(1), 1, orderTpIds: const [7], initialIndex: 0));
    await settle(tester);
    await tester.tap(_inViewer(find.bySemanticsLabel('지도에서 보기')));
    await tester.pump();
    await tester.pump();
    expect(find.byType(TripMapScreen), findsOneWidget);
    expect(PinHolds.instance.isHeld(7), isFalse);
    await settle(tester);
  });

  testWidgets('글자 배율 2.0: 투표 맥락·동선 맥락 슬롯 넘침 0', (tester) async {
    w4Access(tester, textScale: 2);
    final app = await openTripTab(tester, 'plan');
    unawaited(openRouteViewer(app.branchContext(1), 1, dayIndex: 0, stopIndex: 1));
    await settle(tester);
    expect(w4TakeAll(tester), isNull);
    await tester.binding.handlePopRoute();
    await settle(tester);
    unawaited(openVoteViewer(app.branchContext(1), 1));
    await settle(tester);
    expect(w4TakeAll(tester), isNull);
  });
}

