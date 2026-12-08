// 그래픽 부품 위젯 시험(명세 §6.2 — 부품마다 1개 이상): 아이콘·로고·핀 떨어짐·루트·로더·스캔·숫자 굴림·전광판(중간 글자 없음)·도장·
// 움직이는 제목·종이비행기·비행 호스트·핀 비행·티켓 비행·무늬·바코드·도시 그림 9×5·티켓·장면 11종·릴스 카드·썸네일·몰입 배경.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/ui/graphics/city/city_art.dart';
import 'package:tripin/ui/graphics/count_roll.dart';
import 'package:tripin/ui/graphics/flight_host.dart';
import 'package:tripin/ui/graphics/fly_pin.dart';
import 'package:tripin/ui/graphics/kinetic_title.dart';
import 'package:tripin/ui/graphics/paper_plane.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/graphics/pattern.dart';
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/graphics/route_line.dart';
import 'package:tripin/ui/graphics/route_loader.dart';
import 'package:tripin/ui/graphics/scan_line.dart';
import 'package:tripin/ui/graphics/scenes/empty_scene.dart';
import 'package:tripin/ui/graphics/scenes/scene_parts.dart';
import 'package:tripin/ui/graphics/split_flap.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/graphics/ticket/mini_ticket.dart';
import 'package:tripin/ui/graphics/ticket/ticket_slot.dart';
import 'package:tripin/ui/icons/tripin_icon.dart';
import 'package:tripin/ui/reel/reel_card.dart';
import 'package:tripin/ui/reel/reel_full.dart';
import 'package:tripin/ui/reel/reel_thumb.dart';
import 'package:tripin/ui/reel/session_image.dart';
import 'package:tripin/util/format.dart' show CityKey;

import '../support/golden.dart';
import '../support/samples.dart';

Future<void> _pump(WidgetTester tester, Widget w, {bool reduce = false, bool dark = false}) async {
  setPhone(tester);
  await tester.pumpWidget(goldenApp(w, reduceMotion: reduce, dark: dark));
  await tester.pump();
}

