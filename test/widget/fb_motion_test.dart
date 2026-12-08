// 움직임 도우미·움직임 줄이기 시험(명세 §6.0 AmbientLoop·§8.6): 배경 루프는 다른 탭(TickerMode)·덮임(CoveredScope)·움직임 줄이기면 멈춤,
// 움직임 줄이기에서 연출 부품은 pump 한 번 뒤 끝 모습(예약된 프레임 0), PlayOnce는 스켈레톤을 그렸으면 연출 없음.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/ui/graphics/city/city_art.dart';
import 'package:tripin/ui/graphics/count_roll.dart';
import 'package:tripin/ui/graphics/kinetic_title.dart';
import 'package:tripin/ui/graphics/passport_stamp.dart';
import 'package:tripin/ui/graphics/pins.dart';
import 'package:tripin/ui/graphics/route_line.dart';
import 'package:tripin/ui/graphics/scenes/empty_scene.dart';
import 'package:tripin/ui/graphics/split_flap.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';
import 'package:tripin/ui/motion/motion.dart';
import 'package:tripin/ui/motion/play_once.dart';
import 'package:tripin/ui/reel/reel_card.dart';
import 'package:tripin/ui/routes/covered_scope.dart';
import 'package:tripin/ui/widgets/avatar.dart';
import 'package:tripin/ui/widgets/progress_route.dart';
import 'package:tripin/util/format.dart' show CityKey;

import '../support/golden.dart';
import '../support/samples.dart';

void main() {
  testWidgets('AmbientLoop — 켜져 있으면 돌고, 다른 탭·덮임·움직임 줄이기면 멈춤(줄이기면 t = 0)', (tester) async {
    setPhone(tester);
    final values = <double>[];
    Widget loop({bool ticker = true, bool covered = false}) => TickerMode(
          enabled: ticker,
          child: CoveredScope(
            covered: covered,
            child: AmbientLoop(
              period: const Duration(seconds: 1),
              builder: (context, t, _) {
                values.add(t);
                return const SizedBox();
              },
            ),
          ),
        );
    await tester.pumpWidget(goldenApp(loop()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isTrue);
    expect(values.last, greaterThan(0));
    await tester.pumpWidget(goldenApp(loop(covered: true)));
    await tester.pump();
    final n = values.length;
    await tester.pump(const Duration(milliseconds: 300));
    expect(values.length, n, reason: '덮이면 멈춤');
    await tester.pumpWidget(goldenApp(loop(ticker: false)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '다른 탭이면 멈춤');
    await tester.pumpWidget(goldenApp(loop(), reduceMotion: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(values.last, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('움직임 줄이기 — 연출 부품 모두 pump 한 번 뒤 끝 모습(예약된 프레임 0)', (tester) async {
    setPhone(tester);
    final s = fixtureSaves().first;
    await tester.pumpWidget(goldenApp(
      SingleChildScrollView(
        child: Column(children: [
          const SizedBox(width: 300, child: CityArt(cityKey: CityKey.kyoto, play: true)),
          const PinDrop(play: true),
          const PassportStamp(text: '준비 완료', play: true),
          const SplitFlap(value: 'D38', play: true),
          const CountRoll(value: 3),
          const KineticTitle('제목 낱말 하나 둘', play: true),
          const SizedBox(height: 60, width: 300, child: AnimatedRouteLine(points: [Offset(0, 50), Offset(300, 10)], play: true)),
          const EmptyScene(kind: EmptySceneKind.plan),
          const AvatarStack(['지우', '민준'], play: true),
          const ProgressRoute(value: 0.5, fromZero: true),
          BoardingTicket(variant: TicketVariant.list, city: '도쿄', title: '도쿄', startDate: '2027-01-15', play: true, today: DateTime(2026, 12, 8)),
          ReelCard(save: s),
        ]),
      ),
      reduceMotion: true,
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(reduceMotion(tester.element(find.byType(PinDrop))), isTrue);
  });

  testWidgets('PlayOnce — 처음 준비된 순간 한 번 정함, 스켈레톤을 그렸으면 연출 없음', (tester) async {
    setPhone(tester);
    late BuildContext ctx;
    await tester.pumpWidget(goldenApp(Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    final a = PlayOnce();
    expect(a.decide(ctx, enter: true, ready: false), isFalse);
    expect(a.decided, isFalse);
    expect(a.decide(ctx, enter: true), isTrue);
    expect(a.decide(ctx, enter: false), isTrue, reason: '한 번 정하면 고정');
    final b = PlayOnce()..markSkeleton();
    expect(b.decide(ctx, enter: true), isFalse);
    expect(springSettle(Springs.pop).inMilliseconds, greaterThan(100));
    expect(SpringCurve(Springs.enter).transform(1), closeTo(1, 0.01));
    expect(PlaceCategory.values.length, 7);
  });
}
