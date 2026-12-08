// 칩(명세 §6.1 TChip·ChipRow, 웹 ui/chip — 거르기 칩 줄).
// TChip: 높이 36(누름 44), 반경 18, 옆 12, 글자 body2Strong, 숫자는 ' 3'(tabular). 고름 ink/onInk · 안 고름 surface/text1.
//        count 0이면 글자 text2(누를 수는 있음, 웹 규칙). 고르는 햅틱은 selection(§8.4 — 칩 고르기).
// ChipRow: 높이 52, 옆 여백 20(= 가로 끌기 시작 x ≥ kBackEdge, §8.8), 사이 8, 가로 스크롤(Bouncing).
import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../icons/tripin_icon.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pressable.dart';

class TChip extends StatelessWidget {
  const TChip(this.label, {super.key, this.count, this.selected = false, this.onTap, this.icon, this.haptic = Haptic.selection});

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback? onTap;
  final String? icon;

  /// 기본 selection(값을 고름). 칩이 화면 이동이면 null을 넘긴다.
  final Haptic? haptic;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final bg = selected ? c.ink : c.surface;
    final fg = selected ? c.onInk : (count == 0 ? c.text2 : c.text1);
    final style = t.body2Strong.copyWith(color: fg);
    final sem = count == null ? label : '$label $count';
    return Semantics(
      selected: selected,
      button: true,
      label: sem,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        tapHaptic: haptic,
        button: false,
        child: SizedBox(
          height: T.tap,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: T.s3),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[TripinIcon(icon!, size: 16, color: fg), const SizedBox(width: 6)],
                  Text(label, style: style, maxLines: 1),
                  if (count != null) Text(' $count', style: TripinText.tabular(style), maxLines: 1),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ChipRow extends StatelessWidget {
  const ChipRow(this.chips, {super.key, this.controller});

  final List<Widget> chips;
  final ScrollController? controller;

  /// 줄 높이
  static const double height = 52;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          itemCount: chips.length,
          separatorBuilder: (_, _) => const SizedBox(width: T.s2),
          itemBuilder: (_, i) => Center(child: chips[i]),
        ),
      );
}

/// 이름(§2.3 표기) — ChipRow와 같다
typedef FilterChipRow = ChipRow;
