// 할 일 줄(명세 §7 T4, 웹 screens/trip/todo.tsx): 높이 44 고정(최소 높이 — 글자가 커지면 아래로만 늘어남).
// micro '할 일' + 칩(TChip, 가로 스크롤 — 시작 x ≥ 20) / 칩이 하나도 없으면 같은 자리에 check-circle + caption '할 일을 모두 마쳤어요'.
// 칩은 computeTodos가 돌려주는 것만(투표 안 한 곳 · 내가 맡은 것 · 담당 없는 준비물). 0이 되면 그 칩만 150ms 접힌다(SizeTransition).
// 칩 누름은 화면 이동이라 햅틱 없음(§8.4). 누른 칩의 사각을 함께 넘긴다(투표 보기가 그 사각에서 커짐).
// 칩 모양은 TChip(높이 36·누름 44·반경 18·body2Strong)과 같고, 숫자만 CountRoll로 제자리에서 굴린다(§7 T4 실시간).
import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/graphics/count_roll.dart';
import '../../ui/widgets/pressable.dart';
import '../../util/todo.dart';

/// 할 일 줄 높이
const double kTodoRowHeight = 44;

class TodoRow extends StatefulWidget {
  const TodoRow({super.key, required this.detail, required this.me, required this.onPress});

  final TripDetail detail;
  final User me;

  /// 칩 누름(칩의 화면 사각)
  final void Function(TodoId id, Rect chipRect) onPress;

  @override
  State<TodoRow> createState() => _TodoRowState();
}

class _TodoRowState extends State<TodoRow> with TickerProviderStateMixin {
  final Map<TodoId, AnimationController> _open = {};
  final Map<TodoId, int> _lastCount = {};
  final Map<TodoId, GlobalKey> _keys = {for (final id in kTodoIds) id: GlobalKey(debugLabel: 'todo-${id.name}')};
  bool _hadChips = false;
  late final AnimationController _doneFade;

  Map<TodoId, int> _counts() => {for (final id in kTodoIds) id: countTodo(widget.detail, widget.me, id)};

  @override
  void initState() {
    super.initState();
    _doneFade = AnimationController(vsync: this, duration: Dur.fast, value: 1);
    final counts = _counts();
    for (final id in kTodoIds) {
      final n = counts[id]!;
      _open[id] = AnimationController(vsync: this, duration: Dur.fast, value: n > 0 ? 1 : 0)
        ..addStatusListener((_) => setState(() {}));
      if (n > 0) {
        _lastCount[id] = n;
        _hadChips = true;
      }
    }
  }

  @override
  void didUpdateWidget(TodoRow old) {
    super.didUpdateWidget(old);
    final counts = _counts();
    final reduce = reduceMotion(context);
    final wasAny = _anyShown;
    for (final id in kTodoIds) {
      final n = counts[id]!;
      final c = _open[id]!;
      if (n > 0) {
        _lastCount[id] = n;
        if (c.value < 1 && c.status != AnimationStatus.forward) reduce ? c.value = 1 : c.forward();
      } else if (c.value > 0 && c.status != AnimationStatus.reverse) {
        reduce ? c.value = 0 : c.reverse();
      }
    }
    if (_anyShown) _hadChips = true;
    // 칩이 모두 사라지면 '모두 마쳤어요'가 크로스페이드로(한 번이라도 칩이 있었을 때만)
    if (wasAny && !_anyLive(counts) && _hadChips && !reduce) _doneFade.forward(from: 0);
  }

  bool get _anyShown => _open.values.any((c) => c.value > 0 || c.status == AnimationStatus.forward);
  bool _anyLive(Map<TodoId, int> counts) => counts.values.any((n) => n > 0);

  @override
  void dispose() {
    for (final c in _open.values) {
      c.dispose();
    }
    _doneFade.dispose();
    super.dispose();
  }

  void _tap(TodoId id) {
    final box = _keys[id]!.currentContext?.findRenderObject() as RenderBox?;
    final rect = box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : Rect.zero;
    widget.onPress(id, rect);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final shown = kTodoIds.where((id) => _open[id]!.value > 0 || _open[id]!.status == AnimationStatus.forward).toList();
    final Widget body;
    if (shown.isEmpty) {
      body = FadeTransition(
        opacity: _doneFade,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: Row(
            children: [
              TripinIcon(TI.checkCircle, size: 20, color: c.success),
              const SizedBox(width: T.s2),
              Expanded(child: Text(kTodoDoneText, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      );
    } else {
      body = ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        children: [
          Center(
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.only(right: T.s3),
              child: ExcludeSemantics(child: Text('할 일', style: t.micro.copyWith(color: c.text2, fontWeight: FontWeight.w700))),
            ),
          ),
          for (final id in shown)
            SizeTransition(
              axis: Axis.horizontal,
              sizeFactor: CurvedAnimation(parent: _open[id]!, curve: Ease.out),
              axisAlignment: -1,
              child: FadeTransition(
                opacity: _open[id]!,
                child: Padding(
                  padding: const EdgeInsets.only(right: T.s2),
                  child: KeyedSubtree(
                    key: _keys[id],
                    child: _TodoChip(
                      label: kTodoLabel[id]!,
                      count: _lastCount[id] ?? 0,
                      onTap: _open[id]!.value >= 1 ? () => _tap(id) : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Semantics(
      container: true,
      label: '할 일',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kTodoRowHeight),
        child: SizedBox(height: kTodoRowHeight, child: body),
      ),
    );
  }
}

/// 할 일 칩: TChip과 같은 모양 + 숫자는 CountRoll(바뀐 숫자만 굴림)
class _TodoChip extends StatelessWidget {
  const _TodoChip({required this.label, required this.count, required this.onTap});
  final String label;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final style = t.body2Strong.copyWith(color: c.text1);
    return Semantics(
      button: true,
      label: '$label $count',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        button: false,
        child: SizedBox(
          height: T.tap,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: T.s3),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: style, maxLines: 1),
                  Text(' ', style: style),
                  CountRoll(value: count, style: TripinText.tabular(style)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
