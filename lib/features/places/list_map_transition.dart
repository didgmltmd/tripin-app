// 목록과 지도 사이 전환과 '릴스 → 핀' 비행 부품(명세 §8.2 SM6·SM2, W2). 비행은 모두 FlightHost 위(누름 통과, 중단 시 끝 모습).
// - foldReelToPin: 카드(또는 사진) 사각 → 지름 circle 원(사진·포스터 바탕 유지) → 아래로 꼬리 → 호 비행 → 핀 끝점에 닿음.
//   목표(핀 끝점)는 매 프레임 다시 잰다(지도를 끌어도 따라감). nullGrace 뒤에도 못 잡으면 그 비행은 점프(끝 모습).
// - growPinToCard: 거꾸로(지도 → 목록) — 핀 자리 원 40이 호를 그려 카드 칸으로 가며 카드 사각으로 커짐.
// - SM6 전환 시간: 카드마다 20ms 간격(상한 8 → 마지막 시작 140ms) · 접힘 150ms · 호 300ms(꼬리는 호 첫 50ms) → 전체 590ms ≤ 600.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart' show ReelFlight;
import '../../ui/theme/tripin_colors.dart';

/// SM6 박자
abstract final class Sm6 {
  static const stagger = Duration(milliseconds: 20);
  static const maxCards = 8;
  static const fold = Duration(milliseconds: 150);
  static const arc = Duration(milliseconds: 300);
  static const tail = Duration(milliseconds: 50);
  static const mapFade = Duration(milliseconds: 250);
  static const titleFade = Duration(milliseconds: 150);
  static const total = Duration(milliseconds: 600);

  /// 보류 핀(SM7) 간격·상한
  static const pendingGap = Duration(milliseconds: 120);
  static const pendingMax = 3;
}

/// 릴스 핀 머리(원 40) 가운데 = 끝점 − (0, 33)(PinKind.reel 상자 40×53, 끝점이 아래 가운데)
Offset reelPinHead(Offset tip, {double circle = 40}) => tip - Offset(0, circle * 53 / 40 - circle / 2);

Offset _toHost(Offset global) {
  final box = FlightHost.current?.context.findRenderObject();
  if (box is! RenderBox || !box.attached) return global;
  return box.globalToLocal(global);
}

Rect _rectToHost(Rect global) => _toHost(global.topLeft) & global.size;

/// 카드(또는 사진) → 원 → 핀 → 호 비행. 끝나면 onLand, 점프하면 onJump(없으면 onLand).
Future<void> foldReelToPin({
  required Save save,
  required bool alt,
  required Rect from,
  required Offset? Function() tip,
  required String kind,
  double fromRadius = 18,
  double circle = 40,
  double endCircle = 40,
  Duration delay = Duration.zero,
  Duration fold = Sm6.fold,
  Duration tail = Sm6.tail,
  Duration arc = Sm6.arc,
  Duration nullGrace = Duration.zero,
  VoidCallback? onStart,
  VoidCallback? onLand,
  VoidCallback? onJump,
}) {
  final host = FlightHost.current;
  if (host == null) {
    onLand?.call();
    return Future.value();
  }
  final start = _rectToHost(from);
  final d = delay.inMicroseconds / 1000, f = fold.inMicroseconds / 1000, tl = tail.inMicroseconds / 1000, a = arc.inMicroseconds / 1000;
  final grace = nullGrace.inMicroseconds / 1000;
  final total = d + f + a;
  var started = false;
  Offset? lastTarget;
  late final Flight flight;
  flight = Flight(
    kind: kind,
    duration: Duration(microseconds: (total * 1000).round()),
    onDone: onLand,
    onJump: onJump ?? onLand,
    builder: (context, t) {
      final ms = t * total;
      if (!started && ms >= d) {
        started = true;
        if (onStart != null) scheduleMicrotask(onStart);
      }
      final c = TripinColors.of(context);
      final circleAt = Rect.fromCenter(center: start.center, width: circle, height: circle);
      if (ms < d) {
        return Positioned.fromRect(rect: start, child: ReelFlight(save: save, radius: fromRadius, alt: alt));
      }
      if (ms < d + f) {
        final q = Ease.inOut.transform((ms - d) / f);
        final r = Rect.lerp(start, circleAt, q)!;
        final rad = fromRadius + (circle / 2 - fromRadius) * q;
        return Positioned.fromRect(rect: r, child: ReelFlight(save: save, radius: rad, alt: alt));
      }
      final raw = tip();
      if (raw != null) lastTarget = _toHost(raw);
      if (lastTarget == null) {
        if (ms - d - f >= grace) {
          scheduleMicrotask(() => host.jumpFlight(flight));
          return null;
        }
        return _pinAt(circleAt.center, circle, 0, save, alt, c);
      }
      final q = Ease.inOut.transform(((ms - d - f) / a).clamp(0.0, 1.0));
      final tailQ = ((ms - d - f) / tl).clamp(0.0, 1.0);
      final size = circle + (endCircle - circle) * q;
      final target = reelPinHead(lastTarget!, circle: endCircle);
      final p0 = circleAt.center;
      final mid = Offset.lerp(p0, target, 0.5)!;
      final ctl = mid - Offset(0, (target - p0).distance * 0.35);
      final u = 1 - q;
      final p = p0 * (u * u) + ctl * (2 * u * q) + target * (q * q);
      return _pinAt(p, size, tailQ, save, alt, c);
    },
  );
  return host.launch(flight);
}

