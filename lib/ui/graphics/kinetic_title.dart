// 움직이는 제목(명세 §6.2-7 KineticTitle, 웹 ui/motion/kinetic-title.tsx): 낱말마다 가림 상자 안에서 아래 100% → 0(Springs.enter),
// step(40ms) 간격(상한 8). '\n'은 줄바꿈(연출 있든 없든 같은 곳에서 끊김). 움직임 줄이기·play=false면 그냥 글자.
import 'package:flutter/widgets.dart';

import '../motion/motion.dart';

class KineticTitle extends StatefulWidget {
  const KineticTitle(
    this.text, {
    super.key,
    this.style,
    this.play = false,
    this.delay = Duration.zero,
    this.step = const Duration(milliseconds: 40),
    this.textAlign = TextAlign.start,
  });

  final String text;
  final TextStyle? style;
  final bool play;
  final Duration delay;
  final Duration step;
  final TextAlign textAlign;

  @override
  State<KineticTitle> createState() => _KineticTitleState();
}

class _KineticTitleState extends State<KineticTitle> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  static final _enter = SpringCurve(Springs.enter);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || !widget.play || reduceMotion(context)) return;
    final words = widget.text.split(RegExp(r'\s+')).length;
    final total = widget.delay + Stagger.of(words, step: widget.step) + _enter.duration;
    _c = AnimationController(vsync: this, duration: total)
      ..addStatusListener((s) {
        // 끝나면 낱말 상자 대신 그냥 글자 하나로(줄바꿈·찾기·읽기가 같아짐)
        if (s == AnimationStatus.completed && mounted) setState(() {});
      })
      ..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  double _p(int i) {
    final c = _c!;
    final now = c.value * c.duration!.inMicroseconds;
    final start = (widget.delay + Stagger.of(i, step: widget.step)).inMicroseconds;
    if (now <= start) return 0;
    return _enter.transform(((now - start) / _enter.duration.inMicroseconds).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final c = _c;
    final plain = Text(widget.text, style: style, textAlign: widget.textAlign);
    if (c == null || c.isCompleted) return Semantics(header: true, child: plain);
    final lines = widget.text.split('\n');
    final align = switch (widget.textAlign) {
      TextAlign.center => WrapAlignment.center,
      TextAlign.right || TextAlign.end => WrapAlignment.end,
      _ => WrapAlignment.start,
    };
    final space = TextPainter(text: TextSpan(text: ' ', style: style), textDirection: TextDirection.ltr)..layout();
    final gap = space.width;
    space.dispose();
    return Semantics(
      header: true,
      label: widget.text,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: c,
        builder: (context, _) {
          var i = 0;
          return Column(
            crossAxisAlignment: widget.textAlign == TextAlign.center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final line in lines)
                Wrap(
                  alignment: align,
                  spacing: gap,
                  children: [
                    for (final w in line.split(' ').where((w) => w.isNotEmpty))
                      ClipRect(
                        child: Builder(builder: (context) {
                          final p = _p(i++);
                          return FractionalTranslation(translation: Offset(0, 1 - p), child: Text(w, style: style));
                        }),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
