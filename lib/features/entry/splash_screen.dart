// S1 시작(명세 §7 S1). 네이티브 실행 화면(종이 바탕 가운데 로고 핀 96×120)을 같은 자리·같은 크기의 BrandPin(96)이 이어받는다.
// 안무 0.9초(움직임 줄이기면 끝 모습 + 0.3초, 다시 연 사람(expectSignedIn && 캐시 있음)은 핀 착지까지 0.4초):
//   0ms   핀이 4pt 위에서 내려와 찌그러졌다 섬(scaleY 0.8·X 1.15 80ms → Springs.pop) + 바닥 물결
//   200ms 핀 끝점에서 오른쪽으로 점선 루트(길이 96, 450ms Ease.inOut)
//   450ms 루트 끝에 'Tripin'(title1 800, text1)이 아래 12에서 올라옴(Springs.enter)
//   900ms 분기(F의 runEntry — §5.9·§5.6). 데이터가 더 늦으면 글자 아래 24에 RouteLoader(m, '불러오는 중').
// 분기 판단에 필요한 받기(세션·저장·여행)는 첫 프레임부터 미리 시작한다(decideEntry — runEntry가 다시 부를 때는 캐시로 바로 끝남).
// 기다림은 시간 컨트롤러(티커)로 센다 — Timer로 기다리면 연출이 먼저 끝난 뒤 프레임이 멈춰 시험의 settle이 분기 전에 끝난다.
import 'dart:async';

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/entry.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/brand/logo.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/graphics/route_loader.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import 'onboarding_screen.dart' show SplashHandoff;
import 'timeline.dart';

/// S1 박자(ms)
abstract final class SplashBeat {
  static const double squash = 80, route = 200, routeLen = 450, word = 450, branch = 900, quick = 400, reduced = 300;

  /// 루트 길이(pt)
  static const double routeWidth = 96;
}

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.initialLink});

  /// 차가운 시작 딥링크(main이 AppLinks().getInitialLink()로 받아 둠)
  final Uri? initialLink;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = timelineController(this, const Duration(milliseconds: 900));
  static final _pop = SpringCurve(Springs.pop);
  static final _enter = SpringCurve(Springs.enter);

  bool _started = false;
  bool _reduce = false;
  bool _quick = false;
  bool _warmDone = false;
  bool _waiting = false;
  bool _branched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduce = reduceMotion(context);
    final cache = ref.read(cacheProvider);
    _quick = !_reduce && ref.read(sessionProvider.notifier).expectSignedIn() && cache.peek<List<Save>>(ResKey.saves) != null;
    final ms = _reduce ? SplashBeat.reduced : (_quick ? SplashBeat.quick : SplashBeat.branch);
    _c.duration = Duration(milliseconds: ms.round());
    // 움직임 줄이기: 끝 모습을 바로 그리고 0.3초는 기다림만(값은 1로 두고 따로 센다)
    if (_reduce) {
      _c.value = 0;
    }
    _c.forward().whenComplete(_timeUp);
    // 받기를 미리 시작(결과 주소는 runEntry가 다시 정한다 — 그때는 캐시로 바로). 빌드 중 공급자를 바꾸지 않게 첫 프레임 뒤.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_warm());
    });
  }

  Future<void> _warm() async {
    try {
      await decideEntry(ref);
    } on Object {
      // 분기에서 다시 판단
    }
    if (!mounted) return;
    _warmDone = true;
    if (_waiting) _branch();
  }

  void _timeUp() {
    if (!mounted || _branched) return;
    if (_warmDone) {
      _branch();
    } else {
      setState(() => _waiting = true);
    }
  }

  void _branch() {
    if (_branched || !mounted) return;
    _branched = true;
    // 온보딩으로 가면 첫 장 그림이 핀 자리에서 커지게(그 다음 프레임 뒤 표시를 지움 — 다른 길로 온 온보딩에는 안 씀)
    SplashHandoff.fromSplash = true;
    unawaited(
      runEntry(context, ref, initialLink: widget.initialLink).whenComplete(() {
        WidgetsBinding.instance.addPostFrameCallback((_) => SplashHandoff.fromSplash = false);
      }),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: Semantics(
        label: '트리핀',
        container: true,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => _SplashArt(
            line: _reduce ? const Timeline(1, 900) : Timeline(_c.value, _c.duration!.inMilliseconds.toDouble()),
            pinOnly: _quick,
            waiting: _waiting,
            pop: _pop,
            enter: _enter,
          ),
        ),
      ),
    );
  }
}

