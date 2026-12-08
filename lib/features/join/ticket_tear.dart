// F2 초대 티켓 + 그루터기 찢기(SM15, 명세 §8.2). BoardingTicket(invite 274)을 그대로 쓰고, 찢을 때만 몸통·그루터기 두 장으로 나눠 그린다.
//  찢기 [참여하기]: 절취선을 따라 위에서부터 이빨 11개가 차례로 떨어지며(이빨당 30ms) 그루터기가 오른쪽으로 3° 기욺
//                 (이빨 1·6·11번째에 selection — 한 동작 최대 3번, 300ms 규칙은 Haptics가 지킴)
//  매달림        요청이 끝나기 전에는 마지막 이빨(12번째)에 매달려 ±1° 2Hz로 떪(= 기다림 표시)
//  떨어짐(성공)  아래로 120 + 회전 12°, 300ms easeIn(heavy는 부른 쪽)
//  다시 붙음(실패) Springs.soft로 0°, 떨어진 이빨이 제자리로
//  움직임 줄이기: 그루터기 즉시 사라짐/붙음.
// 띠의 도시 그림은 이 화면의 배경 루프 하나(CityArt loop) — 티켓 첫 연출이 끝난 뒤(1.2초) 같은 그림 위에 겹쳐 돌린다
// (BoardingTicket이 띠 루프를 받지 않아서 — I에게 bandLoop 요청).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../ui/graphics/city/city_art.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/graphics/ticket/ticket_shape.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tripin_colors.dart';
import '../entry/timeline.dart';

enum TearPhase { whole, tearing, fallen, reattach }

/// SM15 박자(ms)
abstract final class Sm15 {
  static const teeth = 12;
  static const tooth = 30.0;

  /// 매달리기까지(11개가 떨어짐)
  static const tear = 330.0;
  static const fall = Duration(milliseconds: 300);
  static const tilt = 3.0, hangAmp = 1.0, hangHz = 2.0, fallDrop = 120.0, fallTurn = 12.0;

  /// selection을 울리는 이빨(1·6·11번째)
  static const hapticTeeth = [0, 5, 10];

  /// 매달린 모습을 보이는 최소 시간(마지막 이빨 햅틱과 떨어짐 heavy가 300ms 규칙에 겹치지 않게)
  static const hangMin = Duration(milliseconds: 300);
}

/// 띠 높이(invite wide 96 + 선 1)
const double kInviteBand = 97;

class TearTicket extends StatefulWidget {
  const TearTicket({super.key, required this.trip, required this.people, this.stamp, this.play = false, this.onTooth});

  final Trip trip;
  final List<String> people;
  final TicketStamp? stamp;
  final bool play;

  /// 이빨 i가 떨어질 때(햅틱은 부른 쪽)
  final ValueChanged<int>? onTooth;

  @override
  State<TearTicket> createState() => TearTicketState();
}

class TearTicketState extends State<TearTicket> with TickerProviderStateMixin {
  TearPhase _phase = TearPhase.whole;
  late final AnimationController _tear;
  late final AnimationController _hang;
  late final AnimationController _fall;
  late final AnimationController _back;
  static final _soft = SpringCurve(Springs.soft);
  int _fired = -1;
  double _angleAtBack = 0;

  /// 띠 루프를 겹칠지(첫 연출이 끝난 뒤)
  bool _loop = false;
  Timer? _loopTimer;

  TearPhase get phase => _phase;

  @override
  void initState() {
    super.initState();
    _tear = timelineController(this, const Duration(milliseconds: 330))..addListener(_teeth);
    _hang = AnimationController(vsync: this, duration: const Duration(milliseconds: 500))..addListener(_onHang);
    _fall = timelineController(this, Sm15.fall);
    _back = timelineController(this, springSettle(Springs.soft));
    if (widget.play) {
      _loopTimer = Timer(Dur.scene, () {
        if (mounted) setState(() => _loop = true);
      });
    } else {
      _loop = true;
    }
  }

  void _teeth() {
    if (_quiet) return;
    final ms = _tear.value * Sm15.tear;
    final n = (ms / Sm15.tooth).floor().clamp(-1, 10);
    while (_fired < n) {
      _fired++;
      widget.onTooth?.call(_fired);
    }
  }

