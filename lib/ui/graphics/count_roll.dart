// 숫자 굴리기(명세 §6.2-7 CountRoll): 처음엔 그대로(0부터 세지 않는다). 값이 바뀌면 바뀐 자리만
// 새 숫자가 아래에서 12 올라오며 이전 숫자는 위로 빠짐(250ms Ease.out). 숫자는 오른쪽 맞춤(tabular).
// 움직임 줄이기면 바로 바뀜.
import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import '../theme/tripin_text.dart';

class CountRoll extends StatefulWidget {
  const CountRoll({super.key, required this.value, this.style, this.semanticsLabel});

  final int value;
  final TextStyle? style;
  final String? semanticsLabel;

  @override
  State<CountRoll> createState() => _CountRollState();
}

class _CountRollState extends State<CountRoll> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Dur.base, value: 1);
  late String _old = '${widget.value}';

  @override
  void didUpdateWidget(CountRoll old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      _old = '${old.value}';
      if (reduceMotion(context)) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final style = TripinText.tabular(base);
    final now = '${widget.value}';
    final n = now.length > _old.length ? now.length : _old.length;
    final a = _old.padLeft(n), b = now.padLeft(n);
    return Semantics(
      label: widget.semanticsLabel ?? now,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Ease.out.transform(_c.value);
          final done = _c.value >= 1;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < n; i++)
                if (done || a[i] == b[i])
                  if (b[i] == ' ') const SizedBox.shrink() else Text(b[i], style: style)
                else
                  ClipRect(
                    child: Stack(
                      children: [
                        // 자리 폭: 두 글자 중 넓은 쪽(공백이면 새 글자)
                        Visibility.maintain(visible: false, child: Text(b[i] == ' ' ? a[i] : b[i], style: style)),
                        if (a[i] != ' ')
                          Transform.translate(
                            offset: Offset(0, -12 * t),
                            child: Opacity(opacity: 1 - t, child: Text(a[i], style: style)),
                          ),
                        if (b[i] != ' ')
                          Transform.translate(
                            offset: Offset(0, 12 * (1 - t)),
                            child: Opacity(opacity: t, child: Text(b[i], style: style)),
                          ),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
