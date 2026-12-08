// 누름 반응 하나(명세 §6.1 Pressable, §8.3). 앱의 모든 누르는 것은 이것을 거친다(머티리얼 잉크 없음).
// - 손이 닿는 순간 80ms에 scale(Ease.out), 떼면 Springs.pop으로 1.
// - 꾹 누름 350ms(고정), 10pt 넘게 움직이면 취소. 스크롤이 이기면 반응도 풀림.
// - 비활성이면 반응·햅틱 없음. tapHaptic 기본값은 없다(§8.4 — 화면 작업자는 §7 표에 적힌 곳에만 켠다).
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../motion/motion.dart';

const kLongPressHold = Duration(milliseconds: 350);
const kLongPressSlop = 10.0;

class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.tapHaptic,
    this.enabled = true,
    this.semanticsLabel,
    this.button = true,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final Haptic? tapHaptic;
  final bool enabled;
  final String? semanticsLabel;
  final bool button;
  final HitTestBehavior behavior;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: 1, lowerBound: 0, upperBound: 2);
  Offset? _down;
  bool _moved = false;

  bool get _live => widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  // 움직임 줄이기 값은 의존이 바뀔 때만 읽어 둔다(인식기가 dispose 도중 취소를 알려도 context를 건드리지 않게)
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = reduceMotion(context);
  }

  void _press() {
    if (!_live) return;
    if (_reduce) {
      _c.value = widget.scale;
      return;
    }
    _c.animateTo(widget.scale, duration: const Duration(milliseconds: 80), curve: Ease.out);
  }

  void _release() {
    if (_c.value == 1) return;
    if (_reduce) {
      _c.animateTo(1, duration: const Duration(milliseconds: 100));
      return;
    }
    _c.springTo(1, Springs.pop);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = _live;
    final gestures = <Type, GestureRecognizerFactory>{
      if (live && widget.onTap != null)
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          () => TapGestureRecognizer(debugOwner: this),
          (r) => r
            ..onTap = _onTap
            ..onTapCancel = _release,
        ),
      if (live && widget.onLongPress != null)
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(duration: kLongPressHold, debugOwner: this),
          (r) => r
            ..onLongPress = _onLongPress
            ..onLongPressEnd = ((_) => _release())
            ..onLongPressCancel = _release,
        ),
    };
    return Semantics(
      button: widget.button && live,
      enabled: widget.enabled,
      label: widget.semanticsLabel,
      onTap: live && widget.onTap != null ? _onTap : null,
      onLongPress: live && widget.onLongPress != null ? _onLongPress : null,
      child: Listener(
        behavior: widget.behavior,
        onPointerDown: (e) {
          if (!live) return;
          _down = e.position;
          _moved = false;
          _press();
        },
        onPointerMove: (e) {
          final d = _down;
          if (d != null && (e.position - d).distance > kLongPressSlop) {
            _moved = true;
            _release();
          }
        },
        onPointerUp: (_) {
          _down = null;
          _release();
        },
        onPointerCancel: (_) {
          _down = null;
          _release();
        },
        child: RawGestureDetector(
          gestures: gestures,
          behavior: widget.behavior,
          excludeFromSemantics: true,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) => Transform.scale(scale: _c.value, child: child),
            child: widget.child,
          ),
        ),
      ),
    );
  }

  void _onTap() {
    if (!_live) return;
    final h = widget.tapHaptic;
    if (h != null) Haptics.fire(h);
    widget.onTap?.call();
  }

  void _onLongPress() {
    if (!_live || _moved) return;
    widget.onLongPress?.call();
  }
}
