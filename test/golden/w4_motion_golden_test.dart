// W4 서명 동작 시간축 골든(0·200·400·800·1400ms): SM12 일차 바꾸기 · SM19 체크 → 100% 도장 · SM10 넘기며 투표 → 끝 카드 도장
// · SM11 동선 이동 줄 · R2 담기 성공(카드가 주 버튼으로 빨려 듦 → 체크 → 접힘).
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/features/trip/trip_sheets_w4.dart';
import 'package:tripin/features/trip/trip_viewer.dart';
import 'package:tripin/ui/sheets/pill_sheet.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

const _frames = [0, 200, 400, 800, 1400];

/// 방아쇠를 당긴 뒤 0·200·400·800·1400ms마다 한 장
Future<void> _timeline(WidgetTester tester, String name) async {
  var at = 0;
  for (final t in _frames) {
    if (t > at) {
      await w4Advance(tester, t - at);
      at = t;
    } else {
      await tester.pump();
    }
    await shotGolden(tester, find.byType(MaterialApp).first, '${name}_t${t.toString().padLeft(4, '0')}');
  }
}

void main() {
  w4FakeTiles();

  testWidgets('SM12 일차 바꾸기(2일차)', (tester) async {
    await openTripTab(tester, 'plan');
    await w4Decode(tester);
    await settle(tester);
    final s = tester.state<ScrollableState>(find.byType(Scrollable).first);
    s.position.jumpTo(150);
    await tester.pump();
    await tester.tap(find.text('2일차'));
    await _timeline(tester, 'w4_sm12');
    await settle(tester);
  });

  testWidgets('SM19 체크 → 100% 도장', (tester) async {
    final api = FakeApi.fromFixtures();
    for (final i in (api.serverTrip(1)['checklist']! as List).cast<Map<String, Object?>>()) {
      if (i['id'] != 3) {
        i['done'] = true;
        i['doneByName'] = '지우';
      }
    }
    await openTripTab(tester, 'check', api: api);
    await tester.tap(find.text('보조배터리'));
    await _timeline(tester, 'w4_sm19');
    await settle(tester);
  });

  testWidgets('SM10 넘기며 투표 → 끝 카드', (tester) async {
    final app = await openTripTab(tester, 'places');
    unawaited(openVoteViewer(app.branchContext(1), 1, sourceRect: const Rect.fromLTWH(20, 272, 120, 36)));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^꼭')).last);
    await _timeline(tester, 'w4_sm10');
    await settle(tester);
  });

  testWidgets('SM11 동선 이동 줄', (tester) async {
    final app = await openTripTab(tester, 'plan');
    unawaited(openRouteViewer(app.branchContext(1), 1, dayIndex: 0, stopIndex: 1));
    await tester.pump();
    await _timeline(tester, 'w4_sm11');
    await settle(tester);
  });

  testWidgets('R2 담기 성공', (tester) async {
    final api = FakeApi.fromFixtures();
    w4AddCandidates(api);
    final app = await openTripTab(tester, 'places', api: api);
    unawaited(showPickSaves(app.branchContext(1), 1));
    await w4Decode(tester);
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('이치란 라멘 시부야'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.bySemanticsLabel('블루보틀 기요스미'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byType(PillCtaButton));
    await _timeline(tester, 'w4_r2_done');
    await settle(tester);
  });
}