  /// 찢기 시작 → 11개가 떨어지면 매달려 떪(요청을 기다리는 동안)
  Future<void> tear() {
    _fired = -1;
    setState(() => _phase = TearPhase.tearing);
    if (reduceMotion(context)) {
      // 움직임 줄이기: 이빨 연출·이빨 햅틱 없이 바로(heavy 한 번만 — 부른 쪽)
      _quiet = true;
      _tear.value = 1;
      _quiet = false;
      return _tearing = Future<void>.value();
    }
    return _tearing = _tear.forward(from: 0).orCancel.then((_) {
      if (!mounted || _phase != TearPhase.tearing) return;
      unawaited(_hang.repeat());
    }, onError: (Object _) {});
  }

  Future<void>? _tearing;
  bool _quiet = false;

  /// 성공: 이빨이 다 떨어지고 매달린 모습을 한 박자(300ms) 보인 뒤 그루터기가 떨어짐. 떨어지기 시작하는 순간 [onFall](heavy)을 부르고,
  /// 그때 돌아온다(떨어지는 300ms는 혼자 이어짐). 기다림은 티커로 센다(시험의 가짜 시간과 실제 시간이 같은 길).
  Future<void> drop({VoidCallback? onFall}) async {
    await _tearing;
    if (!mounted) return;
    if (!reduceMotion(context) && _phase == TearPhase.tearing) {
      if (!_hang.isAnimating) unawaited(_hang.repeat());
      if ((_hang.lastElapsedDuration ?? Duration.zero) < Sm15.hangMin) {
        final done = _hangDone = Completer<void>();
        await done.future;
        if (!mounted) return;
      }
    }
    _hang.stop();
    setState(() => _phase = TearPhase.fallen);
    onFall?.call();
    if (reduceMotion(context)) {
      _fall.value = 1;
      return;
    }
    unawaited(_fall.forward(from: 0));
  }

  Completer<void>? _hangDone;

  /// 매달림이 [Sm15.hangMin]을 넘으면 기다리던 떨어짐을 푼다(매달림 컨트롤러의 시간 — 티커 기준)
  void _onHang() {
    final c = _hangDone;
    if (c == null || c.isCompleted) return;
    if ((_hang.lastElapsedDuration ?? Duration.zero) >= Sm15.hangMin) c.complete();
  }

  /// 실패: 다시 붙음
  Future<void> reattach() async {
    _angleAtBack = _angle();
    _hang.stop();
    _tear.stop();
    setState(() => _phase = TearPhase.reattach);
    if (reduceMotion(context)) {
      _back.value = 1;
    } else {
      await _back.forward(from: 0);
    }
    if (!mounted) return;
    _tear.value = 0;
    _fired = -1;
    setState(() => _phase = TearPhase.whole);
  }

  @override
  void dispose() {
    _loopTimer?.cancel();
    _tear.dispose();
    _hang.dispose();
    _fall.dispose();
    _back.dispose();
    super.dispose();
  }

  /// 그루터기 기울기(도)
  double _angle() {
    switch (_phase) {
      case TearPhase.whole:
        return 0;
      case TearPhase.tearing:
        final base = Sm15.tilt * Ease.out.transform(_tear.value);
        if (!_hang.isAnimating) return base;
        return base + Sm15.hangAmp * math.sin(_hang.value * 2 * math.pi);
      case TearPhase.fallen:
        return Sm15.tilt + Sm15.fallTurn * Curves.easeIn.transform(_fall.value);
      case TearPhase.reattach:
        return _angleAtBack * (1 - _soft.transform(_back.value));
    }
  }