/// S1 그림(핀·물결·루트·글자·기다림). 핀 상자의 가운데 = 화면 가운데(네이티브 실행 화면과 같은 자리).
class _SplashArt extends StatelessWidget {
  const _SplashArt({required this.line, required this.pinOnly, required this.waiting, required this.pop, required this.enter});

  final Timeline line;
  final bool pinOnly;
  final bool waiting;
  final SpringCurve pop;
  final SpringCurve enter;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final size = MediaQuery.sizeOf(context);
    final center = Offset(size.width / 2, size.height / 2);
    const pinW = 96.0, pinH = 120.0;
    final tip = Offset(center.dx, center.dy + pinH / 2);

    // 핀: 0~80ms 4pt 위에서 내려오며 찌그러짐 → 그 뒤 Springs.pop으로 섬
    final fall = line.seg(0, SplashBeat.squash, Ease.out);
    final settle = line.spring(SplashBeat.squash, pop);
    final squashed = line.ms <= SplashBeat.squash;
    final sx = squashed ? 1 + 0.15 * fall : 1.15 - 0.15 * settle;
    final sy = squashed ? 1 - 0.2 * fall : 0.8 + 0.2 * settle;
    final dy = -4 * (1 - fall);

    // 물결: 80ms부터 450ms
    final ripple = line.seg(SplashBeat.squash, 450, Ease.out);

    // 루트: 200ms부터 450ms
    final route = pinOnly ? 0.0 : line.seg(SplashBeat.route, SplashBeat.routeLen, Ease.inOut);

    // 글자: 450ms부터 Springs.enter, 아래 12에서
    final word = pinOnly ? 0.0 : line.spring(SplashBeat.word, enter);
    final wordFade = pinOnly ? 0.0 : line.seg(SplashBeat.word, 150);

    final routeStart = Offset(tip.dx + 2, tip.dy);
    final routeEnd = Offset(tip.dx + SplashBeat.routeWidth, tip.dy);
    return Stack(
      children: [
        // 바닥 물결(핀 끝 아래 납작한 타원)
        if (ripple > 0 && ripple < 1)
          Positioned(
            left: tip.dx - 40,
            top: tip.dy - 8,
            width: 80,
            height: 16,
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _RipplePainter(color: c.accent, t: ripple),
              ),
            ),
          ),
        // 루트(핀 끝점 → 오른쪽 96)
        if (route > 0)
          Positioned(
            left: routeStart.dx - 6,
            top: tip.dy - 8,
            width: routeEnd.dx - routeStart.dx + 12,
            height: 16,
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: RoutePainter(
                  points: [const Offset(6, 8), Offset(routeEnd.dx - routeStart.dx + 6, 8)],
                  color: c.accent,
                  curve: 0,
                  progress: route,
                  width: 3,
                  ends: true,
                  endFill: c.bg,
                ),
              ),
            ),
          ),
        // 핀(상자 가운데 = 화면 가운데)
        Positioned(
          left: center.dx - pinW / 2,
          top: center.dy - pinH / 2,
          width: pinW,
          height: pinH,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(sx, sy, 1),
              child: const BrandPin(size: pinW, ring: false),
            ),
          ),
        ),
        // 'Tripin'(루트 끝, 아래 12에서 올라옴) — 그래픽 글자라 배율 1.3까지
        if (wordFade > 0)
          Positioned(
            left: routeEnd.dx + 10,
            right: 12,
            top: tip.dy - 24,
            height: 48,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Opacity(
                opacity: wordFade,
                child: Transform.translate(
                  offset: Offset(0, 12 * (1 - word)),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Tripin',
                        style: t.title1.copyWith(color: c.text1, fontWeight: FontWeight.w800),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        // 데이터가 늦으면 글자 아래 24에 RouteLoader
        if (waiting)
          Positioned(
            left: 0,
            right: 0,
            top: tip.dy + 24 + 24,
            child: const Center(child: RouteLoader(label: '불러오는 중')),
          ),
      ],
    );
  }
}

class _RipplePainter extends CustomPainter {
  _RipplePainter({required this.color, required this.t});
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * (0.25 + 0.75 * t);
    final h = size.height * (0.25 + 0.75 * t);
    canvas.drawOval(
      Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h),
      Paint()
        ..color = color.withValues(alpha: 0.45 * (1 - t))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.t != t || old.color != color;
}
