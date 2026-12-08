// 떠 있는 시트(명세 §5.4 AppSheet, O18). 모든 시트의 공통 틀(FloatingSheetRoute)도 여기 있다 — PillSheet·ConfirmSheet·PromptSheet가 씀.
// - 모양: 폭 = 화면 − 32(x 16), 아래 끝 = 알약 아래 끝(화면 높이 − 아래 안전 영역 − 8, 844 → 802), 위 모서리 28·아래 모서리 32,
//   raised + shadow2(다크는 1pt line 테두리), 손잡이 36×4(위 8), 제목 title2(위 20, 옆 20), 바닥 footer(CtaBar) 고정(안전 영역을 더하지 않음).
//   예외: fraction ≥ 0.9(플레이어)만 화면 끝에 붙는 판(폭 전체, 아래 끝 = 화면 끝, 위 모서리 28).
//   화면 끝 판은 면만 화면 끝까지 칠하고, 본문은 아래 안전 영역(홈 표시줄) 위에서 끝난다 — 틀이 본문에서 뺀다(모든 화면 끝 시트 공통,
//   본문·바닥 줄이 따로 더하지 않음 = 떠 있는 시트와 같은 InFloatingSheet 규칙). 키보드가 있으면 키보드 위가 끝이라 빼지 않는다.
// - 높이: SheetHeight.fixed(px) · .fraction(f)(= f × maxSheetH, 화면 끝 판은 f × (화면 높이 − 위 안전 영역 − 12)) · .content(확인·입력 시트).
//   키보드가 없을 때 시트마다 고정. 실제 높이 = min(지정 높이, 아래 끝 − (위 안전 영역 + 12)).
// - 키보드(§5.4): 키보드가 있으면 아래 끝 = 키보드 위 − 8, 실제 높이 = min(지정, 키보드 위 − 8 − (위 안전 영역 + 12)). 넘치면 본문만 스크롤.
// - 열림: 알약 자리에서 위로 자라 올라옴(SM9 문법, 420ms Ease.out — 라우트라 시간 곡선, 위 모서리 32 → 28). 알약이 숨은 화면이면 아래 끝에서.
//   내용은 120ms 뒤 페이드. 닫힘 300ms 거꾸로. 움직임 줄이기: 150ms 페이드.
// - 닫기: 아래로 끌기(손잡이·머리는 언제나, 본문은 맨 위에서 아래로 끌 때만) · 바깥 누름 · 안드로이드 뒤로 · (showClose) ×.
//   끌기는 손가락을 따라가고 30% 또는 500pt/s 넘으면 닫힘.
// - 시트는 루트 Navigator에 띄운다(알약을 덮음). 열릴 때 햅틱 없음(§8.4).
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../app/shell.dart' show ChromeController;
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/cta_bar.dart';
import '../widgets/icon_btn.dart';

enum _HK { fixed, fraction, content }

/// 시트 높이 규칙
class SheetHeight {
  /// 고정 px(예: A2 460, P6 540)
  const SheetHeight.fixed(double px)
      : _k = _HK.fixed,
        _v = px;

  /// maxSheetH의 비율(0.9 이상이면 화면 끝에 붙는 판)
  const SheetHeight.fraction(double f)
      : _k = _HK.fraction,
        _v = f;

  /// 내용 높이(확인·입력 시트 — 구성이 고정이라 출렁이지 않음)
  const SheetHeight.content()
      : _k = _HK.content,
        _v = 0;

  final _HK _k;
  final double _v;

  /// 화면 끝에 붙는 판인지(fraction ≥ 0.9)
  bool get isEdge => _k == _HK.fraction && _v >= 0.9;
  bool get isContent => _k == _HK.content;

  @override
  String toString() => 'SheetHeight(${_k.name} $_v)';
}

/// 시트 자리 계산(화면 크기·안전 영역·키보드)
@immutable
class SheetGeometry {
  const SheetGeometry._({
    required this.screen,
    required this.left,
    required this.width,
    required this.bottom,
    required this.top,
    required this.maxSheetH,
    required this.keyboard,
  });

