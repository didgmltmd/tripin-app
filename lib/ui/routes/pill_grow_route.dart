// PillGrowRoute(명세 §5.3·SM9) — F1 새 여행. 누른 사각(알약 + 에서 열면 알약 358×64 반경 32, 그 밖은 누른 버튼·슬롯의 사각과 반경)에서
// 화면 전체(반경 0)로 커지는 면 + 내용은 120ms 뒤 페이드, 450ms Ease.out. 닫을 때 300ms 거꾸로(면이 그 사각으로 접힘).
// - 뒤로 손동작: EdgeSwipeBack. 화면이 PopScope(canPop: false)로 막으면(단계 > 0이거나 입력이 있음) 가드 — 끌어도 안 움직이고
//   떼는 순간 Navigator.maybePop → 화면의 onPopInvokedWithResult가 이전 단계·확인 시트를 정한다(F1, §5.7).
// - 불투명 라우트(열고 닫는 동안만 아래가 보임 — TransitionRoute가 그동안 opaque를 끔). 루트 Navigator에 push한다.
// - 움직임 줄이기: 150ms 페이드(§SM9 줄이기).
import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import 'covered_scope.dart';
import 'edge_swipe_back.dart';

const Duration kPillGrowIn = Duration(milliseconds: 450);
const Duration kPillGrowOut = Duration(milliseconds: 300);

/// 내용이 늦게 나오는 시간(120ms / 450ms)
const double _kContentDelay = 120 / 450;

class PillGrowRoute<R> extends PageRoute<R> with CoverRouteMixin<R>, EdgeBackRouteMixin<R> {
  PillGrowRoute({required this.builder, required this.from, this.fromRadius = T.rPill, super.settings});

  final WidgetBuilder builder;

  /// 연 사각(전역 좌표). 알약 + 에서 열면 T.pillRect(context)
  final Rect from;

  /// 연 사각의 반경(알약 32)
  final double fromRadius;

  bool get _reduce {
    final c = navigator?.context;
    if (c == null || !c.mounted) return false;
    return MediaQuery.maybeDisableAnimationsOf(c) ?? false;
  }

  @override
  bool get opaque => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => _reduce ? const Duration(milliseconds: 150) : kPillGrowIn;

  @override
  Duration get reverseTransitionDuration => _reduce ? const Duration(milliseconds: 150) : kPillGrowOut;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => nextRoute is PageRoute;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      CoveredScope(child: Builder(builder: builder));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final gesture = navigator?.userGestureInProgress ?? false;
    final reduce = reduceMotion(context);
    if (reduce) return EdgeSwipeBack(route: this, child: FadeTransition(opacity: animation, child: child));
    final Animation<double> a = gesture ? animation : CurvedAnimation(parent: animation, curve: Ease.out, reverseCurve: Ease.out);
    final Animation<double> content = gesture
        ? animation
        : CurvedAnimation(parent: animation, curve: const Interval(_kContentDelay, 1, curve: Ease.out), reverseCurve: Ease.out);
    return EdgeSwipeBack(
      route: this,
      child: _PillGrow(animation: a, content: content, from: from, fromRadius: fromRadius, child: child),
    );
  }
}

class _PillGrow extends StatelessWidget {
  const _PillGrow({required this.animation, required this.content, required this.from, required this.fromRadius, required this.child});

  final Animation<double> animation;
  final Animation<double> content;
  final Rect from;
  final double fromRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final size = MediaQuery.sizeOf(context);
    final full = Offset.zero & size;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0);
        if (t >= 1) return child!;
        final rect = Rect.lerp(from, full, t)!;
        final radius = fromRadius * (1 - t);
        final clip = _RRectClip(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
        return Stack(
          fit: StackFit.expand,
          children: [
            // 자라는 면(종이색)
            Positioned.fromRect(
              rect: rect,
              child: DecoratedBox(
                decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(radius)),
              ),
            ),
            // 내용: 면 안에서만 보이고 120ms 뒤 페이드
            ClipRRect(
              clipper: clip,
              child: FadeTransition(opacity: content, child: child),
            ),
          ],
        );
      },
    );
  }
}

class _RRectClip extends CustomClipper<RRect> {
  _RRectClip(this.rrect);
  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(_RRectClip old) => old.rrect != rrect;
}
