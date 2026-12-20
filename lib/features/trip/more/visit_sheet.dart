// 다녀온 곳 체크(일정 탭 '다녀온 곳 체크하기', 여행 메뉴): 여행 장소마다 [다녀왔어요] · [못 갔어요](다시 누르면 지움).
// 바꾼 줄만 POST /trips/:id/visits로 한 번에 보낸다. 기기 위치는 쓰지 않는다(사람이 직접 남김).
// 체크는 공유 동선의 '다녀온 동선' 표시와 다른 여행자 추천에 쓰인다. 날짜 있는 여행은 시작한 뒤부터 열린다(visitsOpen).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/chips.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';

const kVisitTitle = '다녀온 곳 체크';

/// 방문 체크를 열 수 있는지: 날짜 없는 여행은 언제나, 날짜 있는 여행은 가는 날부터(서버 trip_not_started와 같은 규칙)
bool visitsOpen(Trip trip, DateTime today) {
  final s = trip.startDate;
  if (s == null) return true;
  final t = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
  return t.compareTo(s) >= 0;
}

Future<void> showVisitSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.85),
      semanticsLabel: kVisitTitle,
      builder: (context) => _VisitSheet(tripId: tripId),
    );

class _VisitSheet extends ConsumerStatefulWidget {
  const _VisitSheet({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_VisitSheet> createState() => _VisitSheetState();
}

class _VisitSheetState extends ConsumerState<_VisitSheet> {
  final Map<int, String?> _edit = {};
  final ValueNotifier<bool> _saving = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _saving.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _saving.dispose();
    super.dispose();
  }

  Future<void> _save(Map<int, String?> before) async {
    final changes = {for (final e in _edit.entries) if (e.value != before[e.key]) e.key: e.value};
    if (changes.isEmpty) return;
    final ok = await runAction(context, () async => ref.read(actionsProvider).setVisits(widget.tripId, changes), success: '체크를 저장했어요', busy: _saving);
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final d = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final places = d?.places ?? const <TripPlace>[];
    final before = {for (final p in places) p.tripPlaceId: p.myVisit};
    String? now(int tp) => _edit.containsKey(tp) ? _edit[tp] : before[tp];
    final changed = _edit.entries.any((e) => e.value != before[e.key]);
    final busy = _saving.value;
    return PopScope(
      canPop: !busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: kVisitTitle),
          Expanded(
            child: ListView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: T.s3),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                  child: Text('다녀온 곳을 남기면 공유한 동선에 \'다녀온 동선\'으로 보여요. 위치는 쓰지 않아요.', style: t.body2.copyWith(color: c.text2)),
                ),
                const SizedBox(height: T.s2),
                for (final p in places)
                  ListRow(
                    key: ValueKey('visit-${p.tripPlaceId}'),
                    title: p.save.title,
                    ugcTitle: true,
                    meta: p.visitedCount > 0 ? '${p.visitedCount}명이 다녀왔어요' : null,
                    minHeight: 64,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TChip('다녀왔어요', selected: now(p.tripPlaceId) == 'visited', onTap: busy ? null : () => setState(() => _edit[p.tripPlaceId] = now(p.tripPlaceId) == 'visited' ? null : 'visited')),
                        const SizedBox(width: T.s1),
                        TChip('못 갔어요', selected: now(p.tripPlaceId) == 'skipped', onTap: busy ? null : () => setState(() => _edit[p.tripPlaceId] = now(p.tripPlaceId) == 'skipped' ? null : 'skipped')),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          CtaBar(topLine: false, children: [TButton('저장', full: true, loading: busy, onPressed: changed ? () => _save(before) : null)]),
        ],
      ),
    );
  }
}
