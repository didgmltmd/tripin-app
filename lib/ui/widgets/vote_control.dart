// 투표(명세 §6.1 VoteControl, 웹 ui/vote.tsx): 3칸 [좋아요 n] [글쎄 n] [꼭 n], 같은 폭, 사이 8.
// row 44 · bar 52(바닥 줄) · big 56(투표 맥락, 아이콘 28). 고른 칸 ink/onInk('꼭'은 채운 별).
// 누름: 아이콘 1 → 1.2 → 1(Springs.pop) + 숫자 굴림 + 햅틱(좋아요 light · 글쎄 selection · 꼭 medium). 같은 칸 다시 = 취소(null, selection).
// 접근 이름 '좋아요 2표, 골랐음'. 버튼 누름만 — 스와이프 투표 없음.
import 'package:flutter/widgets.dart';

import '../../data/models/trip.dart' show VoteValue, Votes;
import '../../platform/haptics.dart';
import '../graphics/count_roll.dart';
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pressable.dart';

enum VoteSize { row, bar, big }

const _cells = [
  (VoteValue.like, '좋아요', TI.thumbsUp),
  (VoteValue.dislike, '글쎄', TI.thumbsDown),
  (VoteValue.must, '꼭', TI.star),
];

class VoteControl extends StatelessWidget {
  const VoteControl({
    super.key,
    required this.votes,
    required this.mine,
    required this.onVote,
    this.size = VoteSize.row,
    this.disabled = false,
  });

  final Votes votes;
  final VoteValue? mine;
  final ValueChanged<VoteValue?> onVote;
  final VoteSize size;
  final bool disabled;

  static double heightOf(VoteSize s) => switch (s) {
        VoteSize.row => 44,
        VoteSize.bar => 52,
        VoteSize.big => 56,
      };

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (var i = 0; i < _cells.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _VoteCell(
                value: _cells[i].$1,
                label: _cells[i].$2,
                icon: _cells[i].$3,
                count: votes.of(_cells[i].$1),
                selected: mine == _cells[i].$1,
                size: size,
                disabled: disabled,
                onTap: () {
                  final v = _cells[i].$1;
                  if (mine == v) {
                    Haptics.selection();
                    onVote(null);
                    return;
                  }
                  switch (v) {
                    case VoteValue.like:
                      Haptics.light();
                    case VoteValue.dislike:
                      Haptics.selection();
                    case VoteValue.must:
                      Haptics.medium();
                  }
                  onVote(v);
                },
              ),
            ),
          ],
        ],
      );
}

class _VoteCell extends StatefulWidget {
  const _VoteCell({
    required this.value,
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.size,
    required this.disabled,
    required this.onTap,
  });

  final VoteValue value;
  final String label;
  final String icon;
  final int count;
  final bool selected;
  final VoteSize size;
  final bool disabled;
  final VoidCallback onTap;

  @override
  State<_VoteCell> createState() => _VoteCellState();
}

class _VoteCellState extends State<_VoteCell> with SingleTickerProviderStateMixin {
  late final AnimationController _pop;

  @override
  void initState() {
    super.initState();
    _pop = AnimationController(vsync: this, value: 1, upperBound: 2);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _tap() {
    if (!reduceMotion(context)) {
      _pop.value = 1.2;
      _pop.springTo(1, Springs.pop);
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final h = VoteControl.heightOf(widget.size);
    final big = widget.size == VoteSize.big;
    final sel = widget.selected;
    final bg = sel ? c.ink : c.surface;
    final fg = sel ? c.onInk : c.text1;
    final fgE = widget.disabled ? fg.withValues(alpha: 0.4) : fg;
    final iconSize = big ? 28.0 : 18.0;
    return Semantics(
      button: true,
      selected: sel,
      enabled: !widget.disabled,
      label: '${widget.label} ${widget.count}표${sel ? ', 골랐음' : ''}',
      excludeSemantics: true,
      child: Pressable(
        onTap: widget.disabled ? null : _tap,
        enabled: !widget.disabled,
        button: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: h),
          child: DecoratedBox(
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(h / 2)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _pop,
                    builder: (context, child) => Transform.scale(scale: _pop.value, child: child),
                    child: TripinIcon(widget.icon, size: iconSize, color: fgE, filled: sel && widget.value == VoteValue.must),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(widget.label, style: t.body2Strong.copyWith(color: fgE), maxLines: 1, overflow: TextOverflow.clip),
                  ),
                  const SizedBox(width: 4),
                  CountRoll(value: widget.count, style: t.body2.copyWith(color: fgE)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