  factory SheetGeometry.of(MediaQueryData mq) {
    final kb = mq.viewInsets.bottom;
    final restBottom = mq.size.height - mq.padding.bottom - T.pillGap;
    final bottom = kb > 0 ? mq.size.height - kb - T.pillGap : restBottom;
    final top = mq.padding.top + T.s3;
    return SheetGeometry._(
      screen: mq.size,
      left: 16,
      width: mq.size.width - 32,
      bottom: bottom,
      top: top,
      maxSheetH: restBottom - top,
      keyboard: kb,
    );
  }

  final Size screen;
  final double left;
  final double width;

  /// 떠 있는 시트 아래 끝 y(키보드가 있으면 키보드 위 − 8)
  final double bottom;

  /// 시트 위 끝의 한계 y(위 안전 영역 + 12)
  final double top;

  /// 키보드가 없을 때의 최대 높이(844 → 743, R2 = 이 값)
  final double maxSheetH;
  final double keyboard;

  /// 지금 쓸 수 있는 높이(키보드 반영)
  double get available => math.max(0, bottom - top);

  /// 화면 끝 판의 본문이 아래에서 비워 둘 높이(아래 안전 영역 — 홈 표시줄 34). 떠 있는 시트·키보드가 있을 때는 0.
  double edgeBodyInset(SheetHeight h, double safeBottom) => h.isEdge && keyboard <= 0 ? safeBottom : 0;

  /// 지정 높이 → 실제 높이(content면 null = 내용대로, 상한은 available)
  double? heightFor(SheetHeight h) {
    switch (h._k) {
      case _HK.fixed:
        return math.min(h._v, available);
      case _HK.fraction:
        if (h.isEdge) {
          final edgeMax = screen.height - top;
          return math.min(h._v * edgeMax, math.max(0, screen.height - keyboard - top));
        }
        return math.min(h._v * maxSheetH, available);
      case _HK.content:
        return null;
    }
  }
}

/// 키보드가 없을 때의 시트 최대 높이(844 → 743). R2·PillSheet 높이에 씀.
double maxSheetHeight(BuildContext context) => SheetGeometry.of(MediaQuery.of(context)).maxSheetH;

/// 시트 안의 '닫기' 요청 묶음(끌기·바깥·×가 같은 길로)
class SheetScope extends InheritedWidget {
  const SheetScope({super.key, required this.route, required super.child});

  final FloatingSheetRoute<Object?> route;

  static FloatingSheetRoute<Object?>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetScope>()?.route;

  /// 이 시트를 결과와 함께 닫는다(이미 닫히는 중이면 아무것도 안 함)
  static void close<R>(BuildContext context, [R? result]) {
    final r = maybeOf(context);
    if (r == null) return;
    r.closeWith(result);
  }

  @override
  bool updateShouldNotify(SheetScope old) => old.route != route;
}

/// 모든 시트의 라우트(PopupRoute). 화면 작업자는 직접 쓰지 않고 showAppSheet·showPillSheet·showConfirmSheet·showPromptSheet를 쓴다.
class FloatingSheetRoute<R> extends PopupRoute<R> {
  FloatingSheetRoute({
    required this.builder,
    required this.height,
    required Color backdrop,
    this.from,
    this.fromRadius = T.rPill,
    this.fromPill = true,
    this.dismissible = true,
    this.fadeContent = true,
    String? semanticsLabel,
    super.settings,
  })  : _backdrop = backdrop,
        _label = semanticsLabel;

  /// 시트 안(손잡이 아래부터)을 그린다
  final WidgetBuilder builder;
  final SheetHeight height;

  /// 연 사각(전역). null이면 알약 자리(알약이 숨었으면 아래 끝)에서
  final Rect? from;
  final double fromRadius;

  /// from이 없을 때 알약 자리에서 자랄지(PillSheet·AppSheet 기본 true)
  final bool fromPill;

  /// 바깥 누름·끌기로 닫힘
  final bool dismissible;

