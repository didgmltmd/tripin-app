// 대표 모션의 비행 부품(명세 §6.2-7 flyPin, §6.2-6 flyTicket). FlightHost 위에서만 난다(누름 통과, 중단 시 점프 — §6.0).
// flyPin: from 사각 가운데에서 0.4 → 1(Springs.pop)로 솟으며 위로 28 → 120ms 뒤 2차 베지어 호
//         (조절점 = 중간점에서 위로 거리 × 0.35)로 450ms Ease.inOut 비행, 1 → 0.8배 → 닿으면 onLand(지도가 drop — 찌그러짐+물결).
//         to는 매 프레임 다시 읽는다(지도가 움직여도 따라감). null이면 그 비행은 점프.
//         holdPinId를 주면 비행하는 동안 그 핀을 지도에서 숨긴다(PinHolds) — 끝나거나 점프하면 언제나 풀린다.
// flyTicket: 티켓 위젯을 사각 보간으로 옮김(Springs.soft 근사 450ms). 점프하면 사라짐.
// 움직임 줄이기·FlightHost 없음 → 날지 않고 바로 onLand(티켓은 바로 끝).
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import 'flight_host.dart';
import 'pins.dart';

enum FlyStyle { arc, straight }

/// 비행 중이라 지도에 그리지 않는 핀 id(PaperMap의 핀 층이 듣는다)
class PinHolds extends ValueNotifier<Set<int>> {
  PinHolds._() : super(const {});
  static final instance = PinHolds._();

  void hold(int id) => value = {...value, id};
  void release(int id) {
    if (!value.contains(id)) return;
    value = {...value}..remove(id);
  }

  bool isHeld(int id) => value.contains(id);
}

Rect _toHost(BuildContext context, Rect global) {
  final host = FlightHost.current;
  final box = host?.context.findRenderObject();
  if (box is! RenderBox || !box.attached) return global;
  final tl = box.globalToLocal(global.topLeft);
  return tl & global.size;
}

Offset _pointToHost(Offset global) {
  final box = FlightHost.current?.context.findRenderObject();
  if (box is! RenderBox || !box.attached) return global;
  return box.globalToLocal(global);
}

/// 핀 하나를 날린다(좌표는 화면 전역 — 루트 Overlay 기준). 끝나거나 점프하면 풀리는 Future.
Future<void> flyPin(
  BuildContext context, {
  required Rect from,
  required Offset? Function() to,
  required Widget pin,
  FlyStyle style = FlyStyle.arc,
  Duration? duration,
  VoidCallback? onLand,
  VoidCallback? onJump,
  int? holdPinId,
  Size pinSize = const Size(40, 53),
  Offset? pinTip,
}) {
  final host = FlightHost.current;
  final holds = PinHolds.instance;
  void release() {
    final id = holdPinId;
    if (id != null) holds.release(id);
  }

  if (host == null || reduceMotion(context)) {
    onLand?.call();
    return Future.value();
  }
  final id = holdPinId;
  if (id != null) holds.hold(id);
  final tip = pinTip ?? Offset(pinSize.width / 2, pinSize.height - 3);
  final start = _toHost(context, from).center;
  const rise = 120.0, arc = 450.0;
  final arcMs = (duration?.inMilliseconds.toDouble() ?? arc);
  final total = rise + arcMs;
  final pop = SpringCurve(Springs.pop);
  late final Flight flight;
  flight = Flight(
    kind: 'pin',
    duration: Duration(milliseconds: total.round()),
    onDone: () {
      release();
      onLand?.call();
    },
    onJump: () {
      release();
      (onJump ?? onLand)?.call();
    },
    builder: (context, t) {
      final ms = t * total;
      final raw = to();
      if (raw == null) {
        // 목표를 못 잡음 → 이 비행만 끝 모습으로(다음 프레임에)
        scheduleMicrotask(() => host.jumpFlight(flight));
        return null;
      }
      final target = _pointToHost(raw);
      final up = start - const Offset(0, 28);
      Offset p;
      double s;
      if (ms < rise) {
        final q = Ease.out.transform(ms / rise);
        p = Offset.lerp(start, up, q)!;
        s = 0.4 + 0.6 * pop.transform((ms / pop.duration.inMilliseconds).clamp(0.0, 1.0));
      } else {
        final q = Ease.inOut.transform(((ms - rise) / arcMs).clamp(0.0, 1.0));
        if (style == FlyStyle.straight) {
          p = Offset.lerp(up, target, q)!;
        } else {
          final mid = Offset.lerp(up, target, 0.5)!;
          final dist = (target - up).distance;
          final ctl = mid - Offset(0, dist * 0.35);
          final a = 1 - q;
          p = up * (a * a) + ctl * (2 * a * q) + target * (q * q);
        }
        final sp = pop.transform(((ms) / pop.duration.inMilliseconds).clamp(0.0, 1.0));
        s = (0.4 + 0.6 * sp) * (1 - 0.2 * q);
      }
      return Positioned(
        left: p.dx - tip.dx,
        top: p.dy - tip.dy,
        width: pinSize.width,
        height: pinSize.height,
        child: Transform.scale(scale: s, alignment: Alignment(0, (tip.dy / pinSize.height) * 2 - 1), child: pin),
      );
    },
  );
  return host.launch(flight);
}

/// 브랜드 핀 하나를 날리는 지름길
Future<void> flyBrandPin(BuildContext context, {required Rect from, required Offset? Function() to, VoidCallback? onLand, int? holdPinId}) =>
    flyPin(
      context,
      from: from,
      to: to,
      pin: const PinGlyph(kind: PinKind.brand, size: 32),
      pinSize: pinBoxSize(PinKind.brand, 32),
      pinTip: pinAnchor(PinKind.brand, 32),
      onLand: onLand,
      holdPinId: holdPinId,
    );

/// 티켓 위젯을 from 사각에서 to 사각으로(Springs.soft 근사). 점프하면 사라짐.
Future<void> flyTicket(
  BuildContext context, {
  required Widget ticket,
  required Rect from,
  required Rect to,
  Duration duration = Dur.slow,
  VoidCallback? onDone,
}) {
  final host = FlightHost.current;
  if (host == null || reduceMotion(context)) {
    onDone?.call();
    return Future.value();
  }
  final a = _toHost(context, from), b = _toHost(context, to);
  final soft = SpringCurve(Springs.soft);
  return host.launch(
    Flight(
      kind: 'ticket',
      duration: duration,
      onDone: onDone,
      onJump: onDone,
      builder: (context, t) {
        final r = Rect.lerp(a, b, soft.transform(t))!;
        return Positioned.fromRect(
          rect: r,
          child: FittedBox(fit: BoxFit.fill, child: SizedBox(width: a.width, height: a.height, child: ticket)),
        );
      },
    ),
  );
}

@visibleForTesting
Duration get debugFlyPinTotal => const Duration(milliseconds: 570);
