// 전광판 글자 칸(명세 §6.2-7 SplitFlap, 웹 ui/motion/split-flap.tsx).
// - 처음(play): 숫자·라틴 글자 칸은 빈 칸에서 제 글자로 **한 번** 넘어간다(위 반쪽이 접혀 내려감 250ms, 칸마다 step(80ms) 늦게, 왼쪽부터).
// - 값이 바뀌면 **바뀐 칸만** 같은 방식. 중간 글자 금지(웹 D-day 'Q_03' 교훈) — 옛 글자 → 새 글자, 그 사이 다른 글자를 거치지 않는다.
// - '-' 같은 넘기지 않는 글자는 바로 바뀐다. 움직임 줄이기면 바로 제 글자.
// - 칸마다 햅틱은 부른 쪽이 onFlip으로 켤 때만(HapticRun 최대 3).
// tone: board(잉크 판, 칸 사이 2, 가운데 가름 줄) · plain(판 없이 글자만).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

enum SplitFlapTone { board, plain }

bool _flips(String ch) => RegExp(r'[0-9A-Za-z]').hasMatch(ch);

/// 넘기기 전 빈 칸
const _blank = '';

class SplitFlap extends StatefulWidget {
  const SplitFlap({
    super.key,
    required this.value,
    this.play = false,
    this.delay = Duration.zero,
    this.style,
    this.tone = SplitFlapTone.board,
    this.semanticsLabel,
    this.step = const Duration(milliseconds: 80),
    this.onFlip,
  });

  final String value;
  final bool play;
  final Duration delay;
  final TextStyle? style;
  final SplitFlapTone tone;
  final String? semanticsLabel;

  /// 칸 간격(전광판 80ms, F4 코드 60ms)
  final Duration step;

  /// 칸 하나가 넘어가기 시작할 때(햅틱은 부른 쪽이)
  final ValueChanged<int>? onFlip;

  /// 칸 하나가 넘어가는 시간
  static const flip = Duration(milliseconds: 250);

  @override
  State<SplitFlap> createState() => _SplitFlapState();
}