  /// 열 때 내용을 120ms 뒤 페이드(PillSheet는 알약 변신을 직접 그려 false)
  final bool fadeContent;

  final Color _backdrop;
  final String? _label;

  /// 열 때 알약이 보였는지(PillSheet 변신·자라는 자리)
  late final bool pillWasVisible = ChromeController.instance.pillVisible;

  bool get _reduce {
    final c = navigator?.context;
    if (c == null || !c.mounted) return false;
    return MediaQuery.maybeDisableAnimationsOf(c) ?? false;
  }

  @override
  Color? get barrierColor => _backdrop;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => _label ?? '닫기';

  @override
  Duration get transitionDuration => _reduce ? Dur.fast : const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => _reduce ? Dur.fast : const Duration(milliseconds: 300);

  @override
  bool get maintainState => true;

  bool _closing = false;

  /// 결과와 함께 닫는다(두 번 불려도 한 번만)
  void closeWith(Object? result) {
    if (_closing || !isActive) return;
    _closing = true;
    final nav = navigator;
    if (nav == null) return;
    if (isCurrent) {
      nav.pop(result);
    } else {
      // 위에 다른 시트가 있으면 이 시트만 뺀다
      nav.removeRoute(this, result as R?);
    }
  }

  @override
  bool didPop(R? result) {
    _closing = true;
    return super.didPop(result);
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      SheetScope(route: this, child: _SheetFrame(route: this));

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => child;
}

class _SheetFrame extends StatefulWidget {
  const _SheetFrame({required this.route});
  final FloatingSheetRoute<Object?> route;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _back;

  @override
  void initState() {
    super.initState();
    _back = AnimationController.unbounded(vsync: this)..addListener(_onBack);
  }
  double _drag = 0;
  double _sheetH = 1;
  bool _dragging = false;

  void _onBack() => setState(() => _drag = _back.value);

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _dragUpdate(double dy) {
    if (!widget.route.dismissible) return;
    _back.stop();
    setState(() {
      _dragging = true;
      _drag = math.max(0, _drag + dy);
    });
  }

  void _dragEnd(double velocity) {
    if (!_dragging) return;
    _dragging = false;
    final close = _drag > _sheetH * 0.3 || velocity > 500;
    // PopScope(canPop: false)(예: 확인 시트가 기다리는 중)면 끌어도 닫히지 않는다
    final guarded = widget.route.popDisposition == RoutePopDisposition.doNotPop;
    if (close && widget.route.dismissible && !guarded) {
      widget.route.closeWith(null);
      return;
    }
    _back.value = _drag;
    if (reduceMotion(context)) {
      _back.animateTo(0, duration: const Duration(milliseconds: 100));
    } else {
      _back.springTo(0, Springs.soft);
    }
  }

