// 날짜 두 칸 + 날짜 바퀴 하나(숙소 체크인·체크아웃, 여행 가는 날·오는 날). 고른 칸을 바퀴가 돌린다.
// - 칸: 높이 56, 위 micro 라벨 + body2Strong 날짜('1월 15일 (금)'), 고른 칸은 ink 테두리 1.5. 사이 8.
// - 바퀴: 높이 144(DateWheel withTime false). 앞 칸을 뒤 칸 이후로 돌리면 뒤 칸이 하루 뒤로, 뒤 칸을 앞 칸 이전으로 돌리면 앞 칸이 하루 앞으로
//   밀린다(minGap일 — 숙소는 1박, 여행은 당일치기 0일 허용).
// - 바꿀 때마다 onChanged(start, end). 높이는 고정이라 시트가 출렁이지 않는다.
import 'package:flutter/widgets.dart';

import '../../util/format.dart' show fmtDate;
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'date_wheel.dart';
import 'pressable.dart';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class DateRangeField extends StatefulWidget {
  const DateRangeField({
    super.key,
    required this.start,
    required this.end,
    required this.onChanged,
    this.startLabel = '체크인',
    this.endLabel = '체크아웃',
    this.minGapDays = 1,
    this.enabled = true,
  });

  final DateTime start;
  final DateTime end;
  final void Function(DateTime start, DateTime end) onChanged;
  final String startLabel;
  final String endLabel;

  /// 두 날짜 사이 가장 짧은 날 수(숙소 1박 = 1, 당일치기 여행 = 0)
  final int minGapDays;
  final bool enabled;

  @override
  State<DateRangeField> createState() => _DateRangeFieldState();
}

class _DateRangeFieldState extends State<DateRangeField> {
  int _cell = 0;

  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  void _turn(DateTime d) {
    final gap = Duration(days: widget.minGapDays);
    var a = _day(widget.start), b = _day(widget.end);
    if (_cell == 0) {
      a = _day(d);
      if (b.difference(a) < gap) b = a.add(gap);
    } else {
      b = _day(d);
      if (b.difference(a) < gap) a = b.subtract(gap);
    }
    widget.onChanged(a, b);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _DateCell(label: widget.startLabel, value: fmtDate(_iso(widget.start)), on: _cell == 0, onTap: () => setState(() => _cell = 0)),
            ),
            const SizedBox(width: T.s2),
            Expanded(
              child: _DateCell(label: widget.endLabel, value: fmtDate(_iso(widget.end)), on: _cell == 1, onTap: () => setState(() => _cell = 1)),
            ),
          ],
        ),
        IgnorePointer(
          ignoring: !widget.enabled,
          child: DateWheel(
            key: ValueKey('wheel-$_cell'),
            initial: _cell == 0 ? widget.start : widget.end,
            withTime: false,
            height: 144,
            semanticsLabel: _cell == 0 ? '${widget.startLabel} 날짜' : '${widget.endLabel} 날짜',
            onChanged: _turn,
          ),
        ),
      ],
    );
  }
}

/// 날짜 칸: 높이 56, 고른 칸은 ink 테두리 1.5
class _DateCell extends StatelessWidget {
  const _DateCell({required this.label, required this.value, required this.on, required this.onTap});
  final String label;
  final String value;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      semanticsLabel: '$label $value${on ? ', 고르는 중' : ''}',
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: T.s3),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(T.rLg),
          border: Border.all(color: on ? c.ink : kClear, width: 1.5),
        ),
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.micro.copyWith(color: c.text2)),
              Text(value, style: TripinText.tabular(t.body2Strong.copyWith(color: c.text1)), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}
