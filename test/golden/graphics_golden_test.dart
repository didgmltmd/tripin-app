// 그래픽 부품 골든(라이트·다크): 릴스 카드(상태별·사진/포스터)·티켓 4변형·작은 티켓·빈 자리·장면 11종·도장·전광판·핀.
// 눈으로 보는 검토 자료(배치·여백·색·위계).
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/ui/graphics/count_roll.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/graphics/route_loader.dart';
import 'package:tripin/ui/graphics/scenes/empty_scene.dart';
import 'package:tripin/ui/graphics/split_flap.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/graphics/ticket/mini_ticket.dart';
import 'package:tripin/ui/graphics/ticket/ticket_slot.dart';
import 'package:tripin/ui/reel/reel_card.dart';
import 'package:tripin/ui/reel/reel_thumb.dart';
import 'package:tripin/ui/reel/session_image.dart';
import 'package:tripin/ui/theme/tripin_text.dart';

import '../support/golden.dart';
import '../support/samples.dart';

final _today = DateTime(2026, 12, 8);

Widget _reels() {
  final s = fixtureSaves();
  final a = s[0], b = s[1], c = s[2], d = s[5];
  return SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        ReelCard(save: a, tripCount: 1),
        ReelCard(save: withFrames(b, 2), tripCount: 2),
        ReelCard(save: withStatus(c, 'analyzing')),
        ReelCard(save: withStatus(s[3], 'no_location')),
        ReelCard(save: d),
        ReelCard(save: withFrames(s[4], 1), relocating: true),
        ReelCard(save: a, size: ReelSize.s),
        ReelCard(save: withFrames(b, 1), size: ReelSize.s, tripCount: 1),
        ReelCard(save: withStatus(c, 'analyzing'), size: ReelSize.s),
        Row(mainAxisSize: MainAxisSize.min, children: [
          ReelThumb(save: a, size: ThumbSize.l),
          const SizedBox(width: 8),
          ReelThumb(save: withFrames(b, 1)),
          const SizedBox(width: 8),
          ReelThumb(save: d, size: ThumbSize.s),
        ]),
      ],
    ),
  );
}

Widget _tickets() {
  final t = fixtureTrips().first;
  return SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoardingTicket(variant: TicketVariant.list, city: t.city, title: t.title, startDate: t.startDate, endDate: t.endDate, foot: '장소 9곳 · 3명', today: _today),
        const SizedBox(height: 12),
        BoardingTicket(
          variant: TicketVariant.header,
          city: t.city,
          title: t.title,
          startDate: t.startDate,
          endDate: t.endDate,
          today: _today,
          stubFoot: const AvatarStackSample(),
        ),
        const SizedBox(height: 12),
        BoardingTicket(variant: TicketVariant.invite, city: '오사카', title: '오사카 먹방', startDate: '2027-03-02', endDate: '2027-03-04', people: const ['지우', '민준', '서연'], today: _today),
        const SizedBox(height: 12),
        BoardingTicket(variant: TicketVariant.preview, city: '교토', title: '교토 단풍 여행', startDate: null, endDate: null, foot: '적당히 · 하루 4곳', stamp: const TicketStamp(), today: _today),
        const SizedBox(height: 12),
        MiniTicket(trip: t, today: _today),
        const SizedBox(height: 8),
        MiniTicket(trip: t, added: true, today: _today),
        const SizedBox(height: 12),
        const TicketSlot(sub: '도시와 날짜만 정하면 돼요'),
      ],
    ),
  );
}

class AvatarStackSample extends StatelessWidget {
  const AvatarStackSample({super.key});
  @override
  Widget build(BuildContext context) => const Text('');
}

Widget _scenes() => SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final k in EmptySceneKind.values)
            Container(
              color: const Color(0x10000000),
              child: Column(children: [EmptyScene(kind: k, play: false, size: SceneSize.s), Text(k.wire)]),
            ),
        ],
      ),
    );

Widget _motion(BuildContext context) {
  final t = TripinText.of(context);
  return Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(children: [
          PassportStamp(text: '준비 완료', date: '2027.01.15', size: 96),
          SizedBox(width: 12),
          PassportStamp(text: '투표 완료', mark: StampMark.check, date: '2027.01.15', size: 96, seed: 3),
          SizedBox(width: 12),
          PassportStamp(text: '탑승 확정', mark: StampMark.code('TYO'), size: 96, seed: 7),
        ]),
        const SizedBox(height: 8),
        const Row(children: [PassportStamp(text: '담김', mark: StampMark.check, size: 64), SizedBox(width: 12), PassportStamp(text: '담김', mark: StampMark.check, size: 28)]),
        const SizedBox(height: 16),
        Row(children: [
          SplitFlap(value: '4K7P', style: t.display),
          const SizedBox(width: 16),
          SplitFlap(value: 'D-38', style: t.title1, tone: SplitFlapTone.plain),
          const SizedBox(width: 16),
          CountRoll(value: 128, style: t.title2),
        ]),
        const SizedBox(height: 16),
        const Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          PinDrop(size: 32),
          SizedBox(width: 12),
          PinDrop(kind: PinKind.category, category: PlaceCategory.cafe, tone: PinTone.category, size: 32),
          SizedBox(width: 12),
          PinDrop(kind: PinKind.reel, category: PlaceCategory.restaurant, size: 40),
          SizedBox(width: 12),
          PinDrop(kind: PinKind.number, num: 3, size: 28),
          SizedBox(width: 12),
          PinDrop(kind: PinKind.stay, size: 28),
        ]),
        const SizedBox(height: 16),
        const RouteLoader(label: '일정을 짜고 있어요'),
      ],
    ),
  );
}

void main() {
  setUp(() => SessionImage.debugFetch = (url) => fakePhoto(url));
  tearDown(() => SessionImage.debugFetch = null);

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('릴스 카드 $tag', (tester) async {
      setPhone(tester, size: const Size(390, 1200));
      await tester.pumpWidget(goldenApp(_reels(), dark: dark));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await shotGolden(tester, find.byType(MaterialApp), 'reels_$tag');
    });
    testWidgets('티켓 $tag', (tester) async {
      setPhone(tester, size: const Size(390, 1240));
      await tester.pumpWidget(goldenApp(_tickets(), dark: dark));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await shotGolden(tester, find.byType(MaterialApp), 'tickets_$tag');
    });
    testWidgets('장면 $tag', (tester) async {
      setPhone(tester, size: const Size(390, 700));
      await tester.pumpWidget(goldenApp(_scenes(), dark: dark));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await shotGolden(tester, find.byType(MaterialApp), 'scenes_$tag');
    });
    testWidgets('움직임 그래픽 끝 모습 $tag', (tester) async {
      setPhone(tester, size: const Size(390, 520));
      await tester.pumpWidget(goldenApp(const Builder(builder: _motion), dark: dark));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await shotGolden(tester, find.byType(MaterialApp), 'motion_$tag');
    });
  }
}