/// 핀 → 카드(지도 → 목록): 핀 머리 원에서 호를 그려 카드 가운데로 가며(300ms) 카드 사각으로 커짐(150ms)
Future<void> growPinToCard({
  required Save save,
  required bool alt,
  required Offset fromTip,
  required Rect Function() to,
  required String kind,
  Duration delay = Duration.zero,
  VoidCallback? onLand,
}) {
  final host = FlightHost.current;
  if (host == null) {
    onLand?.call();
    return Future.value();
  }
  final head = _toHost(reelPinHead(fromTip));
  final d = delay.inMicroseconds / 1000, a = Sm6.arc.inMicroseconds / 1000, f = Sm6.fold.inMicroseconds / 1000;
  final total = d + a + f;
  return host.launch(
    Flight(
      kind: kind,
      duration: Duration(microseconds: (total * 1000).round()),
      onDone: onLand,
      onJump: onLand,
      builder: (context, t) {
        final ms = t * total;
        final c = TripinColors.of(context);
        final dest = _rectToHost(to());
        if (ms < d) return _pinAt(head, 40, 1, save, alt, c);
        if (ms < d + a) {
          final q = Ease.inOut.transform((ms - d) / a);
          final target = dest.center;
          final mid = Offset.lerp(head, target, 0.5)!;
          final ctl = mid - Offset(0, (target - head).distance * 0.25);
          final u = 1 - q;
          final p = head * (u * u) + ctl * (2 * u * q) + target * (q * q);
          return _pinAt(p, 40, 1 - q, save, alt, c);
        }
        final q = Ease.inOut.transform(((ms - d - a) / f).clamp(0.0, 1.0));
        final r = Rect.lerp(Rect.fromCenter(center: dest.center, width: 40, height: 40), dest, q)!;
        return Positioned.fromRect(rect: r, child: ReelFlight(save: save, radius: 20 + (18 - 20) * q, alt: alt));
      },
    ),
  );
}

/// 원(사진·포스터 바탕) + 아래 꼬리(종류 색). p = 원 가운데
Widget _pinAt(Offset p, double size, double tail, Save save, bool alt, TripinColors c) {
  final tailH = size * 0.33 * tail.clamp(0.0, 1.0);
  final cat = c.cat(save.place.category);
  return Positioned(
    left: p.dx - size / 2,
    top: p.dy - size / 2,
    width: size,
    height: size + tailH + 2,
    child: CustomPaint(
      painter: _TailPainter(color: cat.face(alt: alt), ring: c.raised, tail: tailH, size: size),
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(width: size, height: size, child: ReelFlight(save: save, radius: size / 2, alt: alt)),
      ),
    ),
  );
}

class _TailPainter extends CustomPainter {
  _TailPainter({required this.color, required this.ring, required this.tail, required this.size});
  final Color color, ring;
  final double tail, size;

  @override
  void paint(Canvas canvas, Size box) {
    final cx = box.width / 2;
    final r = size / 2;
    // 테(종류 색 2pt)
    canvas.drawCircle(Offset(cx, r), r + 1, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = ring);
    if (tail <= 0.5) return;
    final w = math.min(size * 0.32, 14.0);
    final path = Path()
      ..moveTo(cx - w / 2, size - 3)
      ..lineTo(cx + w / 2, size - 3)
      ..lineTo(cx, size + tail)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.tail != tail || old.color != color || old.size != size;
}
