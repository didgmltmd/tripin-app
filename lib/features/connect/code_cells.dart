// F4 연결 코드 네 칸(명세 §7 F4): 칸 폭 = min(64, (내용 폭 − 24) ÷ 4), 높이 76(최소 — 글자가 커지면 아래로만), surface, 반경 16,
// display 40/48 tabular. 글자는 SplitFlap(plain) — 첫 진입·[새 코드 받기]에 빈 칸에서 제 글자로 한 번 넘김(칸 간격 60ms, 중간 글자 없음).
//  눌림(복사): 칸이 왼쪽부터 차례로 4pt 눌렸다 튐(40ms 간격)
//  접힘(SM16 연결): 칸이 오른쪽부터 빈 칸으로 접힘(글자만 접혀 사라지고 칸은 남음, 80ms 간격, 칸마다 150ms)
//  흐림(만료·무효): 같은 자리·같은 높이에서 투명도 0.4
//  복사 실패: 칸 글자를 길게 눌러 고를 수 있게(SelectionArea)
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show SelectionArea;
import 'package:flutter/widgets.dart';

import '../../ui/graphics/split_flap.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../entry/timeline.dart';

abstract final class CodeCellsLayout {
  static const double maxCell = 64, height = 76, gap = 8, radius = 16;
  static const Duration flapStep = Duration(milliseconds: 60), pressStep = Duration(milliseconds: 40), foldStep = Duration(milliseconds: 80);
  static const Duration fold = Duration(milliseconds: 150);

  /// 접힘 전체(4칸)
  static Duration get foldTotal => foldStep * 3 + fold;
}

class CodeCells extends StatefulWidget {
  const CodeCells({super.key, required this.chars, this.roll = false, this.off = false, this.selectable = false, this.onTap, this.fold, this.press});

  /// 'TRIP-' 뒤 네 글자
  final List<String> chars;

  /// 빈 칸에서 제 글자로 넘김(첫 진입·새 코드)
  final bool roll;
  final bool off;
  final bool selectable;
  final VoidCallback? onTap;

  /// 0~1 접힘 진행(오른쪽부터)
  final Animation<double>? fold;

  /// 눌림 시작 신호(값이 바뀔 때마다 한 번)
  final ValueListenable<int>? press;

  @override
  State<CodeCells> createState() => _CodeCellsState();
}

class _CodeCellsState extends State<CodeCells> with SingleTickerProviderStateMixin {
  late final AnimationController _press = timelineController(this, CodeCellsLayout.pressStep * 3 + const Duration(milliseconds: 240), value: 1);
  static final _pop = SpringCurve(Springs.pop);

  @override
  void initState() {
    super.initState();
    widget.press?.addListener(_pressed);
  }

  @override
  void didUpdateWidget(CodeCells old) {
    super.didUpdateWidget(old);
    if (old.press != widget.press) {
      old.press?.removeListener(_pressed);
      widget.press?.addListener(_pressed);
    }
  }

  void _pressed() {
    if (!mounted || reduceMotion(context)) return;
    _press.forward(from: 0);
  }

  @override
  void dispose() {
    widget.press?.removeListener(_pressed);
    _press.dispose();
    super.dispose();
  }

  /// 칸 i의 눌림(0~1 → 4pt): 80ms 안에 내려갔다 Springs.pop으로 돌아옴
  double _dip(int i) {
    if (_press.value >= 1) return 0;
    final line = Timeline(_press.value, _press.duration!.inMilliseconds.toDouble());
    final start = (CodeCellsLayout.pressStep * i).inMilliseconds.toDouble();
    final down = line.seg(start, 60, Ease.out);
    final up = line.spring(start + 60, _pop);
    return line.ms < start + 60 ? down : 1 - up;
  }

  /// 칸 i의 접힘(오른쪽부터): 1 = 다 접힘
  double _folded(int i, double f) {
    final total = CodeCellsLayout.foldTotal.inMilliseconds.toDouble();
    final ms = f * total;
    final start = (CodeCellsLayout.foldStep * (3 - i)).inMilliseconds.toDouble();
    return ((ms - start) / CodeCellsLayout.fold.inMilliseconds).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final style = TripinText.tabular(t.display.copyWith(color: c.text1));
    return LayoutBuilder(
      builder: (context, box) {
        final w = math.min(CodeCellsLayout.maxCell, (box.maxWidth - CodeCellsLayout.gap * 3) / 4);
        Widget cells = AnimatedBuilder(
          animation: Listenable.merge([_press, ?widget.fold]),
          builder: (context, _) {
            final f = widget.fold?.value ?? 0;
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: CodeCellsLayout.gap),
                  Transform.translate(
                    offset: Offset(0, 4 * _dip(i)),
                    child: Container(
                      width: w,
                      constraints: const BoxConstraints(minHeight: CodeCellsLayout.height),
                      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(CodeCellsLayout.radius)),
                      alignment: Alignment.center,
                      // 접힘: 칸은 그대로 두고 글자만 가운데 줄로 접혀 빈 칸이 됨
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.diagonal3Values(1, 1 - _folded(i, f), 1),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: i < widget.chars.length
                              ? (widget.selectable
                                    ? Text(widget.chars[i], style: style)
                                    : SplitFlap(
                                        value: widget.chars[i],
                                        play: widget.roll,
                                        delay: CodeCellsLayout.flapStep * i,
                                        tone: SplitFlapTone.plain,
                                        style: style,
                                      ))
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        );
        if (widget.selectable) cells = SelectionArea(child: cells);
        cells = AnimatedOpacity(opacity: widget.off ? 0.4 : 1, duration: Dur.fast, child: cells);
        return Semantics(
          label: '연결 코드 TRIP-${widget.chars.join()}',
          button: widget.onTap != null,
          excludeSemantics: !widget.selectable,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: cells),
          ),
        );
      },
    );
  }
}
