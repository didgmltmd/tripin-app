// 일정 탭 아래 '다른 여행자의 {도시} 동선'(GET /trips/:id/route-suggestions): 같은 도시를 다녀온 사람이 공개한 동선을
// 내 여행 장소와 겹치는 순으로 3곳까지. 줄을 누르면 공유 동선 화면(`/routes/:slug?rec=`)에서 보고 내 여행에 가져온다.
// 추천이 없거나 못 받았으면 머리째 그리지 않는다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/widgets/rows.dart';
import '../../route/route_screen.dart' show sharedRoutePath;
import '../more/more_logic.dart' show routeSuggestionMeta;

/// 줄에 보이는 가장 많은 수
const kRouteSuggestMax = 3;

class TripRouteSuggestions extends ConsumerWidget {
  const TripRouteSuggestions({super.key, required this.tripId, required this.city});
  final int tripId;
  final String city;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final s = ref.watch(routeSuggestionsProvider(tripId)).valueOrNull ?? const RouteSuggestions();
    final items = s.routes.take(kRouteSuggestMax).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: T.s5),
        SectionHeader(city.trim().isEmpty ? '다른 여행자의 동선' : '다른 여행자의 $city 동선'),
        for (final r in items)
          ListRow(
            key: ValueKey('route-sugg-${r.slug}'),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: TripinIcon(TI.route, size: 20, color: c.text2),
            ),
            title: r.title,
            meta: routeSuggestionMeta(r),
            trailing: TripinIcon(TI.chevronRight, size: 20, color: c.text3),
            onTap: () => GoRouter.of(context).push(sharedRoutePath(r.slug, recId: s.recId)),
          ),
      ],
    );
  }
}