  // 티켓은 그래픽 — 글자 배율 1.3까지(§8.9, BoardingTicket 코드 줄이 2.0에서 넘쳐서 — F에 요청)
  Widget _ticket({required bool play}) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: _rawTicket(play: play));

  Widget _rawTicket({required bool play}) => BoardingTicket(
    variant: TicketVariant.invite,
    city: widget.trip.city,
    title: widget.trip.title,
    startDate: widget.trip.startDate,
    endDate: widget.trip.endDate,
    people: widget.people,
    stamp: widget.stamp,
    play: play,
    delay: play ? const Duration(milliseconds: 180) : Duration.zero,
  );

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final bandLoop = _loop
        ? Positioned.fill(
            child: IgnorePointer(
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: TicketShape(stubWidth: ticketStubWidth(TicketVariant.invite))),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.all(c.isDark ? 1 : 0),
                    child: SizedBox(
                      height: kInviteBand - 1 - (c.isDark ? 1 : 0),
                      width: double.infinity,
                      child: CityArt(city: widget.trip.city, variant: CityVariant.wide, loop: true),
                    ),
                  ),
                ),
              ),
            ),
          )
        : null;
    if (_phase == TearPhase.whole) {
      return Stack(
        children: [
          _ticket(play: widget.play),
          ?bandLoop,
        ],
      );
    }
    return AnimatedBuilder(
      animation: Listenable.merge([_tear, _hang, _fall, _back]),
      builder: (context, _) {
        final angle = _angle() * math.pi / 180;
        final fallen = _phase == TearPhase.fallen;
        final drop = fallen ? Sm15.fallDrop * Curves.easeIn.transform(_fall.value) : 0.0;
        final stubOpacity = fallen ? (1 - ((_fall.value - 0.6) / 0.4).clamp(0.0, 1.0)) : 1.0;
        // 이빨 시계: 찢는 330ms + 매달린 시간(떨어지는 중 조각이 멈춰 보이지 않게), 떨어진 뒤는 모두 사라짐
        final teethMs = switch (_phase) {
          TearPhase.reattach || TearPhase.whole => -1.0,
          TearPhase.fallen => 1e6,
          TearPhase.tearing => _tear.value * Sm15.tear + (_hang.isAnimating ? (_hang.lastElapsedDuration?.inMicroseconds ?? 0) / 1000 : 0),
        };
        return Stack(
          clipBehavior: Clip.none,
          children: [
            ClipPath(clipper: const _BodyClip(), child: _ticket(play: false)),
            ?bandLoop,
            // 떨어지는 이빨(종이 조각)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _TeethPainter(ms: teethMs, paper: c.raised, edge: c.lineStrong),
                ),
              ),
            ),
            // 그루터기(마지막 이빨 = 왼쪽 아래를 축으로)
            if (stubOpacity > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: stubOpacity,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final w = box.maxWidth, h = box.maxHeight;
                        final pivot = Offset(w - ticketStubWidth(TicketVariant.invite), h - 9);
                        final m = Matrix4.identity()
                          ..translateByDouble(pivot.dx, pivot.dy + drop, 0, 1)
                          ..rotateZ(angle)
                          ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);
                        return Transform(
                          transform: m,
                          child: ClipPath(clipper: const _StubClip(), child: _ticket(play: false)),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

Rect _stubRect(Size size) => Rect.fromLTRB(size.width - ticketStubWidth(TicketVariant.invite), kInviteBand, size.width, size.height);

class _BodyClip extends CustomClipper<Path> {
  const _BodyClip();

  @override
  Path getClip(Size size) => Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRect(_stubRect(size)));

  @override
  bool shouldReclip(_BodyClip oldClipper) => false;
}

class _StubClip extends CustomClipper<Path> {
  const _StubClip();

  @override
  Path getClip(Size size) => Path()..addRect(_stubRect(size));

  @override
  bool shouldReclip(_StubClip oldClipper) => false;
}

/// 절취선 이빨 12개 중 떨어진 것(0~10)이 아래로 떨어지며 사라지는 종이 조각
class _TeethPainter extends CustomPainter {
  _TeethPainter({required this.ms, required this.paper, required this.edge});
  final double ms;
  final Color paper, edge;

  @override
  void paint(Canvas canvas, Size size) {
    if (ms < 0) return;
    final x = size.width - ticketStubWidth(TicketVariant.invite);
    final top = kInviteBand + 12, bottom = size.height - 12;
    final step = (bottom - top) / (Sm15.teeth - 1);
    for (var i = 0; i < Sm15.teeth - 1; i++) {
      final local = ms - i * Sm15.tooth;
      if (local < 0) continue;
      final p = (local / 220).clamp(0.0, 1.0);
      if (p >= 1) continue;
      final y = top + i * step + 18 * Curves.easeIn.transform(p);
      canvas
        ..save()
        ..translate(x + 3 * p, y)
        ..rotate((i.isEven ? 1 : -1) * 0.6 * p);
      final r = RRect.fromRectAndRadius(const Rect.fromLTWH(-2.5, -3.5, 5, 7), const Radius.circular(1.5));
      canvas.drawRRect(r, Paint()..color = paper.withValues(alpha: paper.a * (1 - p)));
      canvas.drawRRect(
        r,
        Paint()
          ..color = edge.withValues(alpha: edge.a * (1 - p))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TeethPainter old) => old.ms != ms || old.paper != paper;
}