class _SplitFlapState extends State<SplitFlap> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: 1);
  List<String> _from = const [];
  List<String> _to = const [];
  List<int> _order = const [];
  Duration _lead = Duration.zero;
  final Set<int> _fired = {};
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final to = widget.value.split('');
    if (widget.play && !reduceMotion(context)) {
      _start([for (final ch in to) _flips(ch) ? _blank : ch], to, widget.delay);
    } else {
      _from = to;
      _to = to;
      _order = List.filled(to.length, 0);
    }
  }

  @override
  void didUpdateWidget(SplitFlap old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    final to = widget.value.split('');
    if (reduceMotion(context)) {
      _c.value = 1;
      setState(() {
        _from = to;
        _to = to;
        _order = List.filled(to.length, 0);
      });
      return;
    }
    // 지금 보이는 끝 글자에서 출발(도중에 바뀌어도 중간 글자 없이 옛 값 → 새 값)
    final prev = _to;
    _start([for (var i = 0; i < to.length; i++) i < prev.length ? prev[i] : _blank], to, Duration.zero);
  }

  void _start(List<String> from, List<String> to, Duration lead) {
    var k = 0;
    final order = [for (var i = 0; i < to.length; i++) (from[i] == to[i] || !_flips(to[i])) ? 0 : ++k];
    setState(() {
      _from = from;
      _to = to;
      _order = order;
      _lead = lead;
      _fired.clear();
    });
    if (k == 0) {
      _c.value = 1;
      return;
    }
    _c.duration = lead + widget.step * (k - 1) + SplitFlap.flip;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // 칸 i의 진행(0~1). 차례가 없는 칸은 1.
  double _p(int i) {
    final o = _order[i];
    if (o == 0 || _c.value >= 1) return 1;
    final total = _c.duration!.inMicroseconds;
    final now = _c.value * total;
    final start = (_lead + widget.step * (o - 1)).inMicroseconds;
    if (now >= start && !_fired.contains(i)) {
      _fired.add(i);
      final cb = widget.onFlip;
      if (cb != null) WidgetsBinding.instance.addPostFrameCallback((_) => cb(i));
    }
    return ((now - start) / SplitFlap.flip.inMicroseconds).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final board = widget.tone == SplitFlapTone.board;
    final style = TripinText.tabular(base).copyWith(color: board ? c.onInk : (base.color ?? c.text1));
    final fs = style.fontSize ?? 17;
    return Semantics(
      label: widget.semanticsLabel ?? widget.value,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _to.length; i++) ...[
              if (i > 0 && board) const SizedBox(width: 2),
              _FlapCell(
                from: _from[i],
                to: _to[i],
                p: _p(i),
                style: style,
                board: board,
                ink: c.ink,
                divider: c.bg,
                fontSize: fs,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FlapCell extends StatelessWidget {
  const _FlapCell({
    required this.from,
    required this.to,
    required this.p,
    required this.style,
    required this.board,
    required this.ink,
    required this.divider,
    required this.fontSize,
  });

  final String from, to;
  final double p;
  final TextStyle style;
  final bool board;
  final Color ink, divider;
  final double fontSize;

  Widget _face(String ch) {
    final txt = Text(ch, style: style, maxLines: 1, textAlign: TextAlign.center);
    if (!board) {
      // 숫자(tabular)는 0.62em 그대로, 넓은 영문 대문자는 잘리지 않게 늘어난다(I 통합, W3 보고)
      return Container(
        constraints: BoxConstraints(minWidth: fontSize * 0.62),
        height: fontSize * 1.3,
        alignment: Alignment.center,
        child: ch.isEmpty ? const SizedBox.shrink() : txt,
      );
    }
    // 빈 칸(공백 글자)은 판 없이(웹 data-blank)
    final isSpace = ch == ' ';
    return Container(
      constraints: BoxConstraints(minWidth: fontSize * 1.05),
      height: fontSize * 1.3,
      padding: EdgeInsets.symmetric(horizontal: fontSize * 0.1),
      decoration: BoxDecoration(color: isSpace ? null : ink, borderRadius: BorderRadius.circular(math.min(8, fontSize * 0.2))), // 작은 글자 칸이 동그라미가 되지 않게(I 통합, W3 보고)
      alignment: Alignment.center,
      child: ch.isEmpty || isSpace ? const SizedBox.shrink() : txt,
    );
  }

  Widget _half(Widget face, {required bool top}) => ClipRect(
        child: Align(alignment: top ? Alignment.topCenter : Alignment.bottomCenter, heightFactor: 0.5, child: face),
      );

  @override
  Widget build(BuildContext context) {
    final line = board && to != ' '
        ? Positioned(left: 0, right: 0, top: fontSize * 0.65 - 0.5, height: 1, child: ColoredBox(color: divider))
        : null;
    if (p >= 1 || from == to) {
      return Stack(children: [_face(to), ?line]);
    }
    final newFace = _face(to), oldFace = _face(from);
    const persp = 0.006;
    Widget flap;
    if (p < 0.5) {
      // 옛 글자의 위 반쪽이 가운데 줄을 축으로 접혀 내려감(0 → −90°)
      final a = -(p / 0.5) * 1.5708;
      flap = Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, persp)
          ..rotateX(a),
        child: _half(oldFace, top: true),
      );
      return Stack(
        children: [
          Column(mainAxisSize: MainAxisSize.min, children: [_half(newFace, top: true), _half(oldFace, top: false)]),
          Positioned(left: 0, right: 0, top: 0, child: flap),
          ?line,
        ],
      );
    }
    // 새 글자의 아래 반쪽이 90° → 0으로 내려와 덮음
    final a = (1 - (p - 0.5) / 0.5) * 1.5708;
    flap = Transform(
      alignment: Alignment.topCenter,
      transform: Matrix4.identity()
        ..setEntry(3, 2, persp)
        ..rotateX(a),
      child: _half(newFace, top: false),
    );
    return Stack(
      children: [
        Column(mainAxisSize: MainAxisSize.min, children: [_half(newFace, top: true), _half(oldFace, top: false)]),
        Positioned(left: 0, right: 0, bottom: 0, child: flap),
        ?line,
      ],
    );
  }
}
