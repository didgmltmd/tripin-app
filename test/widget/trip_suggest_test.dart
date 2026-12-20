// 장소 탭의 '내 저장에서 골랐어요' 줄(lib/features/trip/tabs/suggest_rail.dart).
// - 추천이 있으면 묶음 머리 + 가로 줄(카드 = 릴스 카드 + 이름 + 까닭 + [담기]) · 없으면 머리째 없음
// - [담기] → POST /trips/:id/places {saveIds, recIds, surface: suggest} → 그 카드가 줄에서 빠지고 토스트
// - 아직 아무것도 안 담은 여행(빈 상태)에서도 줄이 보인다 · 받기 실패는 조용히 숨김
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/trip/tabs/suggest_rail.dart';
import 'package:tripin/ui/reel/reel_card.dart';

import '../support/w3_harness.dart';

/// 추천을 켠 가짜 서버. 고정 자료의 저장 9는 '안 담김'(tripIds [])인데 여행 장소에는 들어 있어, 여행에서 빼 둔다(안 담은 내 저장 = 추천 후보).
FakeApi _api() {
  final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json')..suggestOn = true;
  (api.serverTrip(1)['places']! as List).removeWhere((p) => ((p as Map)['save']! as Map)['id'] == 9);
  return api;
}

Future<AppHarness> _trip(WidgetTester tester, FakeApi api) async {
  final app = await pumpW3App(tester, api: api, location: '/trips');
  await app.go('/trips/1');
  await settle(tester);
  return app;
}

/// 추천 줄이 보일 때까지 여행 화면을 위로 민다(장소 행 아래에 있어 처음에는 화면 밖).
Future<void> _show(WidgetTester tester) async {
  for (var i = 0; i < 12 && find.text(kSuggestTitle).evaluate().isEmpty; i++) {
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
    await settle(tester);
  }
  expect(find.text(kSuggestTitle), findsOneWidget);
  // 줄 전체가 화면 가운데에 오게(아래 알약에 [담기]가 가리지 않게)
  await Scrollable.ensureVisible(tester.element(find.byType(TripSuggestRail)), alignment: 0.4);
  await settle(tester);
}

void main() {
  test('줄에 그릴 추천: 이미 담긴 저장은 빼고 12곳까지 · 토스트 글자는 이름에 맞는 조사', () {
    Suggestion s(int id, {String? name}) => Suggestion(
          saveId: id,
          save: Save.fromJson({'id': id, 'title': '릴스 $id', 'place': name == null ? null : {'name': name}}),
        );
    final all = [for (var i = 1; i <= 20; i++) s(i)];
    final detail = TripDetail(trip: const Trip(id: 1), places: [TripPlace(tripPlaceId: 9, save: Save.fromJson({'id': 2}))]);
    final shown = shownSuggestions(all, detail);
    expect(shown.length, kSuggestMax);
    expect(shown.any((x) => x.saveId == 2), isFalse);
    expect(shownSuggestions(all, null).length, kSuggestMax);
    expect(suggestAddedText(s(1, name: '이치란 라멘')), '이치란 라멘을 담았어요');
    expect(suggestAddedText(s(1, name: '츠타야')), '츠타야를 담았어요');
  });

  testWidgets('추천이 없으면 머리째 없음', (tester) async {
    final api = FakeApi.fromFixtures(saves: 'api/hand/saves_unassigned.json');
    await _trip(tester, api);
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
      await settle(tester);
    }
    expect(find.text(kSuggestTitle), findsNothing);
    expect(tester.getSize(find.byType(TripSuggestRail, skipOffstage: false)).height, 0);
  });

  testWidgets('추천 줄: 머리(n곳) · 카드(이름·까닭·담기) · 높이 고정', (tester) async {
    final api = _api();
    final app = await _trip(tester, api);
    await _show(tester);
    final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
    final inTrip = {for (final p in app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!.places) p.save.id};
    final want = [for (final s in saves) if (!inTrip.contains(s.id) && s.place.status != PlaceStatus.notPlace) s];
    expect(want, isNotEmpty);
    expect(find.text('${want.length}곳'), findsOneWidget);
    expect(find.descendant(of: find.byType(TripSuggestRail), matching: find.byType(ReelCard)), findsWidgets);
    expect(find.text('취향에 맞는 맛집'), findsOneWidget);
    expect(find.descendant(of: find.byType(TripSuggestRail), matching: find.text('담기')), findsWidgets);
    expect(tester.getSize(find.byType(TripSuggestRail)).height, kRailTotal);
  });

  testWidgets('[담기] → POST(recIds·surface suggest) → 그 카드가 빠지고 토스트 · 여행 장소에 들어감', (tester) async {
    final api = _api();
    final app = await _trip(tester, api);
    await _show(tester);
    final before = app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!.places.length;
    final cards = tester.widgetList<ReelCard>(find.descendant(of: find.byType(TripSuggestRail), matching: find.byType(ReelCard))).toList();
    final first = cards.first.save;
    api.calls.clear();

    await tester.tap(find.descendant(of: find.byType(TripSuggestRail), matching: find.text('담기')).first);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final post = api.calls.firstWhere((c) => c.method == 'POST');
    expect(post.path, '/trips/1/places');
    expect(post.body, {
      'saveIds': [first.id],
      'recIds': {'${first.id}': 'r_${'${first.id}'.padLeft(12, '0')}'},
      'surface': 'suggest',
    });
    expect(find.textContaining('담았어요'), findsOneWidget);
    await settle(tester);
    final detail = app.container.read(cacheProvider).peek<TripDetail>(ResKey.trip(1))!;
    expect(detail.places.length, before + 1);
    expect(detail.places.any((p) => p.save.id == first.id), isTrue);
    final left = tester.widgetList<ReelCard>(find.descendant(of: find.byType(TripSuggestRail), matching: find.byType(ReelCard)));
    expect(left.any((c) => c.save.id == first.id), isFalse, reason: '담은 카드는 줄에서 빠진다');
  });

  testWidgets('담기 실패: 오류 토스트 · 카드는 그대로', (tester) async {
    final api = _api();
    await _trip(tester, api);
    await _show(tester);
    final n = tester.widgetList<ReelCard>(find.descendant(of: find.byType(TripSuggestRail), matching: find.byType(ReelCard))).length;
    api.failNext('POST', '/trips/1/places', status: 500);
    await tester.tap(find.descendant(of: find.byType(TripSuggestRail), matching: find.text('담기')).first);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('잠시 문제가 생겼어요'), findsOneWidget);
    expect(tester.widgetList<ReelCard>(find.descendant(of: find.byType(TripSuggestRail), matching: find.byType(ReelCard))).length, n);
  });

  testWidgets('추천을 못 받으면 조용히 숨김', (tester) async {
    final api = _api();
    api.failNext('GET', '/trips/1/suggestions', status: 500);
    await _trip(tester, api);
    expect(find.text(kSuggestTitle), findsNothing);
  });

  testWidgets('아직 아무것도 안 담은 여행: 빈 상태 아래에 추천 줄', (tester) async {
    final api = _api();
    api.serverTrip(1)['places'] = <Object?>[];
    await _trip(tester, api);
    await _show(tester);
    expect(find.text(kSuggestTitle), findsOneWidget);
    expect(find.descendant(of: find.byType(TripSuggestRail), matching: find.text('담기')), findsWidgets);
  });
}

/// 줄 전체 높이: 위 여백 20 + 머리 44 + 가로 줄
const double kRailTotal = 20 + 44 + kSuggestRailHeight;
