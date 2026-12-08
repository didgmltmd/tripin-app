// 당겨서 새로 고침(명세 §8.2 SM8 PinRefresh): RefreshIndicator(머티리얼 원)를 쓰지 않는다.
// 맨 위에서 당기면 위(topInset)에서 브랜드 핀 32가 내려오고(당긴 거리 × 0.5) 핀 위로 점선 루트가 늘어남.
// 문턱 72를 넘으면 핀이 한 번 4 튐 + Haptics.light. 놓으면 핀이 '톡' 꽂히고 물결 → 받는 동안 핀 옆 RouteLoader(m)
// → 끝나면 핀이 위로 빠짐(200ms). 받는 동안 내용은 56 내려가 자리를 비켜 준다.
// 움직임 줄이기: 핀 대신 점 세 개. child는 세로 스크롤(BouncingScrollPhysics 권장 — 맨 위에서 당길 수 있어야 함).
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../brand/logo.dart';
import '../graphics/pins.dart' show pinDropFrame;
import '../graphics/route_line.dart';
import '../graphics/route_loader.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import 'skeleton.dart' show WaitDots;

/// 당김 문턱
const double kPullThreshold = 72;

/// 받는 동안 내용이 내려가는 거리
const double kRefreshHold = 56;

class PinRefresh extends StatefulWidget {
  const PinRefresh({super.key, required this.onRefresh, required this.child, this.topInset = 0, this.enabled = true});

  final Future<void> Function() onRefresh;
  final Widget child;

  /// 핀이 나오는 위 끝(머리 줄 아래)
  final double topInset;
  final bool enabled;

  @override
  State<PinRefresh> createState() => _PinRefreshState();
}

class _PinRefreshState extends State<PinRefresh> with TickerProviderStateMixin {
  late final AnimationController _hold;
  late final AnimationController _bump;
  late final AnimationController _land;
  late final AnimationController _exit;
  double _pull = 0;
  bool _dragging = false;
  bool _armed = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _hold = AnimationController(vsync: this, upperBound: kRefreshHold + 20);
    _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
    _land = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    _hold.dispose();
    _bump.dispose();
    _land.dispose();
    _exit.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (!widget.enabled || n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollStartNotification) _dragging = n.dragDetails != null;
    if (n is ScrollUpdateNotification) {
      final pull = (n.metrics.minScrollExtent - n.metrics.pixels).clamp(0.0, 400.0);
      if (n.dragDetails == null && _dragging) {
        _dragging = false;
        _release();
      }
      if (pull != _pull && !_refreshing) setState(() => _pull = pull);
      if (_dragging && !_refreshing) {
        if (!_armed && pull >= kPullThreshold) {
          _armed = true;
          Haptics.light();
          if (!reduceMotion(context)) _bump.forward(from: 0);
        } else if (_armed && pull < kPullThreshold * 0.8) {
          _armed = false;
        }
      }
    }
    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0 && !_refreshing) {
      // 당김이 튕김 없이 끝에 막히는 물리(Clamping)에서도 문턱을 잴 수 있게
      setState(() => _pull = (_pull - n.overscroll).clamp(0.0, 400.0));
      if (!_armed && _pull >= kPullThreshold) {
        _armed = true;
        Haptics.light();
      }
    }
    if (n is ScrollEndNotification) {
      if (_dragging) {
        _dragging = false;
        _release();
      }
      if (!_refreshing && _pull != 0) setState(() => _pull = 0);
    }
    return false;
  }

  Future<void> _release() async {
    if (!_armed || _refreshing) {
      _armed = false;
      return;
    }
    _armed = false;
    setState(() => _refreshing = true);
    final reduce = reduceMotion(context);
    unawaited(_hold.springTo(kRefreshHold, Springs.soft, reduce: reduce));
    if (!reduce) unawaited(_land.forward(from: 0));
    try {
      await widget.onRefresh();
    } catch (_) {
      // 오류 알림은 부른 쪽(토스트)이
    }
    if (!mounted) return;
    if (!reduce) await _exit.forward(from: 0);
    if (!mounted) return;
    await _hold.animateTo(0, duration: reduce ? Duration.zero : Dur.exit, curve: Ease.out);
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      _pull = 0;
    });
    _exit.value = 0;
    _land.value = 0;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final reduce = reduceMotion(context);
    final showPin = _refreshing || _pull > 0;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _hold,
            builder: (context, child) => Transform.translate(offset: Offset(0, _hold.value), child: child),
            child: widget.child,
          ),
          if (showPin)
            Positioned(
              top: widget.topInset,
              left: 0,
              right: 0,
              height: 140,
              child: IgnorePointer(
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_bump, _land, _exit]),
                    builder: (context, _) => reduce ? _dots(c) : _pin(c),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dots(TripinColors c) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Opacity(
            opacity: _refreshing ? 1 : (_pull / kPullThreshold).clamp(0.0, 1.0),
            child: WaitDots(color: c.text3, semanticsLabel: _refreshing ? '새로 고치는 중' : null),
          ),
        ),
      );

  Widget _pin(TripinColors c) {
    const w = 32.0, h = 40.0;
    double tipY;
    double sx = 1, sy = 1;
    if (_refreshing) {
      tipY = kRefreshHold - 6;
      final f = pinDropFrame(_land.value * 900 + 200);
      if (f != null) {
        sx = f.sx;
        sy = f.sy;
      }
      tipY -= _exit.value * (tipY + 20);
    } else {
      tipY = _pull * 0.5;
      // 문턱 넘을 때 4 튐
      tipY -= 4 * (1 - (2 * _bump.value - 1).abs()) * (_bump.isAnimating ? 1 : 0);
    }
    final routeLen = (tipY - h).clamp(0.0, 200.0);
    return Stack(
      children: [
        if (routeLen > 4)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: routeLen,
            child: LayoutBuilder(
              builder: (context, box) => RouteLine(
                points: [Offset(box.maxWidth / 2, 0), Offset(box.maxWidth / 2, routeLen)],
                curve: 0,
                width: 2.5,
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: tipY - h,
          height: h,
          child: Center(
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(sx, sy, 1),
              child: const BrandPin(size: w),
            ),
          ),
        ),
        if (_refreshing && _exit.value == 0)
          Positioned(
            top: tipY - 34,
            left: 0,
            right: 0,
            child: const Center(
              child: Padding(padding: EdgeInsets.only(left: 160), child: RouteLoader(label: '새로 고치는 중')),
            ),
          ),
      ],
    );
  }
}
