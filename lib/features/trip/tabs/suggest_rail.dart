// 장소 탭 아래 '내 저장에서 골랐어요' 줄(GET /trips/:id/suggestions): 내 저장 가운데 이 여행에 어울리는 곳을 서버가 골라 준다.
// - 묶음 머리 44('내 저장에서 골랐어요' + 오른쪽 'n곳') → 가로 줄(높이 고정 284): 카드 = 릴스 카드 s(104×185) + 이름 1줄 + 까닭 1줄 + [담기] 40.
// - [담기]는 그 카드만 점 세 개 → 담기면 줄에서 빠지고(서버가 담은 곳을 뺀 목록을 다시 줌) 토스트 '{이름}{을/를} 담았어요'.
//   담을 때 추천 번호(recId)와 surface 'suggest'를 함께 보낸다.
// - 추천이 없거나 못 받았으면 머리째 그리지 않는다(자리도 없음). 많아도 처음 12곳만 — 나머지는 알약 +의 '장소 담기'에서 고른다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/reel/reel_card.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../util/format.dart';

const kSuggestTitle = '내 저장에서 골랐어요';

/// 줄에 보이는 가장 많은 수
const kSuggestMax = 12;

/// 가로 줄 높이(카드 185 + 6 + 이름 18 + 까닭 16 + 8 + 버튼 40 + 아래 11)
const double kSuggestRailHeight = 284;

/// 줄에 그릴 추천: 이미 담긴 저장을 빼고(다시 받기 전에도 바로 빠지게) 처음 12곳.
List<Suggestion> shownSuggestions(List<Suggestion> all, TripDetail? detail) {
  final inTrip = {for (final p in detail?.places ?? const <TripPlace>[]) p.save.id};
  return [for (final s in all) if (!inTrip.contains(s.saveId)) s].take(kSuggestMax).toList();
}

/// 카드 이름: 가게 이름 → 릴스 글 첫 줄
String suggestName(Suggestion s) => reelPlaceName(s.save) ?? reelCaption(s.save);

/// 담은 뒤 토스트: '{이름}을 담았어요'(이름이 길면 줄임)
String suggestAddedText(Suggestion s) {
  final n = clipName(suggestName(s), 14, JosaPair.eulReul);
  return n.name.isEmpty ? '여행에 담았어요' : '${n.name}${n.particle} 담았어요';
}

class TripSuggestRail extends ConsumerStatefulWidget {
  const TripSuggestRail({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<TripSuggestRail> createState() => _TripSuggestRailState();
}

class _TripSuggestRailState extends ConsumerState<TripSuggestRail> {
  final Set<int> _adding = {};

  Future<void> _add(Suggestion s) async {
    if (_adding.contains(s.saveId)) return;
    setState(() => _adding.add(s.saveId));
    await runAction(
      context,
      () => ref.read(actionsProvider).addPlacesToTrip(
            widget.tripId,
            [s.saveId],
            recIds: s.recId == null ? null : {s.saveId: s.recId!},
            surface: 'suggest',
          ),
      success: suggestAddedText(s),
    );
    if (mounted) setState(() => _adding.remove(s.saveId));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final detail = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final items = shownSuggestions(ref.watch(suggestionsProvider(widget.tripId)).valueOrNull ?? const [], detail);
    if (items.isEmpty) return const SizedBox.shrink();
    final w = T.reelS.width;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: T.s5),
        SectionHeader(kSuggestTitle, note: '${items.length}곳'),
        SizedBox(
          height: kSuggestRailHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: T.s3),
            itemBuilder: (context, i) {
              final s = items[i];
              final name = suggestName(s);
              return Semantics(
                key: ValueKey('suggest-${s.saveId}'),
                container: true,
                label: [name, if (s.reason.isNotEmpty) s.reason].join(', '),
                child: SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ExcludeSemantics(child: ReelCard(save: s.save, size: ReelSize.s, bare: true)),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 18,
                        child: ExcludeSemantics(
                          child: JaText(name, style: t.captionStrong.copyWith(color: c.text1), maxLines: 1),
                        ),
                      ),
                      SizedBox(
                        height: 16,
                        child: ExcludeSemantics(
                          child: Text(s.reason, style: t.micro.copyWith(color: c.accentText), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      const SizedBox(height: T.s2),
                      TButton(
                        '담기',
                        size: TButtonSize.s,
                        tone: TButtonTone.secondary,
                        full: true,
                        loading: _adding.contains(s.saveId),
                        semanticsLabel: '$name 담기',
                        onPressed: () => _add(s),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
