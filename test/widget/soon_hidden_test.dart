// '준비 중' 숨김 전수 시험(TRIPIN_SHOW_SOON=false — O17 스토어 빌드). 보임 여부는 soonShown(id) 한 곳에서 정하고,
// SoonRow·MenuSoon이 스스로 숨으며, 묶음 안 줄이 모두 숨으면 소제목까지 빠진다(로그인 시트 '다른 방법', 설정 '로그인 수단'·'알림').
// ① 부품: 모든 SoonId × (SoonRow · MenuSoon · RowGroup 소제목 · 메뉴 머리 · 메뉴 높이)
// ② 화면: 모든 SoonId가 놓인 화면(_surfaceOf — 새 SoonId는 자리를 정해야 컴파일됨)을 실제로 열어, 보임이면 그 줄이 있고 숨김이면
//    그 줄·'준비 중' 글자·그 줄만 있던 소제목이 하나도 없음. 준비 중과 상관없는 안내(_keptOf — 닉네임 계정 경고)는 둘 다에서 남음.
// 빌드 상수 경로 자체는 `flutter test --dart-define=TRIPIN_SHOW_SOON=false test/widget/soon_hidden_test.dart`로도 돈다
// (debugShowSoon을 비운 시험이 kShowSoon을 따르는지 확인).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/auth/login_sheet.dart';
import 'package:tripin/features/place/place_sheets.dart';
import 'package:tripin/features/places/howto_sheet.dart';
import 'package:tripin/features/settings/settings_copy.dart';
import 'package:tripin/features/settings/settings_screen.dart';
import 'package:tripin/features/trip/trip_sheets.dart';
import 'package:tripin/features/trip/trip_viewer.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/ui/sheets/pill_menu.dart';
import 'package:tripin/ui/widgets/rows.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import '../support/w4_support.dart';

/// 준비 중 줄이 놓이는 화면
enum _Surface { login, howto, settings, saveMenu, tripPlaceMenu, tripInfo, tripMenuOwner, tripMenuMember, members, planTab, checkTab }

/// 이 준비 중 줄이 그려지는 화면(새 SoonId를 더하면 여기서 컴파일이 막힌다 — 자리를 정하고 이 시험에 넣는다)
_Surface _surfaceOf(SoonId id) => switch (id) {
      SoonId.kakaoLogin => _Surface.login,
      SoonId.googleMapsImport || SoonId.screenshotSave => _Surface.howto,
      SoonId.notifications || SoonId.kakaoLink || SoonId.accountDelete || SoonId.dataExport => _Surface.settings,
      SoonId.saveDelete => _Surface.saveMenu,
      SoonId.reservation => _Surface.tripPlaceMenu,
      SoonId.tripEdit => _Surface.tripInfo,
      SoonId.tripDelete || SoonId.expense || SoonId.splitTime => _Surface.tripMenuOwner,
      SoonId.tripLeave => _Surface.tripMenuMember,
      SoonId.kakaoShare => _Surface.members,
      SoonId.travelMode => _Surface.planTab,
      SoonId.autoChecklist => _Surface.checkTab,
    };

/// 그 화면에서 준비 중 줄만 품은 소제목·안내 글(숨김이면 함께 사라져야 함)
List<String> _headersOf(_Surface s) => switch (s) {
      _Surface.login => [kOtherWaysText],
      // 로그인 수단 묶음은 Apple·Google 연결 줄(준비 중 아님)이 있어 숨김 빌드에서도 남는다(_keptOf)
      _Surface.settings => [kSectionNotify],
      _ => const [],
    };

/// 그 화면에서 준비 중과 상관없이 늘 남아야 하는 글(숨김 빌드에서 묶음과 함께 사라지면 안 됨)
List<String> _keptOf(_Surface s) => switch (s) {
      // 닉네임 계정이 설정에서 보는 하나뿐인 계정 잃음 경고
      _Surface.settings => [kNickAccountNote, kSectionLogin],
      _ => const [],
    };

const _tall = Size(390, 2600);

Finder _inViewer(Finder f) => find.descendant(of: find.byType(ViewerScreen), matching: f);

