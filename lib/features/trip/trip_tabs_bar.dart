// 여행 상세 탭 줄(명세 §7 T4): TabStrip 44 — '장소 9' · '일정' · '준비물 5/11'(웹 index.tsx 글자).
// 스크롤하면 위 바 아랫변(본문 스크롤의 위 끝 — 오프라인이면 띠 아래)에 붙는다(SliverPersistentHeader pinned, 바탕 bg 불투명).
// 밀어서 바꾸지 않는다(§8.8). 고름은 TabStrip이 selection 햅틱을 낸다.
import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/segmented.dart';
import 'trip_tab_ctx.dart';

/// 탭 줄 높이
const double kTripTabsHeight = 44;

/// 탭 이름에 숫자를 붙일지('장소 9' · '준비물 5/11' — 웹·명세 §7 T4). TabStrip이 이름·숫자를 따로 그리게 되어 켬(I 통합).
const bool kTripTabCounts = true;

/// 탭 이름(웹 TripDetailView items)
List<TabItem> tripTabItems(TripDetail? d) {
  if (d == null || !kTripTabCounts) return const [TabItem('장소'), TabItem('일정'), TabItem('준비물')];
  final done = d.checklist.where((i) => i.done).length;
  return [
    TabItem('장소', count: d.places.length),
    const TabItem('일정'),
    TabItem('준비물', countText: '$done/${d.checklist.length}'),
  ];
}

class TripTabsBar extends StatelessWidget {
  const TripTabsBar({super.key, required this.detail, required this.tab, required this.onChanged});

  final TripDetail? detail;
  final TripTabId tab;
  final ValueChanged<TripTabId> onChanged;

  @override
  Widget build(BuildContext context) => TabStrip(
        tripTabItems(detail),
        index: tab.index,
        onChanged: (i) => onChanged(TripTabId.values[i]),
      );
}

/// 위에 붙는 탭 줄(Sliver)
class TripTabsHeader extends SliverPersistentHeaderDelegate {
  TripTabsHeader({required this.child, required this.bg, this.height = kTripTabsHeight});

  final Widget child;
  final Color bg;
  final double height;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      ColoredBox(color: bg, child: SizedBox(height: height, child: child));

  @override
  bool shouldRebuild(TripTabsHeader old) => old.child != child || old.bg != bg || old.height != height;
}

/// 탭 줄 바탕
Color tripTabsBg(BuildContext context) => TripinColors.of(context).bg;
