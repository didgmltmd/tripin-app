// Muse에 없는 것: 방장 결정(꼭 넣기·빼기) · 다녀온 곳 체크 · 일정에 맞춰 준비물 채우기.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/more/visit_sheet.dart';
import 'package:tripin/features/trip/tabs/check_tab.dart' show kAutoChecklistLabel;
import 'package:tripin/features/trip/trip_contexts.dart';
import 'package:tripin/features/trip/trip_screen.dart' show TripScreen;
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/viewer/viewer_context.dart' show ViewerItem;
import 'package:tripin/ui/sheets/pill_menu.dart';
import 'package:tripin/ui/widgets/chips.dart';

import '../support/w3_harness.dart';

/// 여행 화면 요소(ConsumerStatefulElement는 WidgetRef다)
WidgetRef _ref(WidgetTester tester) => tester.element(find.byType(TripScreen)) as WidgetRef;

FakeApi _api() => FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');

List<FakeCall> _writes(FakeApi api) => [for (final c in api.calls) if (c.method != 'GET') c];

Future<void> _wrote(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  tearDown(debugResetTripMenu);

  test('방문 체크를 열 수 있는 때: 날짜 없는 여행은 언제나, 날짜 있으면 가는 날부터', () {
    expect(visitsOpen(const Trip(id: 1), DateTime(2026, 12, 8)), isTrue);
    expect(visitsOpen(const Trip(id: 1, startDate: '2027-01-15'), DateTime(2027, 1, 14)), isFalse);
    expect(visitsOpen(const Trip(id: 1, startDate: '2027-01-15'), DateTime(2027, 1, 15)), isTrue);
    expect(visitsOpen(const Trip(id: 1, startDate: '2027-01-15'), DateTime(2027, 2, 1)), isTrue);
  });

  test('여행 장소: 순위·방장 결정·방문 칸은 받았을 때만 내보낸다', () {
    final base = {
      'tripPlaceId': 9, 'addedBy': '지우', 'addedAt': 1, 'votes': {'like': 0, 'dislike': 0, 'must': 0}, 'myVote': null,
      'save': {'id': 3, 'title': 'x'},
    };
    final plain = TripPlace.fromJson(base);
    expect(plain.toJson().containsKey('decision'), isFalse);
    final full = TripPlace.fromJson({...base, 'decision': 'include', 'pick': 'include', 'reasonText': '방장이 넣었어요', 'myVisit': 'visited', 'visits': {'visited': 2, 'skipped': 0}});
    expect(full.decision, 'include');
    expect(full.visitedCount, 2);
    expect(full.toJson()['visits'], {'visited': 2});
    expect(full.copyWith(decision: null).decision, isNull);
  });

  testWidgets('방장 결정: 여행 장소 메뉴에 꼭 넣기·빼기 · PUT decision · 결정 뒤 지우기 줄', (tester) async {
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go('/trips/1');
    await settle(tester);
    final d = app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!;
    final p = d.places.first;
    final ctx = TripViewerContext(1, [p.tripPlaceId]);
    List<MenuEntry> menu() => tripPlaceMenu(app.rootContext, _ref(tester), ctx, ViewerItem(save: p.save, tripId: 1, tp: p));
    String labels(List<MenuEntry> m) => [for (final e in m) if (e is MenuAction) e.label].join('|');
    expect(labels(menu()), startsWith('방장 결정: 꼭 넣기|방장 결정: 일정에서 빼기|여행에서 빼기'));
    unawaited(showPillMenu(app.rootContext, entries: menu()));
    await settle(tester);
    await tester.tap(find.text('방장 결정: 일정에서 빼기'));
    await _wrote(tester);
    final put = _writes(api).single;
    expect(put.path, '/trips/1/places/${p.tripPlaceId}/decision');
    expect(put.body, {'decision': 'exclude'});
    expect(find.text('일정에서 뺄게요'), findsOneWidget);
    await settle(tester);
    expect(labels(menu()), startsWith('방장 결정: 꼭 넣기|방장 결정 지우기|여행에서 빼기'));
  });

  testWidgets('방장 결정: 방장이 아니면 줄이 없음', (tester) async {
    final api = _api();
    (api.serverTrip(1)['trip']! as Map)['isOwner'] = false;
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go('/trips/1');
    await settle(tester);
    final p = app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!.places.first;
    final m = tripPlaceMenu(app.rootContext, _ref(tester), TripViewerContext(1, [p.tripPlaceId]), ViewerItem(save: p.save, tripId: 1, tp: p));
    expect([for (final e in m) if (e is MenuAction) e.label].any((l) => l.startsWith('방장')), isFalse);
  });

  testWidgets('다녀온 곳 체크: 장소마다 다녀왔어요·못 갔어요 · 바꾼 것만 POST visits', (tester) async {
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips');
    await app.go('/trips/1');
    await settle(tester);
    unawaited(showVisitSheet(app.rootContext, 1));
    await settle(tester);
    final rows = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('visit-'));
    expect(rows, findsWidgets);
    await tester.tap(find.widgetWithText(TChip, '다녀왔어요').first);
    await tester.pump();
    await tester.tap(find.widgetWithText(TChip, '못 갔어요').at(1));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await _wrote(tester);
    final post = _writes(api).single;
    expect(post.path, '/trips/1/visits');
    final items = ((post.body! as Map)['items'] as List).cast<Map>();
    expect([for (final i in items) i['status']], ['visited', 'skipped']);
    expect(find.text('체크를 저장했어요'), findsOneWidget);
  });

  testWidgets('준비물 탭: 일정에 맞춰 준비물 채우기 → POST auto · 넣은 수 토스트 · 두 번째는 더 넣을 게 없음', (tester) async {
    final api = _api();
    final app = await pumpW3App(tester, api: api, location: '/trips', size: const Size(390, 2600));
    await app.go('/trips/1?tab=check');
    await settle(tester);
    await tester.tap(find.text(kAutoChecklistLabel));
    await _wrote(tester);
    expect(_writes(api).single.path, '/trips/1/checklist/auto');
    expect(find.text('준비물 1개를 더 넣었어요'), findsOneWidget);
    await settle(tester);
    expect(find.text('비지트 재팬 웹 등록'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text(kAutoChecklistLabel));
    await _wrote(tester);
    expect(find.text('더 넣을 준비물이 없어요'), findsOneWidget);
  });
}