Future<void> _openSurface(WidgetTester tester, _Surface s) async {
  switch (s) {
    case _Surface.login:
      final app = await pumpApp(tester, loggedIn: false);
      unawaited(showLoginSheet(app.rootContext, LoginReason.view));
    case _Surface.howto:
      final app = await pumpApp(tester, size: _tall);
      unawaited(showHowtoSheet(app.branchContext(0)));
    case _Surface.settings:
      final app = await pumpApp(tester, size: _tall);
      await app.push(kSettingsPath);
    case _Surface.saveMenu:
      final app = await pumpApp(tester);
      final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
      final ctx = saveViewerContext(filter: null, orderSaveIds: [for (final x in saves) x.id]);
      unawaited(openViewer(app.branchContext(0), ctx, initialIndex: 0));
      await settle(tester);
      unawaited(showPlaceMenu(tester.element(find.byType(ViewerScreen)), ctx, ViewerItem(save: saves.first)));
    case _Surface.tripPlaceMenu:
      final app = await openTripTab(tester, 'places');
      unawaited(openTripViewer(app.branchContext(1), 1, orderTpIds: const [7, 9], initialIndex: 0));
      await settle(tester);
      await tester.tap(_inViewer(find.bySemanticsLabel('더보기')));
    case _Surface.tripInfo:
      final app = await pumpApp(tester);
      await app.go('/trips/1');
      unawaited(showTripInfo(app.rootContext, 1));
    case _Surface.tripMenuOwner:
      final app = await pumpApp(tester);
      await app.go('/trips/1');
      unawaited(showTripMenu(app.rootContext, 1));
    case _Surface.tripMenuMember:
      final app = await pumpApp(tester);
      (app.api.serverTrip(1)['trip']! as Map)['isOwner'] = false;
      await app.go('/trips/1');
      await app.container.read(cacheProvider).load<Object?>(ResKey.trip(1), force: true);
      unawaited(showTripMenu(app.rootContext, 1));
    case _Surface.members:
      final app = await pumpApp(tester);
      await app.go('/trips/1');
      unawaited(showMembersSheet(app.rootContext, 1));
    case _Surface.planTab:
      await openTripTab(tester, 'plan', size: _tall);
    case _Surface.checkTab:
      await openTripTab(tester, 'check', size: _tall);
  }
  await settle(tester);
}

void main() {
  tearDown(() {
    debugShowSoon = null;
    debugResetTripMenu();
  });

  test('debugShowSoon을 비우면 빌드 상수 kShowSoon(TRIPIN_SHOW_SOON)을 따름', () {
    debugShowSoon = null;
    for (final id in SoonId.values) {
      expect(soonShown(id), kShowSoon, reason: id.wire);
    }
  });

  test('모든 SoonId에 놓일 화면이 있음(_surfaceOf가 전부를 덮음)', () {
    final covered = {for (final s in _Surface.values) s: SoonId.values.where((id) => _surfaceOf(id) == s).toList()};
    expect(covered.values.expand((l) => l).toSet(), SoonId.values.toSet());
    for (final e in covered.entries) {
      expect(e.value, isNotEmpty, reason: '${e.key}에 놓인 준비 중 줄이 없으면 화면 목록에서 뺀다');
    }
  });

  group('부품: 모든 SoonId', () {
    for (final show in [true, false]) {
      testWidgets('SoonRow · MenuSoon · RowGroup · 메뉴 머리 · 메뉴 높이 — ${show ? '보임' : '숨김'}', (tester) async {
        debugShowSoon = show;
        for (final id in SoonId.values) {
          final label = kSoon[id]!.label;
          await tester.pumpWidget(
            goldenApp(
              Column(
                children: [
                  SoonRow(id),
                  RowGroup(header: const Text('묶음 머리'), children: [SoonRow(id)]),
                  MenuList(entries: [const MenuHeader('메뉴 머리'), MenuSoon(id)], onPicked: (_) {}),
                ],
              ),
            ),
          );
          expect(find.text(label), show ? findsNWidgets(3) : findsNothing, reason: id.wire);
          expect(find.text(kSoonTag), show ? findsNWidgets(3) : findsNothing, reason: id.wire);
          expect(find.text('묶음 머리'), show ? findsOneWidget : findsNothing, reason: id.wire);
          expect(find.text('메뉴 머리'), show ? findsOneWidget : findsNothing, reason: id.wire);
          expect(tester.getSize(find.byType(SoonRow).first).height, show ? 52 : 0, reason: id.wire);
          expect(SoonRow(id).shown, show);
          expect(MenuSoon(id).shown, show);
          expect(menuHeightOf([MenuSoon(id)]), show ? kMenuRowH : 0, reason: id.wire);
          expect(menuHeightOf([const MenuHeader('머리'), MenuSoon(id)]), show ? kMenuHeaderH + kMenuRowH : 0, reason: id.wire);
          // 숨지 않는 줄이 함께 있으면 머리는 남는다. 처음부터 줄이 없는 머리(부른 쪽이 정한 모양)도 남는다.
          final mixed = [const MenuHeader('머리'), MenuAction('info', '여행 정보', () {}), MenuSoon(id)];
          expect(shownMenuEntries(mixed).length, show ? 3 : 2, reason: id.wire);
          expect(shownMenuEntries([MenuSoon(id), const MenuHeader('끝 머리')]).length, show ? 2 : 1, reason: id.wire);
          expect(anyShown([const SizedBox(), SoonRow(id)]), isTrue);
        }
      });
    }
  });

  group('화면: 준비 중 줄이 놓인 곳 전부', () {
    for (final s in _Surface.values) {
      for (final show in [true, false]) {
        testWidgets('${s.name} — ${show ? '보임' : '숨김'}', (tester) async {
          debugShowSoon = show;
          await _openSurface(tester, s);
          for (final id in SoonId.values.where((id) => _surfaceOf(id) == s)) {
            expect(find.text(kSoon[id]!.label), show ? findsWidgets : findsNothing, reason: id.wire);
          }
          expect(find.text(kSoonTag), show ? findsWidgets : findsNothing);
          for (final h in _headersOf(s)) {
            expect(findText(h), show ? findsWidgets : findsNothing, reason: h);
          }
          for (final k in _keptOf(s)) {
            expect(findText(k), findsOneWidget, reason: k);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
