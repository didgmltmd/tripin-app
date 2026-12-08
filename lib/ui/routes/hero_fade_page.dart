// HeroFadeRoute·HeroFadePage(명세 §5.3) — V1 몰입 보기·V2 장소 면·여행 상세(티켓에서).
// - 언제나 opaque: false(아래 화면이 배치된 채 남아 손가락 뒤로 가기 Hero가 최신 자리를 잼 — §0.6-12). 바탕(검정·종이)은 화면이 칠한다.
//   아래 화면은 CoveredScope(CoverRouteMixin)가 그리기·틱을 끄고 배치만 남긴다.
// - 들어올 때: 페이지 0 → 1 페이드 450ms Ease.out(Hero가 날아옴). sourceRect를 주면(Hero가 없을 때) 페이지 전체가 그 사각에서 커짐.
// - 나갈 때: 350ms 거꾸로. 뒤로 손동작: EdgeSwipeBack(왼쪽 20).
// - 움직임 줄이기: 150ms 크로스페이드, 사각에서 커지지 않음(§8.1 SM1 줄이기).
// - hidesChrome: 이 라우트가 지금 가지의 맨 위면 알약이 내려가 숨는다(ChromeScope, §5.1).
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../app/shell.dart' show ChromeScope, PillAction;
import '../motion/motion.dart';
import 'covered_scope.dart';
import 'edge_swipe_back.dart';

const Duration kHeroFadeIn = Duration(milliseconds: 450);
const Duration kHeroFadeOut = Duration(milliseconds: 350);
const Duration kReducedFade = Duration(milliseconds: 150);

bool _reduceAt(NavigatorState? nav) {
  final c = nav?.context;
  if (c == null || !c.mounted) return false;
  return MediaQuery.maybeDisableAnimationsOf(c) ?? false;
}

/// HeroFadeRoute 몸통(명령형·페이지판 공통)
mixin _HeroFadeBody<R> on PageRoute<R>, EdgeBackRouteMixin<R> {
  bool get hidesChrome;
  ValueListenable<PillAction?>? get chromeAction;
  Rect? get sourceRect;
  Widget buildScreen(BuildContext context);

  @override
  bool get opaque => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => _reduceAt(navigator) ? kReducedFade : kHeroFadeIn;

  @override
  Duration get reverseTransitionDuration => _reduceAt(navigator) ? kReducedFade : kHeroFadeOut;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => nextRoute is PageRoute;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => CoveredScope(
        child: ChromeScope(hidesChrome: hidesChrome, action: chromeAction, child: Builder(builder: buildScreen)),
      );

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final gesture = navigator?.userGestureInProgress ?? false;
    final reduce = reduceMotion(context);
    final Animation<double> a = gesture || reduce ? animation : CurvedAnimation(parent: animation, curve: Ease.out, reverseCurve: Ease.out);
    Widget body = FadeTransition(opacity: a, child: child);
    final from = sourceRect;
    if (from != null && !reduce) body = _GrowFrom(animation: a, from: from, child: body);
    return EdgeSwipeBack(route: this, child: body);
  }
}

/// 명령형(V1·V2) — Navigator.of(context).push(HeroFadeRoute(...)). 부른 곳의 가지 Navigator에(Hero가 같은 Navigator 안에서만 날기 때문).
class HeroFadeRoute<R> extends PageRoute<R> with CoverRouteMixin<R>, EdgeBackRouteMixin<R>, _HeroFadeBody<R> {
  HeroFadeRoute({required this.builder, this.hidesChrome = false, this.sourceRect, this.chromeAction, super.settings});

  final WidgetBuilder builder;
  @override
  final bool hidesChrome;
  @override
  final Rect? sourceRect;
  @override
  final ValueListenable<PillAction?>? chromeAction;

  @override
  Widget buildScreen(BuildContext context) => builder(context);
}

/// go_router 페이지판(`/trips/:id` extra TripOpen.fromTicket — 티켓에서 연 여행 상세)
class HeroFadePage<R> extends Page<R> {
  const HeroFadePage({required this.child, this.hidesChrome = false, this.sourceRect, super.key, super.name, super.arguments});

  final Widget child;
  final bool hidesChrome;
  final Rect? sourceRect;

  @override
  Route<R> createRoute(BuildContext context) => _PageHeroFadeRoute<R>(this);
}

class _PageHeroFadeRoute<R> extends PageRoute<R> with CoverRouteMixin<R>, EdgeBackRouteMixin<R>, _HeroFadeBody<R> {
  _PageHeroFadeRoute(HeroFadePage<R> page) : super(settings: page);

  HeroFadePage<R> get _page => settings as HeroFadePage<R>;

  @override
  bool get hidesChrome => _page.hidesChrome;

  @override
  Rect? get sourceRect => _page.sourceRect;

  @override
  ValueListenable<PillAction?>? get chromeAction => null;

  @override
  Widget buildScreen(BuildContext context) => _page.child;
}

/// 페이지 전체가 sourceRect에서 화면 전체로 커짐(scale·translate 보간 + 반경 18 → 0)
class _GrowFrom extends StatelessWidget {
  const _GrowFrom({required this.animation, required this.from, required this.child});

  final Animation<double> animation;
  final Rect from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final full = Offset.zero & size;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0);
        if (t >= 1) return child!;
        final r = Rect.lerp(from, full, t)!;
        final sx = r.width / size.width;
        final sy = r.height / size.height;
        final m = Matrix4.identity()
          ..translateByDouble(r.left, r.top, 0, 1)
          ..scaleByDouble(sx, sy, 1, 1);
        return ClipRRect(
          clipper: _RectClip(r, 18 * (1 - t)),
          child: Transform(transform: m, child: child),
        );
      },
    );
  }
}

class _RectClip extends CustomClipper<RRect> {
  _RectClip(this.rect, this.radius);
  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_RectClip old) => old.rect != rect || old.radius != radius;
}
