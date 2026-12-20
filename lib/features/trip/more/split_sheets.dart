// 따로 다니는 시간(여행 메뉴 '따로 다니는 시간', 일정 탭의 따로 다니는 구간 줄).
// - showSplitsSheet: 서버 제안(일찍 도착·늦게 출발한 사람 — 이유 한 줄 + [만들기]) → 만든 구간 줄(날짜·시각, 묶음, 만날 곳,
//   일정에 못 쓰게 된 구간은 그 이유) → 바닥 [따로 다니는 시간 만들기]. 줄을 누르면 지우기 확인.
// - showAddSplit: 날짜 칩(여행 날짜) → 시작·끝 칸 + 시각 바퀴 → 멤버마다 A·B 묶음 → 만날 곳 칩(위치를 아는 여행 장소).
//   두 묶음 모두에 사람이 있어야 만들 수 있다. 만들면 일정이 그 시간을 묶음별로 다시 짠다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/sheets/confirm_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/avatar.dart';
import '../../../ui/widgets/badge.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/chips.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/date_wheel.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/segmented.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../ui/widgets/toast.dart';
import '../../../util/format.dart' show fmtDate;
import 'more_logic.dart';

const kSplitsTitle = '따로 다니는 시간';

Future<void> showSplitsSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.85),
      semanticsLabel: kSplitsTitle,
      builder: (context) => AppSheetBody(
        title: kSplitsTitle,
        scrollBody: false,
        body: (context) => _SplitsBody(tripId: tripId),
        footer: CtaBar(
          topLine: false,
          children: [TButton('따로 다니는 시간 만들기', icon: TI.plus, full: true, onPressed: () => showAddSplit(context, tripId))],
        ),
      ),
    );

class _SplitsBody extends ConsumerStatefulWidget {
  const _SplitsBody({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_SplitsBody> createState() => _SplitsBodyState();
}

class _SplitsBodyState extends ConsumerState<_SplitsBody> {
  final Set<int> _making = {};

  Future<void> _accept(int i, SplitSuggestion s) async {
    if (_making.contains(i)) return;
    setState(() => _making.add(i));
    await runAction(
      context,
      () => ref.read(actionsProvider).addSplit(
            widget.tripId,
            SplitInput(date: s.date, start: s.start, end: s.end, meet: s.meet, groups: s.groups, source: 'suggested'),
          ),
      success: '따로 다니는 시간을 만들었어요',
    );
    if (mounted) setState(() => _making.remove(i));
  }

  Future<void> _delete(TripSplit s) => showConfirmSheet(
        context,
        title: '이 시간을 지울까요?',
        sub: splitTitle(s.date, s.start, s.end),
        confirm: '지우기',
        danger: true,
        onConfirm: () async {
          await ref.read(actionsProvider).deleteSplit(widget.tripId, s.id);
          toast('따로 다니는 시간을 지웠어요', tone: ToastTone.success);
        },
      );

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final res = ref.watch(splitsProvider(widget.tripId));
    if (!res.hasValue) {
      if (res.hasError) return ErrorView(res.error!, retry: () => ref.invalidate(splitsProvider(widget.tripId)));
      return const SkeletonScope(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: T.gutter),
          child: Column(children: [SkBox(h: 20, w: 200), SizedBox(height: T.s4), SkBox(h: 64), SizedBox(height: T.s2), SkBox(h: 64)]),
        ),
      );
    }
    final v = res.requireValue;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: T.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Text('몇 시간 나눠 다니고 정한 곳에서 다시 만나요. 일정이 묶음마다 따로 짜여요.', style: t.body2.copyWith(color: c.text2)),
          ),
          if (v.suggestions.isNotEmpty) ...[
            const SectionHeader('이렇게 나눠 보면 어때요'),
            for (var i = 0; i < v.suggestions.length; i++)
              Padding(
                key: ValueKey('split-sugg-$i'),
                padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s2),
                child: Container(
                  padding: const EdgeInsets.all(T.s4),
                  decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(T.rLg)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(splitTitle(v.suggestions[i].date, v.suggestions[i].start, v.suggestions[i].end), style: TripinText.tabular(t.body2Strong.copyWith(color: c.text1))),
                            Text(v.suggestions[i].reasonText, style: t.caption.copyWith(color: c.text2)),
                          ],
                        ),
                      ),
                      const SizedBox(width: T.s2),
                      TButton('만들기', size: TButtonSize.s, loading: _making.contains(i), onPressed: () => _accept(i, v.suggestions[i])),
                    ],
                  ),
                ),
              ),
          ],
          SectionHeader('만든 시간', note: v.splits.isEmpty ? null : '${v.splits.length}개'),
          if (v.splits.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: Text('아직 없어요. 아래 버튼으로 만들어 보세요.', style: t.body2.copyWith(color: c.text2)),
            ),
          for (final s in v.splits)
            ListRow(
              key: ValueKey('split-${s.id}'),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: TripinIcon(TI.split, size: 20, color: c.text2),
              ),
              title: splitTitle(s.date, s.start, s.end),
              meta: [splitGroupsText(s.groups), if (s.meet.name.isNotEmpty) '${s.meet.name}에서 만나요'].join(' · '),
              trailing: s.stale ? TBadge(splitStaleText(s.staleReason), tone: BadgeTone.warning) : null,
              semanticsLabel: '${splitTitle(s.date, s.start, s.end)}, ${splitGroupsText(s.groups)}, 눌러서 지우기',
              onTap: () => _delete(s),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 만들기
// ---------------------------------------------------------------------------

Future<void> showAddSplit(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.9),
      semanticsLabel: '따로 다니는 시간 만들기',
      builder: (context) => _AddSplit(tripId: tripId),
    );