  // 본문 스크롤이 맨 위에서 아래로 끌릴 때(ClampingScrollPhysics의 overscroll)만 시트가 따라간다
  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) {
      _dragUpdate(-n.overscroll);
    } else if (n is ScrollUpdateNotification && n.dragDetails != null && _drag > 0) {
      final d = n.scrollDelta ?? 0;
      // 시트가 내려가 있는 동안 위로 끌면 시트도 함께 올라간다
      if (d > 0) _dragUpdate(-d);
    } else if (n is ScrollEndNotification) {
      _dragEnd(n.dragDetails?.velocity.pixelsPerSecond.dy ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final mq = MediaQuery.of(context);
    final geo = SheetGeometry.of(mq);
    final c = TripinColors.of(context);
    final reduce = reduceMotion(context);
    final edge = route.height.isEdge;
    final fixedH = geo.heightFor(route.height);
    final anim = route.animation!;

    Widget content = DefaultTextStyle(
      style: TripinText.of(context).body1.copyWith(color: c.text1),
      child: Builder(builder: route.builder),
    );
    content = MediaQuery.removePadding(
      context: context,
      removeTop: true,
      removeBottom: true,
      child: MediaQuery.removeViewInsets(context: context, removeBottom: true, child: content),
    );
    // 본문·CtaBar는 아래 안전 영역을 더하지 않는다(떠 있는 시트는 알약 자리 위에서 끝나고, 화면 끝 판은 틀이 아래에서 뺌)
    content = InFloatingSheet(child: content);
    final double safeBottom = geo.edgeBodyInset(route.height, mq.padding.bottom);
    if (safeBottom > 0) content = Padding(padding: EdgeInsets.only(bottom: safeBottom), child: content);
    content = NotificationListener<ScrollNotification>(onNotification: _onScroll, child: content);
    // 손잡이 36×4(위 8) — 손잡이·머리 줄 끌기는 SheetDragArea가 받는다(언제나)
    // passthrough: 고정 높이면 내용이 그 높이를 채우고, 내용 높이 시트면 Stack이 내용 크기로 줄어든다
    content = Stack(
      fit: StackFit.passthrough,
      children: [
        content,
        Positioned(
          top: T.s2,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: c.lineStrong, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
        ),
      ],
    );
    content = _SheetDrag(state: this, child: content);

    final double topR = T.rSheetTop;
    final double bottomR = edge ? 0 : T.rPill;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(topR),
      topRight: Radius.circular(topR),
      bottomLeft: Radius.circular(bottomR),
      bottomRight: Radius.circular(bottomR),
    );

    // 자리
    final double left = edge ? 0 : geo.left;
    final double width = edge ? geo.screen.width : geo.width;
    final double bottom = edge ? geo.screen.height - geo.keyboard : geo.bottom;

    Widget box;
    if (fixedH != null) {
      _sheetH = fixedH;
      box = SizedBox(height: fixedH, width: width, child: content);
    } else {
      box = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: geo.available, minWidth: width, maxWidth: width),
        child: _MeasureHeight(onHeight: (h) => _sheetH = h, child: content),
      );
    }

    // 시작 사각(전역)
    final pillVisible = route.pillWasVisible;
    Rect? start = route.from;
    double startR = route.fromRadius;
    if (start == null && route.fromPill && pillVisible) {
      start = Rect.fromLTWH(16, geo.screen.height - mq.padding.bottom - T.pillGap - T.tabBar, geo.width, T.tabBar);
      startR = T.rPill;
    }
    start ??= Rect.fromLTWH(left, bottom, width, 0);

    final curved = CurvedAnimation(parent: anim, curve: Ease.out, reverseCurve: Ease.out);
    final contentFade = CurvedAnimation(parent: anim, curve: const Interval(120 / 420, 1, curve: Ease.out), reverseCurve: Ease.out);

    final sheet = AnimatedBuilder(
      animation: anim,
      child: box,
      builder: (context, child) {
        if (reduce) {
          return FadeTransition(opacity: anim, child: _Surface(radius: radius, colors: c, child: child!));
        }
        if (edge) {
          final h = fixedH ?? _sheetH;
          return Transform.translate(
            offset: Offset(0, (1 - curved.value) * h),
            child: _Surface(radius: radius, colors: c, child: child!),
          );
        }
        final t = curved.value;
        if (t >= 1) return _Surface(radius: radius, colors: c, child: child!);
        return _Reveal(
          t: t,
          start: start!,
          startRadius: startR,
          left: left,
          bottom: bottom,
          topRadius: topR,
          bottomRadius: bottomR,
          colors: c,
          child: route.fadeContent ? FadeTransition(opacity: contentFade, child: child) : child!,
        );
      },
    );

    return Stack(
      children: [
        Positioned(
          left: left,
          width: width,
          bottom: geo.screen.height - bottom,
          child: Transform.translate(offset: Offset(0, _drag), child: sheet),
        ),
      ],
    );
  }
}

/// 손잡이·머리 줄(위 64) 끌기는 언제나 시트 것
class _SheetDrag extends StatelessWidget {
  const _SheetDrag({required this.state, required this.child});
  final _SheetFrameState state;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: T.s6,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragUpdate: (d) => state._dragUpdate(d.delta.dy),
              onVerticalDragEnd: (d) => state._dragEnd(d.velocity.pixelsPerSecond.dy),
              onVerticalDragCancel: () => state._dragEnd(0),
            ),
          ),
        ],
      );
}

