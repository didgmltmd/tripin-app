// W1 골든(명세 §10.7): A1 계정 시트 · F2 초대장(내용·불러오는 중·이미 멤버 + SM15 시간축) · F3 옮기기(내용 + 비행 시간축)
// · F4 연결(코드·만료 + SM16 시간축) · D1~D4 완료(끝 모습 + joined 안무 시간축) · SM14 시간축. 라이트·다크, 390×844 배율 3.
@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/auth/account_sheet.dart';
import 'package:tripin/features/connect/connect_screen.dart';
import 'package:tripin/features/done/done_route.dart';
import 'package:tripin/ui/graphics/ticket/boarding_ticket.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';
import '../widget/w1_helpers.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await shotGolden(tester, find.byType(MaterialApp).first, name);
}

/// 16ms 걸음으로 목표 ms까지(티커가 실제처럼 시작하게)
Future<int> _to(WidgetTester tester, int now, int ms) async {
  if (ms > now) await pumpFor(tester, Duration(milliseconds: ms - now));
  return ms;
}

const _trip = Trip(id: 1, title: '도쿄 먹방 3박 4일', city: '도쿄', startDate: '2027-01-15', endDate: '2027-01-18', pace: 'normal', lodging: '시부야 호텔');
const _members = [
  Member(id: 1, nickname: '지우', role: 'owner'),
  Member(id: 2, nickname: '민준'),
  Member(id: 3, nickname: '서연'),
  Member(id: 9, nickname: '새 친구'),
];

void main() {
  setUp(() {
    useQuietFrames();
    // 남은 시간 글자를 고정(실제 시계가 흘러 9:59·10:00이 오가지 않게)
    final fixed = DateTime.now().millisecondsSinceEpoch;
    connectClock = () => fixed;
    addTearDown(() => connectClock = () => DateTime.now().millisecondsSinceEpoch);
  });

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    final mode = dark ? ThemeMode.dark : ThemeMode.light;

    testWidgets('A1 계정 시트 $tag', (tester) async {
      debugResetAccountStamps();
      final app = await pumpApp(tester, themeMode: mode);
      unawaited(showAccountSheet(app.rootContext));
      await tester.pumpAndSettle();
      await _shot(tester, 'w1_a1_account_$tag');
    });

    testWidgets('F2 초대장(새 사용자) + SM15 시간축 $tag', (tester) async {
      final app = await pumpApp(tester, api: await newUserApi(), themeMode: mode);
      await app.push('/join?t=TEST_INVITE');
      await _shot(tester, 'w1_f2_join_$tag');
      await tapSlow(tester, find.text('참여하기'));
      await tester.pump();
      var now = 0;
      for (final ms in [0, 200, 400, 800, 1400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_f2_sm15_${ms}ms_$tag');
      }
      await settle(tester);
    });

    testWidgets('F2 이미 멤버 · 불러오는 중 $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      await app.push('/join?t=TEST_INVITE');
      await _shot(tester, 'w1_f2_member_$tag');
      await tester.binding.handlePopRoute();
      await settle(tester);
      final gate = Completer<void>();
      app.api.gate = (m, p) => p.startsWith('/join') ? gate.future : Future.value();
      unawaited(app.router.push('/join?t=TEST_INVITE'));
      await pumpFor(tester, const Duration(milliseconds: 600));
      await _shot(tester, 'w1_f2_loading_$tag');
      gate.complete();
      await settle(tester);
    });

    testWidgets('F3 옮기기 + 비행 시간축 $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      await app.push('/link?t=TEST_LINK');
      await _shot(tester, 'w1_f3_link_$tag');
      await tapSlow(tester, find.text('지우님 계정으로 옮기기'));
      await tester.pump();
      var now = 0;
      for (final ms in [0, 200, 400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_f3_fly_${ms}ms_$tag');
      }
      await settle(tester);
      await _shot(tester, 'w1_d3_linked_$tag');
    });

    testWidgets('F4 연결 코드 · 만료 · SM16 시간축 $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      await app.push('/connect');
      await pumpFor(tester, const Duration(milliseconds: 800));
      await _shot(tester, 'w1_f4_connect_$tag');
      final code = app.container.read(prefsProvider).connectCode!.code;
      app.api.setConnectStatus(code, 'linked');
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      var now = 0;
      for (final ms in [0, 200, 400, 800, 1400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_f4_sm16_${ms}ms_$tag');
      }
      await settle(tester);
      await _shot(tester, 'w1_d4_connected_$tag');
    });

    testWidgets('F4 만료 $tag', (tester) async {
      final app = await pumpApp(tester, api: await newUserApi(), themeMode: mode);
      await app.push('/connect?from=start');
      final code = app.container.read(prefsProvider).connectCode!.code;
      app.api.setConnectStatus(code, 'expired');
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      await _shot(tester, 'w1_f4_expired_$tag');
    });

    testWidgets('D2 joined 안무 시간축 $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      unawaited(
        showDone(
          app.rootContext,
          const DoneState.joined(tripId: 1, trip: _trip, members: _members),
          base: '/trips/1',
        ),
      );
      await tester.pump();
      var now = 0;
      for (final ms in [0, 200, 400, 800, 1400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_d2_joined_${ms}ms_$tag');
      }
      await settle(tester);
    });

    testWidgets('D1 created + SM14 시간축 $tag', (tester) async {
      final app = await pumpApp(tester, themeMode: mode);
      unawaited(
        showDone(
          app.rootContext,
          const DoneState.created(tripId: 1, trip: _trip, addedName: '이치란 라멘 본점', ticketRect: Rect.fromLTWH(20, 220, 350, 222)),
          base: '/trips/1',
        ),
      );
      await settle(tester);
      await _shot(tester, 'w1_d1_created_$tag');
      // 머리 티켓 자리(110)를 하나 등록(W3 머리 대신)
      final key = GlobalKey();
      final entry = OverlayEntry(
        builder: (_) => Positioned.fromRect(
          rect: const Rect.fromLTWH(20, 160, 350, 110),
          child: IgnorePointer(child: SizedBox(key: key)),
        ),
      );
      app.rootNav.overlay!.insert(entry);
      TicketAnchors.register(1, key);
      addTearDown(() {
        TicketAnchors.unregister(1, key);
        entry.remove();
      });
      await tester.pump();
      await tapSlow(tester, find.text('여행 보러 가기'));
      await tester.pump();
      var now = 0;
      for (final ms in [0, 200, 400]) {
        now = await _to(tester, now, ms);
        await _shot(tester, 'w1_sm14_${ms}ms_$tag');
      }
      await settle(tester);
    });
  }
}
