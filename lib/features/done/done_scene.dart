// 완료 장면 조각(명세 §7 D — 웹 ui/graphics/scenes/done-scene.tsx·screens/done.tsx). 주인공 하나 + 루트 조각 터짐.
//  안무(SM13 뒤 — 버튼은 처음부터 누를 수 있음): 0ms 바탕 → 주인공이 아래 56에서 인쇄되듯(Springs.soft, created는 이미 자리)
//  → 600ms 도장 쾅(heavy + 80ms success) → 640ms RouteBurst(0.8초) → 300~700ms 제목 낱말 40ms 간격(DoneScreen).
//  옮기기 = 도장 96 + 옮긴 릴스 부채꼴(위에서 내려와 쌓임) · 연결 = 도장 96 + 프로필 원 48 + @아이디.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/graphics/scenes/scene_parts.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_thumb.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../util/clock.dart';
import '../../util/format.dart';
import '../entry/timeline.dart';
import '../trip_new/draft.dart' show previewFoot;
import 'done_route.dart';

/// 완료 장면 박자(ms) — 웹 DONE_BEAT
abstract final class DoneBeat {
  static const stamp = Duration(milliseconds: 600), burst = Duration(milliseconds: 640), title = Duration(milliseconds: 300);
  static const sub = Duration(milliseconds: 500);
}

/// 완료 도장 글자(옮기기·연결 — 웹 DoneStamp label)
const String kDoneStampText = '연결 완료';

/// 도장이 닿는 순간: heavy + 80ms 뒤 success(도장 한 쌍). Timer는 부른 쪽이 dispose에서 끈다.
Timer stampHaptics() {
  Haptics.heavy();
  return Timer(const Duration(milliseconds: 80), Haptics.success);
}

/// F4 → 완료(connected) 넘김: F4에서 찍힌 도장의 화면 사각. 완료가 같은 자리에서 이어받는다(다시 찍지 않음).
/// 넘긴 뒤 1초 동안만 유효(완료 화면이 다시 만들어져도 같은 값을 읽게 지우지 않고 시간으로 끊음).
abstract final class DoneHandoff {
  static Rect? _rect;
  static DateTime? _at;

  static set stampRect(Rect? r) {
    _rect = r;
    _at = r == null ? null : AppClock.now();
  }

  static Rect? get stampRect {
    final at = _at;
    if (at == null) return null;
    final d = AppClock.now().difference(at);
    // 시계가 뒤로 갔으면(기기 시각 변경·시험마다 처음 시각) 지난 넘김으로 본다
    if (d.isNegative || d > const Duration(seconds: 1)) return null;
    return _rect;
  }
}

/// 루트 조각 터짐을 주인공 가운데 뒤에 겹쳐 둠(자리를 차지하지 않음)
class DoneBurst extends StatelessWidget {
  const DoneBurst({super.key, required this.play, required this.child, this.delay = DoneBeat.burst});
  final bool play;
  final Duration delay;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      Positioned.fill(
        child: OverflowBox(
          minWidth: 0,
          minHeight: 0,
          maxWidth: 360,
          maxHeight: 360,
          child: RouteBurst(play: play, delay: delay),
        ),
      ),
      child,
    ],
  );
}

/// 아래 56에서 인쇄되듯 올라옴(Springs.soft) — 티켓이 아닌 주인공(도장 묶음)
class DonePrint extends StatefulWidget {
  const DonePrint({super.key, required this.play, required this.child});
  final bool play;
  final Widget child;

  @override
  State<DonePrint> createState() => _DonePrintState();
}

class _DonePrintState extends State<DonePrint> with SingleTickerProviderStateMixin {
  static final _soft = SpringCurve(Springs.soft);
  late final AnimationController _c = timelineController(this, _soft.duration, value: widget.play ? 0 : 1);

  @override
  void initState() {
    super.initState();
    if (widget.play) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      if (_c.value >= 1) return child!;
      final p = _soft.transform(_c.value);
      return Opacity(
        opacity: (_c.value * 4).clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 56 * (1 - p)), child: child),
      );
    },
  );
}

/// 완료 도장 96(옮기기·연결). handoff면 이미 찍힌 모습으로 그 자리에서 미끄러져 제자리로.
class DoneStamp extends StatefulWidget {
  const DoneStamp({super.key, required this.play, this.handoff, this.seed = 7});
  final bool play;

  /// F4에서 찍힌 도장 사각(전역) — 있으면 다시 찍지 않고 그 자리에서 이어받음
  final Rect? handoff;
  final int seed;

  @override
  State<DoneStamp> createState() => _DoneStampState();
}

class _DoneStampState extends State<DoneStamp> with SingleTickerProviderStateMixin {
  static final _soft = SpringCurve(Springs.soft);
  late final AnimationController _c = timelineController(this, _soft.duration, value: 1);
  Offset _from = Offset.zero;
  Timer? _haptic;

