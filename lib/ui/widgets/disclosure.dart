// 펼침(명세 §6.1 Disclosure): 머리 52(제목 body2Strong + chevron-down 20), 펼침 SizeTransition 250ms, 화살표 180°.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pressable.dart';

class Disclosure extends StatefulWidget {
  const Disclosure(this.title, {super.key, required this.child, this.initiallyOpen = false});

  final String title;
  final Widget child;
  final bool initiallyOpen;

  @override
  State<Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<Disclosure> with SingleTickerProviderStateMixin {
  late bool _open = widget.initiallyOpen;
  late final AnimationController _c = AnimationController(vsync: this, duration: Dur.base, value: _open ? 1 : 0);
  late final Animation<double> _curve = CurvedAnimation(parent: _c, curve: Ease.out);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (reduceMotion(context)) {
      _c.value = _open ? 1 : 0;
    } else if (_open) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          expanded: _open,
          child: Pressable(
            onTap: _toggle,
            scale: 0.99,
            semanticsLabel: widget.title,
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                child: Row(
                  children: [
                    Expanded(child: ExcludeSemantics(child: Text(widget.title, style: t.body2Strong.copyWith(color: c.text1)))),
                    AnimatedBuilder(
                      animation: _curve,
                      builder: (context, child) => Transform.rotate(angle: math.pi * _curve.value, child: child),
                      child: TripinIcon(TI.chevronDown, size: 20, color: c.text3),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizeTransition(sizeFactor: _curve, axisAlignment: -1, child: widget.child),
      ],
    );
  }
}