void main() {
  testWidgets('TripinIcon·LogoMark·BrandPin — 크기대로, 65개 아이콘 모두 그려짐', (tester) async {
    await _pump(
      tester,
      SingleChildScrollView(
        child: Wrap(children: [
          for (final n in kIconData.keys) TripinIcon(n, size: 20),
          const LogoMark(size: 32),
          const BrandPin(size: 32),
        ]),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(TripinIcon), findsNWidgets(kIconData.length));
    expect(tester.getSize(find.byType(BrandPin)), const Size(32, 40));
    expect(categoryIcon(PlaceCategory.sight), TI.catSight);
  });

  testWidgets('PinDrop — 200ms에 닿음(onLanded), 끝나면 멈춤 / 움직임 줄이기면 바로 끝 모습', (tester) async {
    var landed = 0;
    await _pump(tester, Center(child: PinDrop(play: true, onLanded: () => landed++)));
    await tester.pump(const Duration(milliseconds: 150));
    expect(landed, 0);
    await tester.pump(const Duration(milliseconds: 60));
    expect(landed, 1);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await _pump(tester, const Center(child: PinDrop(play: true, kind: PinKind.reel, category: PlaceCategory.cafe)), reduce: true);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(pinBoxSize(PinKind.reel, 40), const Size(40, 53));
    expect(pinAnchor(PinKind.brand, 32), const Offset(16, 40));
  });

  testWidgets('RouteLine·AnimatedRouteLine — 700ms 그려짐 + onDrawn, RouteLoader·ScanLine 그려짐', (tester) async {
    var drawn = 0;
    await _pump(
      tester,
      Column(children: [
        SizedBox(height: 80, child: AnimatedRouteLine(points: const [Offset(10, 70), Offset(200, 10)], play: true, ends: true, onDrawn: () => drawn++)),
        const SizedBox(height: 60, child: RouteLine(points: [Offset(0, 30), Offset(300, 30)], dash: RouteDash.dash)),
        const RouteLoader(label: '일정을 짜고 있어요', size: RouteLoaderSize.l),
        const SizedBox(width: 100, height: 100, child: ScanLine()),
      ]),
    );
    expect(find.bySemanticsLabel('일정을 짜고 있어요'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 710));
    await tester.pump();
    expect(drawn, 1);
    expect(tester.getSize(find.byType(RouteLoader)), const Size(168, 56));
    expect(tester.takeException(), isNull);
  });

  testWidgets('CountRoll — 처음엔 그대로, 바뀌면 250ms 굴림', (tester) async {
    var v = 9;
    late StateSetter set;
    await _pump(tester, StatefulBuilder(builder: (context, s) {
      set = s;
      return CountRoll(value: v);
    }));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text('9'), findsOneWidget);
    set(() => v = 10);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('9'), findsOneWidget, reason: '굴리는 동안 옛 숫자가 빠지는 중');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('9'), findsNothing);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('SplitFlap — 처음 넘김은 빈 칸 → 제 글자, 값이 바뀌면 바뀐 칸만, 어떤 순간에도 중간 글자 없음', (tester) async {
    var value = '38';
    late StateSetter set;
    final flips = <int>[];
    await _pump(tester, StatefulBuilder(builder: (context, s) {
      set = s;
      return SplitFlap(value: value, play: true, onFlip: flips.add);
    }));
    Set<String> shown() => tester.widgetList<Text>(find.descendant(of: find.byType(SplitFlap), matching: find.byType(Text))).map((t) => t.data ?? '').toSet();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(shown().difference({'3', '8', ''}), isEmpty);
    }
    await tester.pumpAndSettle();
    expect(flips, [0, 1]);
    set(() => value = '37');
    flips.clear();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(shown().difference({'3', '7', '8'}), isEmpty, reason: '38 → 37 사이에 다른 글자가 비치면 안 됨');
    }
    await tester.pumpAndSettle();
    expect(flips, [1], reason: '바뀐 칸(둘째)만 넘김');
  });

  testWidgets('PassportStamp — 120ms에 닿음(onStamp), 회전은 seed로 ±8°', (tester) async {
    var hits = 0;
    await _pump(tester, Center(child: PassportStamp(text: '준비 완료', date: '2027.01.15', play: true, onStamp: () => hits++)));
    expect(find.bySemanticsLabel('준비 완료'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(hits, 0);
    await tester.pump(const Duration(milliseconds: 30));
    expect(hits, 1);
    await tester.pumpAndSettle();
    for (var s = 0; s < 20; s++) {
      expect(PassportStamp.angleOf(s).abs(), lessThanOrEqualTo(8));
    }
    await _pump(tester, const Center(child: Row(children: [PassportStamp(text: '담김', mark: StampMark.check, size: 28), PassportStamp(text: 'TYO', mark: StampMark.code('TYO'), size: 64)])));
    expect(tester.getSize(find.byType(PassportStamp).first), const Size(28, 28));
  });

  testWidgets('KineticTitle — 낱말이 차례로 올라온 뒤 그냥 글자, 이름은 전체 문장', (tester) async {
    await _pump(tester, const KineticTitle('릴스에서 핀이 튀어나와\n지도에 꽂혀요', play: true));
    expect(find.bySemanticsLabel('릴스에서 핀이 튀어나와\n지도에 꽂혀요'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('릴스에서 핀이 튀어나와\n지도에 꽂혀요'), findsOneWidget);
  });

  testWidgets('PaperPlane·FlyingPaperPlane — 경로를 따라 날고 onArrive', (tester) async {
    var arrived = 0;
    await _pump(
      tester,
      SizedBox(
        height: 100,
        child: Stack(children: [
          const Positioned.fill(child: PaperPlane(points: [Offset(10, 90), Offset(200, 10)], progress: 0.5, trail: true)),
          Positioned.fill(child: FlyingPaperPlane(points: const [Offset(10, 90), Offset(300, 40)], play: true, onArrive: () => arrived++)),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(arrived, 1);
  });

  testWidgets('FlightHost·flyPin — 누름 통과, 끝나면 onLand + 보류 풀림, jumpAll이면 onJump로 끝 모습', (tester) async {
    var taps = 0, landed = 0, jumped = 0;
    final key = GlobalKey();
    await _pump(
      tester,
      Stack(children: [
        Positioned(left: 20, top: 100, width: 100, height: 100, child: GestureDetector(key: key, onTap: () => taps++, child: const ColoredBox(color: Colors.transparent))),
      ]),
    );
    final ctx = key.currentContext!;
    final f = flyPin(
      ctx,
      from: const Rect.fromLTWH(20, 100, 100, 100),
      to: () => const Offset(300, 600),
      pin: const PinGlyph(kind: PinKind.reel, size: 40),
      holdPinId: 7,
      onLand: () => landed++,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(FlightHost.current!.activeCount, 1);
    expect(PinHolds.instance.isHeld(7), isTrue);
    await tester.tap(find.byKey(key));
    expect(taps, 1, reason: '비행 중에도 아래 화면이 누름을 받음');
    await tester.pump(const Duration(milliseconds: 600));
    await f;
    expect(landed, 1);
    expect(PinHolds.instance.isHeld(7), isFalse);
    // 점프
    unawaited(flyPin(ctx, from: const Rect.fromLTWH(20, 100, 10, 10), to: () => const Offset(300, 600), pin: const SizedBox(), holdPinId: 8, onLand: () => landed++, onJump: () => jumped++));
    await tester.pump(const Duration(milliseconds: 50));
    FlightHost.jumpAll();
    await tester.pump();
    expect(jumped, 1);
    expect(PinHolds.instance.isHeld(8), isFalse);
    // 목표를 못 잡으면 그 비행은 점프
    unawaited(flyPin(ctx, from: const Rect.fromLTWH(20, 100, 10, 10), to: () => null, pin: const SizedBox(), onLand: () => landed++, onJump: () => jumped++));
    await tester.pump();
    await tester.pump();
    expect(jumped, 2);
    // 티켓 비행
    var tdone = 0;
    unawaited(flyTicket(ctx, ticket: const SizedBox(width: 100, height: 50), from: const Rect.fromLTWH(0, 0, 100, 50), to: const Rect.fromLTWH(0, 300, 200, 100), onDone: () => tdone++));
    await tester.pump(); // 첫 프레임에 티커가 시작
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(tdone, 1);
  });

  testWidgets('Pattern·Barcode·SceneCanvas — 그려짐', (tester) async {
    await _pump(
      tester,
      Column(children: [
        for (final k in PatternKind.values) SizedBox(width: 90, height: 160, child: Pattern(kind: k, seed: 3)),
        const Barcode(seedText: '도쿄 먹방 3박 4일'),
        SizedBox(width: 120, height: 70, child: SceneCanvas(viewBox: const Size(120, 70), painter: (cv, c) => paintMapPatch(cv, const Rect.fromLTWH(0, 0, 120, 70), c))),
      ]),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Barcode)), const Size(64, 22));
  });

  testWidgets('CityArt — 9종 × 5변형이 예외 없이, 높이가 없으면 변형 비율', (tester) async {
    for (final dark in [false, true]) {
      await _pump(
        tester,
        SingleChildScrollView(
          child: Column(children: [
            for (final k in CityKey.values)
              for (final v in CityVariant.values) SizedBox(width: 200, child: CityArt(cityKey: k, variant: v, play: true, loop: true)),
          ]),
        ),
        dark: dark,
      );
      await tester.pump(const Duration(milliseconds: 800));
      expect(tester.takeException(), isNull);
    }
    expect(tester.getSize(find.byType(CityArt).first), const Size(200, 87.5));
    expect(cityArtLabel('도쿄'), '도쿄 타워와 스카이트리');
    expect(cityArtLabel('파리'), isNotEmpty);
  });

  testWidgets('BoardingTicket 4변형 — 최소 높이·D-day·도장, TicketAnchors 등록·rectOf·hold', (tester) async {
    final today = DateTime(2026, 12, 8);
    final key = GlobalKey();
    var stamped = 0;
    await _pump(
      tester,
      SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            BoardingTicket(variant: TicketVariant.list, city: '도쿄', title: '도쿄 먹방 3박 4일', startDate: '2027-01-15', endDate: '2027-01-18', foot: '장소 9곳 · 3명', today: today, onTap: () {}),
            BoardingTicket(key: key, variant: TicketVariant.header, city: '도쿄', title: '도쿄 먹방', startDate: '2026-12-07', endDate: '2026-12-10', today: today),
            BoardingTicket(variant: TicketVariant.invite, city: '오사카', title: '오사카', startDate: '2026-11-01', endDate: '2026-11-03', people: const ['지우', '민준'], today: today),
            BoardingTicket(variant: TicketVariant.preview, city: '교토', title: '교토', stamp: const TicketStamp(), play: true, onStamp: () => stamped++, today: today),
            MiniTicket(trip: const Trip(id: 1, title: '도쿄 먹방', city: '도쿄', startDate: '2027-01-15'), today: today, onTap: () {}),
            const TicketSlot(),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ts = tester.widgetList<BoardingTicket>(find.byType(BoardingTicket)).toList();
    for (var i = 0; i < ts.length; i++) {
      expect(tester.getSize(find.byWidget(ts[i])).height, greaterThanOrEqualTo(ticketHeight(ts[i].variant) - 0.5));
    }
    expect(findText('도쿄 먹방 3박 4일'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is SplitFlap && w.value == '38'), findsOneWidget);
    expect(find.text('여행 중'), findsOneWidget);
    expect(find.text('다녀옴'), findsOneWidget);
    expect(find.text('날짜 미정'), findsWidgets);
    expect(stamped, 1);
    expect(tester.getSize(find.byType(MiniTicket)).height, 80);
    expect(tester.getSize(find.byType(TicketSlot)).height, 112);
    TicketAnchors.register(5, key);
    final r = await TicketAnchors.rectOf(5);
    expect(r, isNotNull);
    expect(r!.height, greaterThanOrEqualTo(110));
    TicketAnchors.hold(5);
    expect(TicketAnchors.held.value, contains(5));
    TicketAnchors.release(5);
    TicketAnchors.unregister(5, key);
    // 등록이 없으면 한 프레임 기다렸다 다시 잰다 → 프레임을 한 번 돌려 줘야 끝남
    final none = TicketAnchors.rectOf(5);
    await tester.pump();
    expect(await none, isNull);
  });

  testWidgets('EmptyScene 11종 — 연출 후 끝 모습, 크기 m 200×150 · s 160×120, 장면 고르기', (tester) async {
    await _pump(
      tester,
      SingleChildScrollView(
        child: Wrap(children: [
          for (final k in EmptySceneKind.values) EmptyScene(kind: k),
          const EmptyScene(kind: EmptySceneKind.places, size: SceneSize.s, play: false),
          const RouteBurst(play: true, size: 200),
        ]),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(EmptyScene).first), const Size(200, 150));
    expect(tester.getSize(find.byType(EmptyScene).last), const Size(160, 120));
    expect(sceneForIcon('hourglass'), EmptySceneKind.linkExpired);
    expect(EmptySceneKind.fromWire('link-used'), EmptySceneKind.linkUsed);
  });

  group('릴스', () {
    setUp(() => SessionImage.debugFetch = (url) => fakePhoto(url));
    tearDown(() => SessionImage.debugFetch = null);

    testWidgets('ReelCard — 포스터·사진·상태 문구, 꾹이면 카드 사각, 크기 m 169×300 · s 104×185', (tester) async {
      final s = fixtureSaves();
      Rect? pressed;
      var taps = 0;
      await _pump(
        tester,
        SingleChildScrollView(
          child: Wrap(children: [
            ReelCard(save: s[0], tripCount: 1, onTap: () => taps++, onLongPress: (r) => pressed = r),
            ReelCard(save: withStatus(s[1], 'analyzing')),
            ReelCard(save: withStatus(s[2], 'no_location')),
            ReelCard(save: s[3], relocating: true),
            ReelCard(save: withFrames(s[4], 2), size: ReelSize.s, tripCount: 2, active: true),
            ReelPoster(save: s[5]),
          ]),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(tester.getSize(find.byType(ReelCard).first), const Size(169, 300));
      expect(tester.getSize(find.byType(ReelCard).at(4)), const Size(104, 185));
      expect(find.text('장소 찾는 중'), findsOneWidget);
      expect(find.text('위치 확인 필요'), findsOneWidget);
      expect(find.text('위치를 다시 찾는 중'), findsOneWidget);
      expect(find.text('담김'), findsOneWidget);
      expect(find.text('담김 2'), findsOneWidget);
      expect(find.byType(ScanLine), findsNWidgets(2));
      await tester.tap(find.byType(ReelCard).first);
      await tester.pump();
      expect(taps, 1);
      await tester.longPress(find.byType(ReelCard).first);
      await tester.pump();
      expect(pressed?.size, const Size(169, 300));
    });

    testWidgets('ReelCard — 찾는 중 → 찾음이면 onPlaceFound(장소 칩 사각)', (tester) async {
      final s = fixtureSaves().first;
      var save = withStatus(s, 'analyzing');
      late StateSetter set;
      Rect? found;
      await _pump(tester, StatefulBuilder(builder: (context, st) {
        set = st;
        return Center(child: ReelCard(save: save, onPlaceFound: (r) => found = r));
      }));
      set(() => save = s);
      await tester.pump();
      await tester.pump();
      expect(found, isNotNull);
      expect(found!.height, greaterThanOrEqualTo(28));
    });

    testWidgets('ReelThumb·ReelFull — 썸네일 크기, 전체 화면 포스터 글씨 자리', (tester) async {
      final s = fixtureSaves();
      await _pump(
        tester,
        Column(children: [
          Row(children: [ReelThumb(save: s[0], size: ThumbSize.l), ReelThumb(save: s[1]), ReelThumb(save: s[2], size: ThumbSize.s)]),
          Expanded(child: ReelFull(save: s[0], active: true)),
        ]),
      );
      expect(tester.getSize(find.byType(ReelThumb).first), const Size(64, 114));
      expect(tester.getSize(find.byType(ReelThumb).last), const Size(32, 57));
      expect(ReelFull.isPoster(s[0]), isTrue);
      expect(findText(s[0].caption == null ? s[0].title : '시부야 규카츠 원탑'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