  @override
  void initState() {
    super.initState();
    final h = widget.handoff;
    if (h != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final box = context.findRenderObject();
        if (box is! RenderBox || !box.attached || !box.hasSize) return;
        final me = box.localToGlobal(Offset.zero) & box.size;
        final d = h.center - me.center;
        if (d.distance < 0.5 || reduceMotion(context)) return;
        setState(() => _from = d);
        _c.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    _haptic?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final play = widget.handoff == null && widget.play;
    // onStamp은 찍히는 때만 넘긴다(끝 모습 도장에 넘기면 PassportStamp가 첫 그림에서 불러 버림 — F에 고침 요청)
    final stamp = PassportStamp(
      text: kDoneStampText,
      mark: StampMark.logo,
      size: 96,
      play: play,
      delay: DoneBeat.stamp,
      seed: widget.seed,
      decorative: true,
      onStamp: play ? () => _haptic = stampHaptics() : null,
    );
    return SizedBox.square(
      dimension: 96,
      child: AnimatedBuilder(
        animation: _c,
        child: stamp,
        builder: (context, child) {
          if (_c.value >= 1 || _from == Offset.zero) return child!;
          return Transform.translate(offset: _from * (1 - _soft.transform(_c.value)), child: child);
        },
      ),
    );
  }
}

/// 연결한 인스타 프로필(원 48 + '@아이디')
class DoneProfile extends StatelessWidget {
  const DoneProfile({super.key, this.username});
  final String? username;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgAvatar(username: username, size: 48),
        const SizedBox(width: T.s3),
        Flexible(
          child: Text(
            igName(username),
            style: t.body1.copyWith(color: c.text1, fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// 옮긴 릴스 부채꼴(썸네일 64×114 최대 3장 — 간격 38 · 바깥 12° · 처짐 3, 웹 FAN). 위에서 내려와 쌓임. 받는 동안은 같은 크기 빈 자리.
class MovedDeck extends StatefulWidget {
  const MovedDeck({super.key, required this.saves, required this.count, required this.play});

  /// 받은 저장(null이면 아직 받는 중)
  final List<Save>? saves;

  /// 자리 장 수(받기 전에도 높이를 지킴)
  final int count;
  final bool play;

  static const Size card = Size(64, 114);
  static const double height = 132;

  @override
  State<MovedDeck> createState() => _MovedDeckState();
}

class _MovedDeckState extends State<MovedDeck> with SingleTickerProviderStateMixin {
  static final _enter = SpringCurve(Springs.enter);
  late final AnimationController _c;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c = timelineController(this, const Duration(milliseconds: 80 + 60 * 2) + _enter.duration, value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeStart();
  }

  @override
  void didUpdateWidget(MovedDeck old) {
    super.didUpdateWidget(old);
    _maybeStart();
  }

  void _maybeStart() {
    if (_started || widget.saves == null) return;
    _started = true;
    if (widget.play && !reduceMotion(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// i번째 / n장 자리(가운데 기준 x, 처짐 y, 회전°)
  static ({double x, double y, double r}) fanAt(int i, int n) {
    if (n <= 1) return (x: 0, y: 0, r: 0);
    final k = i - (n - 1) / 2;
    final edge = (n - 1) / 2;
    return (x: k * 38, y: k.abs() * 3, r: edge == 0 ? 0 : k / edge * 12);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.saves;
    final n = list?.length ?? 0;
    return ExcludeSemantics(
      child: SizedBox(
        height: MovedDeck.height,
        width: MovedDeck.card.width + 38 * math.max(0, widget.count - 1) + 24,
        child: list == null || n == 0
            ? const SizedBox.shrink()
            : AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final line = Timeline(_c.value, _c.duration!.inMilliseconds.toDouble());
                  // 가운데가 맨 앞: 바깥부터 그림
                  final order = [for (var i = 0; i < n; i++) i]..sort((a, b) => (b - (n - 1) / 2).abs().compareTo((a - (n - 1) / 2).abs()));
                  return Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      for (final i in order)
                        Builder(
                          builder: (context) {
                            final f = fanAt(i, n);
                            final d = 80 + i * 60.0;
                            final p = line.spring(d, _enter);
                            final o = line.seg(d, 150);
                            return Opacity(
                              opacity: o,
                              child: Transform.translate(
                                offset: Offset(f.x * p, f.y * p - 60 * (1 - p)),
                                child: Transform.rotate(
                                  angle: f.r * p * math.pi / 180,
                                  child: ReelThumb(save: list[i], size: ThumbSize.l),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

/// 만들기·참여 완료 티켓(BoardingTicket preview·invite + 그루터기 도장)
class DoneTicket extends StatelessWidget {
  const DoneTicket({super.key, required this.state, required this.play, this.onStamp});
  final DoneState state;
  final bool play;
  final VoidCallback? onStamp;

  @override
  Widget build(BuildContext context) {
    final s = state;
    // 티켓은 그래픽 — 글자 배율 1.3까지(§8.9). BoardingTicket 코드 줄이 2.0에서 넘쳐서(F에 요청) 티켓 전체를 묶는다.
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: _ticket(s));
  }

  Widget _ticket(DoneState s) {
    return switch (s) {
      DoneCreated(:final trip) => BoardingTicket(
        variant: TicketVariant.preview,
        city: trip.city,
        title: trip.title,
        startDate: trip.startDate,
        endDate: trip.endDate,
        foot: previewFoot(trip.pace, trip.lodging),
        stamp: const TicketStamp(),
        play: play,
        onStamp: onStamp,
      ),
      DoneJoined(:final trip, :final members) => BoardingTicket(
        variant: TicketVariant.invite,
        city: trip.city,
        title: trip.title,
        startDate: trip.startDate,
        endDate: trip.endDate,
        people: [for (final m in members) m.nickname],
        stamp: const TicketStamp(),
        play: play,
        onStamp: onStamp,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
