// T4a 장소 탭 부품(W4): 지도 띠 88 · 장소 행(161 고정 구성) · 스켈레톤 · 빈 상태.
import 'dart:async';

import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/haptics.dart';
import '../../../ui/graphics/scenes/empty_scene.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/map/paper_map.dart';
import '../../../ui/reel/reel_thumb.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/badge.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../ui/widgets/vote_control.dart';
import '../../../util/clock.dart';
import '../../../util/format.dart';
import 'common_parts.dart';

/// 행 높이(위 12 + 썸네일 85 + 8 + 투표 44 + 아래 12)
const double kTripPlaceRowH = 161;

// ---------------------------------------------------------------------------
// 지도 띠 88
// ---------------------------------------------------------------------------

/// 지도 띠 88(좌표 있는 장소의 릴스 핀 전부에 맞춤, 반경 16, 옆 20) + 오른쪽 위 '크게 보기' 칩. 누르면 R3.
/// 좌표 0곳이면 surface 88 + caption '장소를 찾으면 지도에 표시돼요'.
class TripMapStrip extends StatelessWidget {
  const TripMapStrip({super.key, required this.points, required this.controller, required this.onOpen, required this.title});

  final List<MapPoint> points;
  final PaperMapController controller;
  final VoidCallback onOpen;
  final String title;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    if (points.isEmpty) {
      return Container(
        height: 88,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
        child: Text('장소를 찾으면 지도에 표시돼요', style: t.caption.copyWith(color: c.text2)),
      );
    }
    // 작은 지도 그림 안 글자(저작권·실패 상자·칩)는 그래픽 글자 상한 1.3(§8.9) — 88 상자를 넘지 않게
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Pressable(
      onTap: onOpen,
      scale: 0.98,
      semanticsLabel: '여행 지도 크게 보기',
      child: SizedBox(
        height: 88,
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(T.rLg),
                  child: AbsorbPointer(
                    child: PaperMap(
                      points: points,
                      controller: controller,
                      interactive: false,
                      mini: true,
                      initialZoom: 14,
                      padding: const EdgeInsets.fromLTRB(28, 54, 28, 6), // 핀(약 48) 머리가 띠 위 끝에 잘리지 않게(I 통합 골든 확인)
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: T.s2,
              right: T.s2,
              child: ExcludeSemantics(child: MapExpandChip(colors: c, text: t)),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// '크게 보기' 칩(raised 알약 28, expand 16 + caption 600)
class MapExpandChip extends StatelessWidget {
  const MapExpandChip({super.key, required this.colors, required this.text});
  final TripinColors colors;
  final TripinText text;

  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: colors.raised, borderRadius: BorderRadius.circular(14), boxShadow: colors.shadow1, border: colors.outline),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TripinIcon(TI.expand, size: 16, color: colors.text1),
            const SizedBox(width: 4),
            Text('크게 보기', style: text.caption.copyWith(fontWeight: FontWeight.w600, color: colors.text1)),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// 장소 행
// ---------------------------------------------------------------------------

/// 행 메타: [상태 앞말, 요리·동네, 담은 사람(내가 담은 곳은 없음), 가게 이름] — 웹 places-tab rowMeta
String tripRowMeta(TripPlace p, bool? mine) {
  final st = p.save.place.status;
  final lead = st == PlaceStatus.analyzing ? '장소 찾는 중' : (st == PlaceStatus.noLocation ? '위치 확인 필요' : null);
  return [lead, placeMeta(p.save.place), adderText(p.addedBy, mine), placeSubline(p.save)]
      .whereType<String>()
      .where((x) => x.isNotEmpty)
      .join(' · ');
}

/// 뒤 자리 배지(의미 있을 때만): 방장 결정이 먼저('방장이 꼭 넣음'·'방장이 뺌') → 멤버 2명 이상이 모두 '꼭' → '모두 꼭',
/// 글쎄 ≥ 1이고 좋아요 + 꼭 ≥ 1 → '의견 갈림'(웹 rowBadge)
Widget? tripRowBadge(Votes v, int members, {String? decision}) {
  if (decision == 'include') return const TBadge('방장이 꼭 넣음', tone: BadgeTone.ink);
  if (decision == 'exclude') return const TBadge('방장이 뺌', tone: BadgeTone.neutral);
  if (members >= 2 && v.must >= members) return const TBadge('모두 꼭', tone: BadgeTone.accent);
  if (v.dislike >= 1 && v.like + v.must >= 1) return const TBadge('의견 갈림', tone: BadgeTone.warning);
  return null;
}

/// 장소 행(높이 161 고정 구성): 위 12 → [ReelThumb m 48×85 (Hero)] + 12 [제목 body1 600 2줄 · 메타 caption 1줄 · 배지]
/// → 8 → VoteControl(row 44)(x 80부터 오른쪽 20까지) → 아래 12.
/// 손: 누른 채 100ms 머묾 = onHold(true)(지도 띠 핀 강조) · 떼기 = onOpen · 꾹 = onLongPress(썸네일 사각, medium) · 투표 칸 = castVote.
class TripPlaceRow extends ConsumerStatefulWidget {
  const TripPlaceRow({
    super.key,
    required this.place,
    required this.tripId,
    required this.members,
    required this.heroTag,
    required this.onOpen,
    required this.onLongPress,
    required this.onHold,
    this.grow = false,
    this.leaving = false,
  });

  final TripPlace place;
  final int tripId;
  final int members;
  final String heroTag;
  final VoidCallback onOpen;
  final void Function(Rect thumbRect) onLongPress;
  final ValueChanged<bool> onHold;

  /// 이 탭이 보이는 동안 새로 들어온 행(0 → 행 높이 250ms 뒤 번쩍)
  final bool grow;

  /// 여행에서 빠져 접히는 중(150ms)
  final bool leaving;

  @override
  ConsumerState<TripPlaceRow> createState() => _TripPlaceRowState();
}

class _TripPlaceRowState extends ConsumerState<TripPlaceRow> {
  final GlobalKey _thumb = GlobalKey();
  int _rowFlash = 0;
  final List<int> _cellFlash = [0, 0, 0];
  DateTime _selfAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void didUpdateWidget(TripPlaceRow old) {
    super.didUpdateWidget(old);
    final a = old.place.votes, b = widget.place.votes;
    if (identical(a, b)) return;
    // 친구 투표(폴링) = 숫자만 바뀌고 그 칸 번쩍. 내 손으로 바꾼 직후 5초는 번쩍이지 않음(웹 SELF_MS)
    if (AppClock.within(_selfAt, const Duration(seconds: 5))) return;
    final changed = [a.like != b.like, a.dislike != b.dislike, a.must != b.must];
    if (!changed.contains(true)) return;
    for (var i = 0; i < 3; i++) {
      if (changed[i]) _cellFlash[i]++;
    }
  }

  void _vote(VoteValue? next) {
    _selfAt = AppClock.now();
    final actions = ref.read(actionsProvider);
    unawaited(runAction(context, () => actions.castVote(widget.tripId, widget.place.tripPlaceId, next), successHaptic: null));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final p = widget.place;
    final mine = mineOrUnknown(ref.watch(mySaveProvider(p.save.id)));
    final meta = tripRowMeta(p, mine);
    final badge = tripRowBadge(p.votes, widget.members, decision: p.decision);
    final title = Text(
      p.save.title,
      style: t.body1.copyWith(fontWeight: FontWeight.w600, color: c.text1),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final top = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => widget.onHold(true),
      onTapUp: (_) => widget.onHold(false),
      onTapCancel: () => widget.onHold(false),
      child: Pressable(
        onTap: widget.leaving ? null : widget.onOpen,
        onLongPress: widget.leaving
            ? null
            : () {
                final r = globalRectOf(_thumb.currentContext);
                if (r == null) return;
                Haptics.medium();
                widget.onLongPress(r);
              },
        scale: 0.98,
        semanticsLabel: [p.save.title, if (meta.isNotEmpty) meta].join(', '),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KeyedSubtree(key: _thumb, child: ReelThumb(save: p.save, size: ThumbSize.m, heroTag: widget.heroTag)),
            const SizedBox(width: T.s3),
            Expanded(
              child: ExcludeSemantics(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: T.thumbM.height),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      title,
                      const SizedBox(height: 2),
                      Text(meta, style: TripinText.ja(t.caption.copyWith(color: c.text2)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (badge != null) ...[const SizedBox(height: 6), badge],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final vote = LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 16) / 3;
        return Stack(
          children: [
            VoteControl(votes: p.votes, mine: p.myVote, size: VoteSize.row, disabled: widget.leaving, onVote: _vote),
            for (var i = 0; i < 3; i++)
              Positioned(
                left: i * (w + 8),
                width: w,
                top: 0,
                bottom: 0,
                child: IgnorePointer(child: FlashBox(seq: _cellFlash[i], radius: 22, child: const SizedBox.expand())),
              ),
          ],
        );
      },
    );
    return RowPresence(
      grow: widget.grow,
      leaving: widget.leaving,
      onGrown: () {
        if (mounted) setState(() => _rowFlash++);
      },
      child: FlashBox(
        seq: _rowFlash,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kTripPlaceRowH),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                top,
                const SizedBox(height: T.s2),
                // 투표 줄은 전체 폭(웹 places-tab 휴대폰 배치) — x 80부터면 칸이 91이라 '좋아요'가 잘림(보고서 contractChanges)
                vote,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 누른 채 100ms(kPressTimeout) — 행 머묾 판정 시간(시험용)
const Duration kRowHoldDelay = kPressTimeout;

// ---------------------------------------------------------------------------
// 스켈레톤 · 빈 상태
// ---------------------------------------------------------------------------

/// 장소 탭 자리: 16 + 지도 띠 88 + 12 + 정렬 줄 32 + 행 4(썸네일 48×85 + 이름·메타 + 투표 줄 44, 실제 행과 같은 칸)
class PlacesTabSkeleton extends StatelessWidget {
  const PlacesTabSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return SkeletonScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: T.s4),
          const Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: SkBox(h: 88, r: T.rLg)),
          const SizedBox(height: T.s3),
          const SizedBox(height: 32),
          for (var i = 0; i < 4; i++)
            SizedBox(
              height: kTripPlaceRowH,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SkBox(w: 48, h: 85, r: T.rSm),
                        const SizedBox(width: T.s3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              SkLine(t.body1, widthFactor: i.isOdd ? 0.52 : 0.68),
                              const SizedBox(height: 6),
                              SkLine(t.caption, widthFactor: i.isOdd ? 0.38 : 0.56),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: T.s2),
                    const SkBox(h: 44, r: 22),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 장소 0: 지도 띠·정렬 줄 숨김, 장면 + '저장한 장소 {k}곳에서 골라 담아요' + [장소 담기] + note.
/// k = 0이면 '아직 저장한 장소가 없어요' + [릴스 보내는 법 보기]. k를 모르면(저장 받는 중) 같은 높이의 빈 자리.
class TripPlacesEmpty extends StatefulWidget {
  const TripPlacesEmpty({super.key, required this.saves, required this.onPick, required this.onHowto, this.play = false});

  /// 내 장소 수(모르면 null)
  final int? saves;
  final void Function(Rect from) onPick;
  final void Function(Rect from) onHowto;
  final bool play;

  @override
  State<TripPlacesEmpty> createState() => _TripPlacesEmptyState();
}

class _TripPlacesEmptyState extends State<TripPlacesEmpty> {
  final GlobalKey _btn = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final k = widget.saves;
    if (k == null) return const SizedBox(height: 360);
    final zero = k == 0;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 360),
      child: Padding(
        padding: const EdgeInsets.only(top: T.s8, bottom: T.s6),
        child: StatusView(
          mode: StatusMode.section,
          scene: EmptySceneKind.places,
          scenePlay: widget.play,
          title: zero ? '아직 저장한 장소가 없어요' : '저장한 장소 $k곳에서 골라 담아요',
          note: 'DM으로 릴스를 보낼 때 이 여행을 고를 수도 있어요.',
          extra: Padding(
            padding: const EdgeInsets.only(top: T.s2),
            child: KeyedSubtree(
              key: _btn,
              child: TButton(
                zero ? '릴스 보내는 법 보기' : '장소 담기',
                icon: zero ? null : TI.plus,
                onPressed: () {
                  final r = globalRectOf(_btn.currentContext) ?? Rect.zero;
                  zero ? widget.onHowto(r) : widget.onPick(r);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
