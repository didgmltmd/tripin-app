// F1 루트 진행(명세 §7 F1 · §5.7, 웹 screens/trip-new/route.tsx): 높이 60 = 그림 44 + 정류장 이름 16.
// 단계 넷(도시·날짜·속도·이름)이 한 줄 루트 위 정류장. 지난 구간은 주홍 실선, 아직 안 간 구간은 옅은 점선,
// 지난 정류장은 주홍 점, 다음 정류장은 빈 원, 지금 정류장에는 브랜드 핀 16이 서 있고 그 위에 종이비행기.
// 다음 단계로: 그 구간 루트가 그려짐(700ms Ease.inOut) + 비행기가 호를 그리며 날아감(450ms) + 그 자리에 핀이 떨어짐.
// 이전 단계로: 루트는 지우지 않고 지금 핀 표시만 옮김(비행기 짧게 되돌아감 280ms). 움직임 줄이기: 끝 모습.
import 'package:flutter/widgets.dart';

import '../../../ui/graphics/paper_plane.dart';
import '../../../ui/graphics/pins.dart';
import '../../../ui/graphics/route_line.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../draft.dart';

/// 그림 높이·줄 위치(웹 H 44·PLANE_Y 9·LINE_Y 38을 40에 맞춤 — 아래 이름 줄과 티켓 사이 4를 띄움)
const double _kArtH = 40;
const double _kPlaneY = 8;
const double _kLineY = 34;
const double _kNamesH = 16;

/// 루트 진행 전체 높이(그림 40 + 이름 16 + 4)
const double kRouteProgressHeight = 60;

class RouteProgress extends StatefulWidget {
  const RouteProgress({super.key, required this.step, this.enter = false});

  /// 지금 단계(0~3)
  final int step;

  /// 마법사 첫 진입(지금 핀이 떨어지며 섬)
  final bool enter;

  @override
  State<RouteProgress> createState() => _RouteProgressState();
}

class _RouteProgressState extends State<RouteProgress> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: Dur.draw, value: 1);
  }
  late int _from = widget.step;
  bool _forward = false;
  int _pinGen = 0;
  bool _pinPlay = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pinGen == 0) {
      _pinGen = 1;
      _pinPlay = widget.enter && !reduceMotion(context);
    }
  }

  @override
  void didUpdateWidget(RouteProgress old) {
    super.didUpdateWidget(old);
    if (old.step == widget.step) return;
    _from = old.step;
    _forward = widget.step > old.step;
    _pinGen++;
    final reduce = reduceMotion(context);
    _pinPlay = _forward && !reduce;
    if (reduce) {
      _c.value = 1;
    } else {
      _c.duration = _forward ? Dur.draw : const Duration(milliseconds: 280);
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final step = widget.step;
    final name = kStepNames[step];
    return Semantics(
      label: '새 여행 단계',
      value: '$kNewTripSteps단계 중 ${step + 1}단계 · $name',
      container: true,
      excludeSemantics: true,
      child: SizedBox(
        height: kRouteProgressHeight,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            double cx(int i) => ((2 * i + 1) * w) / (2 * kNewTripSteps);
            final pin = pinBoxSize(PinKind.brand, 16);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // 선·정류장
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _kArtH,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) => CustomPaint(
                      painter: _RoutePainter(
                        xs: [for (var i = 0; i < kNewTripSteps; i++) cx(i)],
                        cur: step,
                        from: _from,
                        draw: _forward ? Ease.inOut.transform(_c.value) : 1,
                        accent: c.accent,
                        rest: c.lineStrong,
                        bg: c.bg,
                      ),
                    ),
                  ),
                ),
                // 지금 정류장 핀(앞으로 오면 떨어짐)
                Positioned(
                  left: cx(step) - pin.width / 2,
                  top: _kLineY - pin.height,
                  child: PinDrop(
                    key: ValueKey('pin-$_pinGen'),
                    size: 16,
                    play: _pinPlay,
                    delay: _forward ? const Duration(milliseconds: 360) : const Duration(milliseconds: 180),
                    ripple: true,
                  ),
                ),
                // 종이비행기(앞으로: 호 450ms · 뒤로: 짧게 280ms)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _kArtH,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) {
                      final moving = _c.value < 1 && _from != step;
                      final x0 = cx(_from), x1 = cx(step);
                      final List<Offset> pts;
                      double prog;
                      if (!moving) {
                        pts = [Offset(x1 - 1, _kPlaneY), Offset(x1, _kPlaneY)];
                        prog = 1;
                      } else if (_forward) {
                        pts = [Offset(x0, _kPlaneY), Offset((x0 + x1) / 2, _kPlaneY - 7), Offset(x1, _kPlaneY)];
                        prog = (_c.value * Dur.draw.inMilliseconds / 450).clamp(0.0, 1.0);
                      } else {
                        pts = [Offset(x0, _kPlaneY), Offset(x1, _kPlaneY)];
                        prog = _c.value;
                      }
                      return PaperPlane(points: pts, progress: prog, size: 13, curve: 0.35);
                    },
                  ),
                ),
                // 정류장 이름
                Positioned(
                  left: 0,
                  right: 0,
                  top: _kArtH,
                  height: _kNamesH,
                  child: Row(
                    children: [
                      for (var i = 0; i < kNewTripSteps; i++)
                        Expanded(
                          child: Text(
                            kStepNames[i],
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: (i == step ? t.captionStrong : t.caption).copyWith(color: i == step ? c.text1 : c.text2),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.xs,
    required this.cur,
    required this.from,
    required this.draw,
    required this.accent,
    required this.rest,
    required this.bg,
  });

  final List<double> xs;
  final int cur, from;

  /// 방금 지난 구간 그리기 진행(앞으로 갈 때만 < 1)
  final double draw;
  final Color accent, rest, bg;

  @override
  void paint(Canvas canvas, Size size) {
    const y = _kLineY;
    // 아직 안 간 구간: 옅은 점선(전체)
    RoutePainter(points: [Offset(xs.first, y), Offset(xs.last, y)], color: rest, curve: 0, width: 2).paint(canvas, size);
    // 지난 구간: 주홍 실선 — 방금 지난 구간(from → cur)만 그려짐
    final forward = cur > from;
    for (var i = 0; i < cur; i++) {
      final fresh = forward && i >= from;
      final segs = forward ? cur - from : 1;
      double p = 1;
      if (fresh) {
        final k = i - from;
        p = ((draw * segs) - k).clamp(0.0, 1.0);
      }
      if (p <= 0) continue;
      RoutePainter(points: [Offset(xs[i], y), Offset(xs[i + 1], y)], color: accent, curve: 0, width: 2.5, dash: RouteDash.solid, progress: p)
          .paint(canvas, size);
    }
    // 정류장: 지난 = 주홍 점, 다음 = 빈 원(지금 정류장은 핀이 그린다)
    for (var i = 0; i < xs.length; i++) {
      if (i == cur) continue;
      final o = Offset(xs[i], y);
      if (i < cur) {
        canvas.drawCircle(o, 4.5, Paint()..color = accent);
      } else {
        canvas.drawCircle(o, 4, Paint()..color = bg);
        canvas.drawCircle(
          o,
          4,
          Paint()
            ..color = rest
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.cur != cur || old.from != from || old.draw != draw || old.accent != accent || old.rest != rest || old.bg != bg;
}