/// 머리 줄 끌기(제목 줄에 둔다 — 시트 틀이 손잡이 띠 24를 따로 받음)
class SheetDragArea extends StatelessWidget {
  const SheetDragArea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_SheetFrameState>();
    if (state == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (d) => state._dragUpdate(d.delta.dy),
      onVerticalDragEnd: (d) => state._dragEnd(d.velocity.pixelsPerSecond.dy),
      onVerticalDragCancel: () => state._dragEnd(0),
      child: child,
    );
  }
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onHeight, super.child});
  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasure(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure renderObject) => renderObject.onHeight = onHeight;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onHeight);
  ValueChanged<double> onHeight;

  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }
}

/// 다 열린 시트 면(바탕 + 그림자 + 모서리 자르기)
class _Surface extends StatelessWidget {
  const _Surface({required this.radius, required this.colors, required this.child});
  final BorderRadius radius;
  final TripinColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: colors.raised, borderRadius: radius, boxShadow: colors.shadow2, border: colors.outline),
        child: ClipRRect(borderRadius: radius, child: child),
      );
}

/// 열리는 중: 시작 사각(전역)에서 시트 사각으로 자라는 면(윗변만 올라감 — 알약 자리에서 열면). 내용은 그 면 안에서만 보인다.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.t,
    required this.start,
    required this.startRadius,
    required this.left,
    required this.bottom,
    required this.topRadius,
    required this.bottomRadius,
    required this.colors,
    required this.child,
  });

  final double t;
  final Rect start;
  final double startRadius;
  final double left;
  final double bottom;
  final double topRadius;
  final double bottomRadius;
  final TripinColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final geo = _RevealGeo(t, start, startRadius, left, bottom, topRadius, bottomRadius);
    return CustomPaint(
      painter: _RevealPainter(geo, colors),
      child: ClipPath(clipper: _RevealClip(geo), child: child),
    );
  }
}

class _RevealGeo {
  const _RevealGeo(this.t, this.start, this.startRadius, this.left, this.bottom, this.topRadius, this.bottomRadius);
  final double t;
  final Rect start;
  final double startRadius;
  final double left;
  final double bottom;
  final double topRadius;
  final double bottomRadius;

  RRect rrectFor(Size size) {
    final full = Offset.zero & size;
    final origin = Offset(left, bottom - size.height);
    final s = start.shift(-origin);
    final r = Rect.lerp(s, full, t)!;
    final cap = math.min(r.width, r.height) / 2;
    final tr = math.min(_lerp(startRadius, topRadius, t), cap);
    final br = math.min(_lerp(startRadius, bottomRadius, t), cap);
    return RRect.fromRectAndCorners(
      r,
      topLeft: Radius.circular(tr),
      topRight: Radius.circular(tr),
      bottomLeft: Radius.circular(br),
      bottomRight: Radius.circular(br),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  bool same(_RevealGeo o) =>
      o.t == t && o.start == start && o.left == left && o.bottom == bottom && o.startRadius == startRadius;
}

class _RevealClip extends CustomClipper<Path> {
  _RevealClip(this.geo);
  final _RevealGeo geo;

  @override
  Path getClip(Size size) => Path()..addRRect(geo.rrectFor(size));

  @override
  bool shouldReclip(_RevealClip old) => !old.geo.same(geo);
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.geo, this.colors);
  final _RevealGeo geo;
  final TripinColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = geo.rrectFor(size);
    for (final s in colors.shadow2) {
      canvas.drawRRect(rr.shift(s.offset).inflate(s.spreadRadius), s.toPaint());
    }
    canvas.drawRRect(rr, Paint()..color = colors.raised);
    if (colors.isDark) {
      canvas.drawRRect(
        rr.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = colors.line,
      );
    }
  }

  @override
  bool shouldRepaint(_RevealPainter old) => !old.geo.same(geo) || old.colors != colors;
}

