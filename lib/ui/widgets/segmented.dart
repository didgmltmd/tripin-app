// Segmented·TabStrip(명세 §6.1, §8.9 역할).
// Segmented: 높이 36(누름 44), 반경 18, 트랙 surface, 고른 칸 raised + shadow1. 칸 폭 = 글자 + 아이콘 18 + 옆 14.
//            고른 칸 알약이 Springs.enter로 미끄러짐 + Haptics.selection(값을 고름).
// TabStrip:  높이 44, 글자 body2Strong, 고른 칸 아래 3pt 잉크 막대(글자 폭 + 8), 아래 1pt line. 막대가 Springs.enter로 미끄러짐.
//            밀어서 바꾸지 않는다.
// 접근성: 묶음 ui.SemanticsRole.tabBar, 칸 ui.SemanticsRole.tab + selected + inMutuallyExclusiveGroup + '목록, 2개 중 1번째'.
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

class SegmentItem {
  const SegmentItem(this.label, {this.icon});
  final String label;
  final String? icon;
}

class TabItem {
  const TabItem(this.label, {this.count, this.countText});
  final String label;

  /// 이름 옆 숫자('장소 9')
  final int? count;

  /// 숫자 대신 글자('준비물 5/11') — count보다 먼저
  final String? countText;

  String? get badge => countText ?? count?.toString();

  String get text => badge == null ? label : '$label $badge';
}

double _textWidth(BuildContext context, String s, TextStyle style) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: ui.TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

/// 고른 칸 위치를 스프링으로 옮기는 도우미(이전 사각 → 새 사각)
mixin _SlideMixin<W extends StatefulWidget> on State<W>, TickerProviderStateMixin<W> {
  late final AnimationController slide = AnimationController(vsync: this, value: 1);
  int fromIndex = 0;

  void slideTo(int from) {
    fromIndex = from;
    slide.value = 0;
    slide.springTo(1, Springs.enter, reduce: reduceMotion(context));
  }

  double lerpOf(List<double> xs, int to) {
    final t = slide.value;
    return xs[fromIndex] + (xs[to] - xs[fromIndex]) * t;
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }
}

class Segmented extends StatefulWidget {
  const Segmented(this.items, {super.key, required this.index, required this.onChanged});

  final List<SegmentItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  State<Segmented> createState() => _SegmentedState();
}

class _SegmentedState extends State<Segmented> with TickerProviderStateMixin, _SlideMixin {
  @override
  void initState() {
    super.initState();
    fromIndex = widget.index;
  }

  @override
  void didUpdateWidget(Segmented old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) slideTo(old.index);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final n = widget.items.length;
    final widths = <double>[];
    for (final it in widget.items) {
      final tw = _textWidth(context, it.label, t.body2Strong);
      widths.add(14 + (it.icon != null ? 18 + 6 : 0) + tw + 14);
    }
    final xs = <double>[];
    var acc = 2.0;
    for (final w in widths) {
      xs.add(acc);
      acc += w;
    }
    final total = acc + 2;
    // 묶음(tabBar) 의미 정보는 칸들만 감싼다 — 묶음 사각 = 칸 사각의 합이라, 화면 끝·스크롤에 걸려 일부만 보여도
    // '칸 없는 TabBar'(디버그 assertion)가 생기지 않는다(F-c가 고침).
    return KeyedSubtree(
      child: SizedBox(
        height: T.tap,
        width: total,
        child: Center(
          child: Container(
            height: 36,
            width: total,
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18)),
            child: Stack(
              children: [
                AnimatedBuilder(
                  animation: slide,
                  builder: (context, _) => Positioned(
                    left: lerpOf(xs, widget.index),
                    top: 2,
                    width: lerpOf(widths, widget.index),
                    height: 32,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.raised,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: c.shadow1,
                        border: c.outline,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 2,
                  top: 0,
                  bottom: 0,
                  child: Semantics(
                    role: ui.SemanticsRole.tabBar,
                    container: true,
                    explicitChildNodes: true,
                    child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < n; i++)
                        _Cell(
                          width: widths[i],
                          height: 36,
                          selected: i == widget.index,
                          label: '${widget.items[i].label}, $n개 중 ${i + 1}번째',
                          onTap: () {
                            if (i == widget.index) return;
                            Haptics.selection();
                            widget.onChanged(i);
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (widget.items[i].icon != null) ...[
                                TripinIcon(widget.items[i].icon!, size: 18, color: i == widget.index ? c.text1 : c.text2),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                widget.items[i].label,
                                maxLines: 1,
                                style: t.body2Strong.copyWith(color: i == widget.index ? c.text1 : c.text2),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.width, required this.selected, required this.label, required this.onTap, required this.child, this.height});
  final double width;
  final double? height;
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        role: ui.SemanticsRole.tab,
        container: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        button: false,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          excludeFromSemantics: true,
          child: SizedBox(width: width, height: height, child: child),
        ),
      );
}

class TabStrip extends StatefulWidget {
  const TabStrip(this.items, {super.key, required this.index, required this.onChanged});

  final List<TabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  State<TabStrip> createState() => _TabStripState();
}

class _TabStripState extends State<TabStrip> with TickerProviderStateMixin, _SlideMixin {
  @override
  void initState() {
    super.initState();
    fromIndex = widget.index;
  }

  @override
  void didUpdateWidget(TabStrip old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) slideTo(old.index);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final n = widget.items.length;
    return LayoutBuilder(
      builder: (context, box) {
        final cellW = box.maxWidth / n;
        final barW = <double>[];
        final barX = <double>[];
        for (var i = 0; i < n; i++) {
          final w = _textWidth(context, widget.items[i].text, t.body2Strong) + 8;
          barW.add(w);
          barX.add(cellW * i + (cellW - w) / 2);
        }
        return Semantics(
          role: ui.SemanticsRole.tabBar,
          container: true,
          explicitChildNodes: true,
          child: SizedBox(
            height: 44,
            child: Stack(
              children: [
                Positioned(left: 0, right: 0, bottom: 0, height: 1, child: ColoredBox(color: c.line)),
                AnimatedBuilder(
                  animation: slide,
                  builder: (context, _) => Positioned(
                    left: lerpOf(barX, widget.index),
                    width: lerpOf(barW, widget.index),
                    bottom: 0,
                    height: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(1.5)),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(
                    children: [
                      for (var i = 0; i < n; i++)
                        _Cell(
                          width: cellW,
                          height: 44,
                          selected: i == widget.index,
                          label: '${widget.items[i].text}, $n개 중 ${i + 1}번째',
                          onTap: () {
                            if (i == widget.index) return;
                            Haptics.selection();
                            widget.onChanged(i);
                          },
                          // 이름과 숫자를 따로 그린다(이름 글자로 찾을 수 있게, 숫자는 tabular — I 통합, W3 요청)
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.items[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.body2Strong.copyWith(color: i == widget.index ? c.text1 : c.text2),
                                  ),
                                ),
                                if (widget.items[i].badge != null) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.items[i].badge!,
                                    maxLines: 1,
                                    style: TripinText.tabular(t.body2Strong.copyWith(color: i == widget.index ? c.text1 : c.text2)),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