class _AddSplit extends ConsumerStatefulWidget {
  const _AddSplit({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_AddSplit> createState() => _AddSplitState();
}

class _AddSplitState extends ConsumerState<_AddSplit> {
  late final List<String> _days;
  String? _day;
  DateTime _start = DateTime(2000, 1, 1, 13);
  DateTime _end = DateTime(2000, 1, 1, 17);
  int _cell = 0;
  final Map<int, int> _group = {};
  int? _meet;
  final ValueNotifier<bool> _saving = ValueNotifier(false);

  TripDetail? get _detail => ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId));

  @override
  void initState() {
    super.initState();
    final d = _detail;
    _days = tripDays(d?.trip.startDate, d?.trip.endDate);
    _day = _days.isEmpty ? null : _days.first;
    final me = ref.read(sessionProvider).user?.id;
    for (final m in d?.members ?? const <Member>[]) {
      _group[m.id] = m.id == me ? 0 : 1;
    }
    final spots = meetSpots(d);
    _meet = spots.isEmpty ? null : spots.first.tripPlaceId;
    _saving.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _saving.dispose();
    super.dispose();
  }

  String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  List<List<int>> get _groups => [
        for (final g in [0, 1]) [for (final e in _group.entries) if (e.value == g) e.key],
      ];

  bool get _ready => _day != null && _meet != null && _groups.every((g) => g.isNotEmpty) && _end.isAfter(_start) && !_saving.value;

  void _turn(DateTime d) => setState(() {
        final v = DateTime(2000, 1, 1, d.hour, d.minute);
        if (_cell == 0) {
          _start = v;
          if (!_end.isAfter(_start)) _end = _start.add(const Duration(hours: 1));
        } else {
          _end = v;
          if (!_end.isAfter(_start)) _start = _end.subtract(const Duration(hours: 1));
        }
      });

  Future<void> _save() async {
    if (!_ready) return;
    final input = SplitInput(date: _day!, start: _hm(_start), end: _hm(_end), meet: SplitMeet(tripPlaceId: _meet), groups: _groups);
    final ok = await runAction(context, () => ref.read(actionsProvider).addSplit(widget.tripId, input), success: '따로 다니는 시간을 만들었어요', busy: _saving);
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final d = _detail;
    final members = d?.members ?? const <Member>[];
    final spots = meetSpots(d);
    Widget label(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, 0),
          child: Text(s, style: t.captionStrong.copyWith(color: c.text1)),
        );
    final Widget body;
    if (_days.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        child: Text('여행 날짜를 먼저 정해 주세요. 여행 정보 수정에서 정할 수 있어요.', style: t.body2.copyWith(color: c.text1)),
      );
    } else {
      body = SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: T.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label('날짜'),
            ChipRow([for (final day in _days) TChip(fmtDate(day, short: true), selected: _day == day, onTap: () => setState(() => _day = day))]),
            label('시간'),
            Padding(
              padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, 0),
              child: Row(
                children: [
                  Expanded(child: _TimeCell(label: '헤어지는 시각', value: _hm(_start), on: _cell == 0, onTap: () => setState(() => _cell = 0))),
                  const SizedBox(width: T.s2),
                  Expanded(child: _TimeCell(label: '다시 만나는 시각', value: _hm(_end), on: _cell == 1, onTap: () => setState(() => _cell = 1))),
                ],
              ),
            ),
            DateWheel(
              key: ValueKey('split-wheel-$_cell'),
              initial: _cell == 0 ? _start : _end,
              timeOnly: true,
              height: 132,
              semanticsLabel: _cell == 0 ? '헤어지는 시각' : '다시 만나는 시각',
              onChanged: _turn,
            ),
            label('누구와 다닐까요'),
            for (final m in members)
              Padding(
                key: ValueKey('split-member-${m.id}'),
                padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, 0),
                child: Row(
                  children: [
                    Avatar(m.nickname, size: 32),
                    const SizedBox(width: T.s3),
                    Expanded(child: Text(m.nickname, style: t.body2.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Segmented(
                      const [SegmentItem('A'), SegmentItem('B')],
                      index: _group[m.id] ?? 0,
                      onChanged: (i) => setState(() => _group[m.id] = i),
                    ),
                  ],
                ),
              ),
            if (_groups.any((g) => g.isEmpty))
              Padding(
                padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, 0),
                child: Text('A와 B에 한 명 이상씩 넣어 주세요.', style: t.caption.copyWith(color: c.accentText)),
              ),
            label('다시 만날 곳'),
            if (spots.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, 0),
                child: Text('위치를 아는 장소를 여행에 담으면 만날 곳으로 고를 수 있어요.', style: t.caption.copyWith(color: c.text2)),
              )
            else
              ChipRow([for (final s in spots) TChip(s.name, selected: _meet == s.tripPlaceId, onTap: () => setState(() => _meet = s.tripPlaceId))]),
          ],
        ),
      );
    }
    return PopScope(
      canPop: !_saving.value,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: '따로 다니는 시간 만들기'),
          Expanded(child: body),
          CtaBar(topLine: false, children: [TButton('만들기', full: true, loading: _saving.value, onPressed: _ready ? _save : null)]),
        ],
      ),
    );
  }
}

/// 시각 칸(높이 56, 고른 칸은 ink 테두리)
class _TimeCell extends StatelessWidget {
  const _TimeCell({required this.label, required this.value, required this.on, required this.onTap});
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
              Text(value, style: TripinText.tabular(t.body2Strong.copyWith(color: c.text1))),
            ],
          ),
        ),
      ),
    );
  }
}