// ---------------------------------------------------------------------------
// AppSheet
// ---------------------------------------------------------------------------

/// 시트 머리(손잡이 띠 아래): 제목 title2(위 20, 옆 20) + (showClose) 오른쪽 위 close 44. 끌기로 닫힘.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.showClose = false, this.trailing});

  final String title;
  final bool showClose;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return SheetDragArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(T.s5, T.s5, showClose || trailing != null ? T.s2 : T.s5, T.s3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: t.title2.copyWith(color: c.text1), maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
            ?trailing,
            if (showClose)
              TIconButton(TI.close, label: '닫기', onPressed: () => SheetScope.close<Object?>(context)),
          ],
        ),
      ),
    );
  }
}

/// AppSheet(§5.4). body는 넘치면 스크롤(scrollBody: false면 본문이 스스로 스크롤 — ClampingScrollPhysics를 쓰면 맨 위 끌기가 시트로 감).
/// footer는 바닥 고정(CtaBar 권장 — 시트 안에서는 안전 영역을 더하지 않음).
Future<R?> showAppSheet<R>(
  BuildContext context, {
  required String title,
  required WidgetBuilder body,
  Widget? footer,
  SheetHeight height = const SheetHeight.fraction(0.6),
  bool showClose = false,
  bool scrollBody = true,
  Rect? from,
  double fromRadius = T.rPill,
  bool dismissible = true,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  final route = FloatingSheetRoute<R>(
    height: height,
    backdrop: c.backdrop,
    from: from,
    fromRadius: fromRadius,
    dismissible: dismissible,
    semanticsLabel: title,
    builder: (context) => AppSheetBody(
      title: title,
      showClose: showClose,
      scrollBody: scrollBody,
      content: height.isContent,
      footer: footer,
      body: body,
    ),
  );
  return nav.push<R>(route);
}

/// 떠 있는 시트를 직접 그린다(시트 안 상태를 한 위젯이 가져야 할 때 — 예: 로그인 시트의 입력 상태).
/// builder는 보통 AppSheetBody를 돌려준다. 모양·높이·키보드·끌기 규칙은 showAppSheet와 같다.
Future<R?> showSheet<R>(
  BuildContext context, {
  required SheetHeight height,
  required WidgetBuilder builder,
  String? semanticsLabel,
  Rect? from,
  double fromRadius = T.rPill,
  bool dismissible = true,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  return nav.push<R>(
    FloatingSheetRoute<R>(
      height: height,
      backdrop: c.backdrop,
      from: from,
      fromRadius: fromRadius,
      dismissible: dismissible,
      semanticsLabel: semanticsLabel,
      builder: builder,
    ),
  );
}

/// AppSheet 안 배치(머리 + 본문 + 바닥). ConfirmSheet·PromptSheet·W 화면의 시트가 같은 꼴을 쓰고 싶을 때.
class AppSheetBody extends StatelessWidget {
  const AppSheetBody({
    super.key,
    required this.title,
    required this.body,
    this.footer,
    this.showClose = false,
    this.scrollBody = true,
    this.content = false,
  });

  final String title;
  final WidgetBuilder body;
  final Widget? footer;
  final bool showClose;
  final bool scrollBody;

  /// 내용 높이 시트(Column이 줄어듦)
  final bool content;

  @override
  Widget build(BuildContext context) {
    Widget b = Builder(builder: body);
    if (scrollBody) {
      b = SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: T.s3),
        child: b,
      );
    }
    return Column(
      mainAxisSize: content ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(title: title, showClose: showClose),
        if (content) Flexible(child: b) else Expanded(child: b),
        ?footer,
      ],
    );
  }
}

/// 열린 시트·메뉴(루트 PopupRoute)를 모두 닫는다(애니메이션 없이). 로그아웃·딥링크가 씀.
void closeAllSheets(BuildContext context) {
  final nav = Navigator.of(context, rootNavigator: true);
  nav.popUntil((r) => r is! PopupRoute);
}

/// 드래그 시작 거리(시험용으로 노출)
const double kSheetDragSlop = kTouchSlop;
