// 라우트·전환(명세 §5.3): EdgeBackController 단조(HeroFadeRoute·PillGrowRoute), 가드, CoveredScope(덮인 화면 틱 0·배치 유지·풀림 한 번).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/routes/covered_scope.dart';
import 'package:tripin/ui/routes/hero_fade_page.dart';
import 'package:tripin/ui/routes/pill_grow_route.dart';
import 'package:tripin/ui/theme/theme.dart';

import '../support/common_checks.dart';
import '../support/golden.dart';

final _nav = GlobalKey<NavigatorState>();

/// 틱 수를 세는 화면(덮이면 TickerMode가 꺼져 늘지 않아야)
class _Ticking extends StatefulWidget {
  const _Ticking();
  @override
  State<_Ticking> createState() => _TickingState();
}

class _TickingState extends State<_Ticking> with SingleTickerProviderStateMixin {
  late final AnimationController c;
  int ticks = 0;
  int uncovered = 0;

  @override
  void initState() {
    super.initState();
    c = AnimationController(vsync: this, duration: const Duration(seconds: 1))
      ..addListener(() => ticks++)
      ..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CoveredScope.isCovered(context);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(key: Key('ticking'), width: 200, height: 120);
}

Future<void> _pumpBase(WidgetTester tester, {bool ticking = false}) async {
  setPhone(tester);
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: _nav,
      theme: tripinLight,
      home: CoveredScope(child: Scaffold(body: Center(child: ticking ? const _Ticking() : const SizedBox(width: 200, height: 120)))),
    ),
  );
  await tester.pump();
}

void main() {
  for (final kind in ['HeroFadeRoute', 'PillGrowRoute']) {
    PageRoute<void> make() => kind == 'HeroFadeRoute'
        ? HeroFadeRoute<void>(builder: (_) => const ColoredBox(color: Colors.black, child: SizedBox.expand()))
        : PillGrowRoute<void>(
            from: const Rect.fromLTWH(16, 738, 358, 64),
            builder: (_) => const ColoredBox(color: Colors.white, child: SizedBox.expand()),
          );

    testWidgets('$kind: 0.6에서 놓으면 놓은 뒤 값이 커지는 프레임 0개, 라우트 제거', (tester) async {
      await _pumpBase(tester);
      final route = make();
      unawaited(_nav.currentState!.push(route));
      await tester.pumpAndSettle();
      final r = await edgeDragRelease(tester, route, at: 0.6);
      expect(r.atRelease, closeTo(0.6, 0.08));
      expect(r.rec.values, isNotEmpty);
      expect(r.rec.increases, 0, reason: '놓은 뒤 값: ${r.rec.values.take(8).toList()}');
      expect(r.rec.values.first, lessThanOrEqualTo(r.atRelease + 1e-6));
      expect(_nav.currentState!.canPop(), isFalse);
    });

    testWidgets('$kind: 0.9에서 놓으면 1.0으로 돌아가고(작아지는 프레임 0개) 라우트가 남음', (tester) async {
      await _pumpBase(tester);
      final route = make();
      unawaited(_nav.currentState!.push(route));
      await tester.pumpAndSettle();
      final r = await edgeDragRelease(tester, route, at: 0.9);
      expect(r.atRelease, closeTo(0.9, 0.05));
      expect(r.rec.decreases, 0);
      expect(route.animation!.value, 1);
      expect(_nav.currentState!.canPop(), isTrue);
      expect(_nav.currentState!.userGestureInProgress, isFalse);
    });
  }

  testWidgets('가드: PopScope(canPop: false)면 끌어도 값이 그대로이고 떼는 순간 maybePop(→ 화면이 처리)', (tester) async {
    await _pumpBase(tester);
    var asked = 0;
    final route = PillGrowRoute<void>(
      from: const Rect.fromLTWH(16, 738, 358, 64),
      builder: (_) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) asked++;
        },
        child: const SizedBox.expand(),
      ),
    );
    unawaited(_nav.currentState!.push(route));
    await tester.pumpAndSettle();
    final g = await tester.startGesture(const Offset(4, 400));
    await g.moveBy(const Offset(40, 0));
    await tester.pump();
    await g.moveBy(const Offset(100, 0));
    await tester.pump();
    expect(route.animation!.value, 1);
    await g.up();
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(_nav.currentState!.canPop(), isTrue);
  });

  testWidgets('가장자리 띠 = kBackEdge 20: x 30에서 시작한 가로 끌기는 뒤로 가지 않음', (tester) async {
    await _pumpBase(tester);
    final route = HeroFadeRoute<void>(builder: (_) => const SizedBox.expand());
    unawaited(_nav.currentState!.push(route));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(30, 400), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(_nav.currentState!.canPop(), isTrue);
    await tester.dragFrom(const Offset(10, 400), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(_nav.currentState!.canPop(), isFalse);
  });

  testWidgets('CoveredScope: HeroFadeRoute(opaque: false) 아래 화면은 틱 0·그리기 끔·배치 유지, 닫으면 풀림 한 번', (tester) async {
    await _pumpBase(tester, ticking: true);
    final base = find.byKey(const Key('ticking'));
    final s = tester.state<_TickingState>(find.byType(_Ticking));
    final rect0 = tester.getRect(base);
    var uncovered = 0;
    final route = HeroFadeRoute<void>(builder: (_) => const SizedBox.expand());
    unawaited(_nav.currentState!.push(route));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(isCovered(tester, base), isTrue);
    expect(tickerOn(tester, base), isFalse);
    CoveredScope.onUncovered(tester.element(base), () => uncovered++);
    final before = s.ticks;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.ticks, before, reason: '덮인 동안 틱이 돌면 안 됨');
    // 배치는 남는다(크기·자리 그대로) — 손가락 뒤로 가기 Hero가 최신 자리를 잼
    expect(tester.getRect(base), rect0);
    // 손가락 뒤로 가기 중에는 풀림(아래가 보여야 함)
    final g = await tester.startGesture(const Offset(4, 400));
    await g.moveBy(const Offset(60, 0));
    await tester.pump();
    await tester.pump();
    expect(isCovered(tester, base), isFalse);
    await g.moveBy(const Offset(-50, 0));
    await g.up();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(isCovered(tester, base), isTrue);
    // 닫기 → 풀림 콜백 한 번, 틱 다시 돎
    _nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 16));
    expect(isCovered(tester, base), isFalse);
    expect(uncovered, 1);
    final t2 = s.ticks;
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.ticks, greaterThan(t2));
  });

  testWidgets('coveredCupertinoRoute 위에 HeroFadeRoute: Cupertino는 보조 애니메이션을 안 몰아도 덮임으로 봄(CoverRouteMixin)', (tester) async {
    await _pumpBase(tester);
    unawaited(_nav.currentState!.push(coveredCupertinoRoute<void>((_) => const Scaffold(body: Center(child: _Ticking())))));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final inner = find.byType(_Ticking).last;
    expect(isCovered(tester, inner), isFalse);
    unawaited(_nav.currentState!.push(HeroFadeRoute<void>(builder: (_) => const SizedBox.expand())));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(isCovered(tester, inner), isTrue);
    expect(tickerOn(tester, inner), isFalse);
  });
}
