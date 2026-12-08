// 비행 오버레이의 주인(명세 §6.0 FlightHost). flyPin·flyTicket·카드 접기·종이비행기·아바타 비행은 모두 여기 위에서 난다
// (루트 Overlay에 따로 OverlayEntry를 만들지 않는다). 앱 builder가 라우터 위에 한 번 둔다(F-c — app.dart).
// 규칙
//  1. 모든 비행은 IgnorePointer 안에 그린다 — 아래 화면은 비행이 시작되는 순간부터 누름·끌기를 받는다.
//  2. 진행 중인 비행은 즉시 '끝 모습'으로 점프한다: 라우트가 바뀜(RouteWatch가 FlightHost.jumpAll — F-c), 탭 가지가 바뀜,
//     앱이 뒤로 감(AppLifecycleState.inactive — 여기서 직접 봄), 같은 종류(kind)의 새 비행이 옴.
//     '끝 모습'은 비행마다 onJump가 정한다(기다리던 핀은 보임, 날던 티켓·카드는 사라짐).
//  3. 착지 좌표가 움직이는 곳(지도)은 비행이 매 프레임 목표를 다시 읽는다(flyPin의 to). 못 읽으면 그 비행은 점프.
import 'dart:async';

import 'package:flutter/widgets.dart';

/// 비행 하나. builder는 진행 t(0~1, 시간 비율)로 호스트 좌표에 그린다(Positioned 등).
class Flight {
  Flight({
    required this.kind,
    required this.duration,
    required this.builder,
    this.onDone,
    this.onJump,
  });

  /// 같은 종류의 새 비행이 오면 이전 것은 점프('pin'·'ticket'·'card'·'plane'·'avatar' 등)
  final String kind;
  final Duration duration;
  final Widget? Function(BuildContext context, double t) builder;

  /// 끝까지 날았을 때
  final VoidCallback? onDone;

  /// 끝 모습으로 점프했을 때(없으면 onDone)
  final VoidCallback? onJump;
}

class FlightHost extends StatefulWidget {
  const FlightHost({super.key, required this.child});
  final Widget child;

  static FlightHostState? _current;

  /// 지금 떠 있는 호스트(없으면 null — 시험·갤러리에서 호스트 없이 부르면 비행 없이 끝 모습)
  static FlightHostState? get current => _current;

  /// 진행 중인 모든 비행을 끝 모습으로(라우트·탭이 바뀔 때 — RouteWatch가 부름)
  static void jumpAll() => _current?.jumpAll();

  /// 이 종류만 점프
  static void jumpKind(String kind) => _current?.jumpKind(kind);

  @override
  State<FlightHost> createState() => FlightHostState();
}

class _Running {
  _Running(this.flight, this.controller, this.completer);
  final Flight flight;
  final AnimationController controller;
  final Completer<void> completer;
  bool ended = false;
}

class FlightHostState extends State<FlightHost> with TickerProviderStateMixin, WidgetsBindingObserver {
  final List<_Running> _flights = [];

  /// 진행 중인 비행 수(시험용)
  int get activeCount => _flights.length;

  @override
  void initState() {
    super.initState();
    FlightHost._current = this;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (identical(FlightHost._current, this)) FlightHost._current = null;
    for (final r in List.of(_flights)) {
      _end(r, jumped: true, rebuild: false);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      jumpAll();
    }
  }

  /// 비행 시작. 끝나거나 점프하면 풀린다.
  Future<void> launch(Flight f) {
    jumpKind(f.kind);
    final c = AnimationController(vsync: this, duration: f.duration);
    final r = _Running(f, c, Completer<void>());
    setState(() => _flights.add(r));
    c.forward().whenCompleteOrCancel(() {
      if (!r.ended && c.isCompleted) _end(r, jumped: false);
    });
    return r.completer.future;
  }

  void jumpAll() {
    for (final r in List.of(_flights)) {
      _end(r, jumped: true);
    }
  }

  void jumpKind(String kind) {
    for (final r in List.of(_flights)) {
      if (r.flight.kind == kind) _end(r, jumped: true);
    }
  }

  void _end(_Running r, {required bool jumped, bool rebuild = true}) {
    if (r.ended) return;
    r.ended = true;
    r.controller.stop();
    if (jumped) {
      (r.flight.onJump ?? r.flight.onDone)?.call();
    } else {
      r.flight.onDone?.call();
    }
    _flights.remove(r);
    r.controller.dispose();
    if (!r.completer.isCompleted) r.completer.complete();
    if (rebuild && mounted) setState(() {});
  }

  /// 비행 안에서 '못 잡음'일 때 그 비행만 점프(flyPin이 부름)
  void jumpFlight(Flight f) {
    for (final r in List.of(_flights)) {
      if (identical(r.flight, f)) _end(r, jumped: true);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
        textDirection: TextDirection.ltr,
        children: [
          Positioned.fill(child: widget.child),
          if (_flights.isNotEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final r in _flights)
                        AnimatedBuilder(
                          key: ObjectKey(r),
                          animation: r.controller,
                          builder: (context, _) => r.flight.builder(context, r.controller.value) ?? const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
}
