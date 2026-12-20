// V1 몰입 보기의 여행 맥락 3종(명세 §7 V1 표 · SM10 · SM11, W4). 화면·레일·덮개·넘기기·Hero는 W2의 V1이 그리고,
// 여기서는 ViewerContext 계약으로 '내용'만 공급한다(투표 줄·위 줄 가운데·[되돌리기]·이동 줄·끝 카드·레일 행동·⋯ 메뉴).
//   trip  : 장소 탭 순 · '여행 장소 · i / n' · 레일 [지도][정보][원본][⋯] · 덮개 아래 VoteControl(bar 52)
//   vote  : 연 순간 '내가 투표 안 한 곳'(장소 탭 순, 친구가 새로 담은 곳은 끝에) · '남은 곳 ' + SplitFlap · [되돌리기] · VoteControl(big 56)
//           · 450ms 뒤 손을 대고 있지 않으면 다음 장(nextIfIdle) · 끝 카드 도장 '투표 완료'
//   route : 그날 정류장 순 · '{d}일차 · i / n' · 위 줄 아래 이동 줄 40(멈추면 점선이 그려지고 끝 번호 핀이 떨어짐) · 레일 [길찾기][지도][정보][원본][⋯]
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/hero_tags.dart';
import '../../copy/soon.dart';
import '../../data/models/models.dart';
import '../../data/poll/poll_scope.dart' show PollEvery;
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/launcher.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/graphics/split_flap.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/routes/hero_fade_page.dart' show HeroFadeRoute;
import '../../ui/sheets/pill_menu.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/toast.dart';
import '../../ui/widgets/vote_control.dart';
import '../../util/format.dart';
import '../place/open_place_face.dart';
import '../place/place_sheets.dart' show confirmRemovePlace, promptPlaceName;
import '../viewer/player_sheet.dart' show showPlayerSheet;
import '../viewer/viewer_context.dart';
import 'tabs/common_parts.dart';
import 'trip_map_screen.dart';

// ---------------------------------------------------------------------------
// 순서(장소 탭 '투표 많은 순' — 웹 places-tab sortIds)
// ---------------------------------------------------------------------------

/// 꼭 × 3 + 좋아요 − 글쎄
int placeScore(TripPlace p) => p.votes.must * 3 + p.votes.like - p.votes.dislike;

/// 장소 탭 순서(점수 높은 순, 같으면 담은 시각 최근 순)
List<int> sortTripPlaceIds(Iterable<TripPlace> places) {
  final list = [...places]..sort((a, b) {
      final s = placeScore(b).compareTo(placeScore(a));
      return s != 0 ? s : b.addedAt.compareTo(a.addedAt);
    });
  return [for (final p in list) p.tripPlaceId];
}

// 문구(웹·명세 그대로)
const _kNoCoordsText = '아직 지도에 없는 곳이에요';
const _kNoReelText = '원본 릴스 주소가 없어요';
const _kRemovedToast = '여행에서 뺐어요';
const _kVoteDoneStamp = '투표 완료';
const _kVoteDoneTitle = '모든 장소에 투표했어요';

String _voteName(VoteValue v) => switch (v) {
      VoteValue.like => '좋아요',
      VoteValue.dislike => '글쎄',
      VoteValue.must => '꼭',
    };

// ---------------------------------------------------------------------------
// 공통 바탕
// ---------------------------------------------------------------------------

/// 세 맥락이 함께 쓰는 것(여행 캐시 구독 · 담은 사람 · 레일 · ⋯ 메뉴 · 장소 면 바닥 투표 줄 · [지도]).
abstract class TripViewerBase extends ViewerContext {
  TripViewerBase(this.tripId);

  final int tripId;

  /// 마지막으로 본 값(여행에서 빠진 뒤에도 항목을 남기고 표시만 — removed)
  final Map<int, TripPlace> _last = {};

  @override
  ResKey get pollKey => ResKey.trip(tripId);

  @override
  Duration get pollEvery => PollEvery.trip;

  @override
  String get heroScope => HeroScope.trip(tripId);

  TripDetail? watchDetail(WidgetRef ref) => ref.watch(cachedProvider(ResKey.trip(tripId))).data as TripDetail?;

  /// 순서(tripPlaceId)를 지키며 최신 값으로 채움. 빠진 것은 마지막 값 + removed.
  List<ViewerItem> fill(TripDetail? d, List<int> order) {
    final byTp = {for (final p in d?.places ?? const <TripPlace>[]) p.tripPlaceId: p};
    byTp.forEach((k, v) => _last[k] = v);
    return [
      for (final id in order)
        if (byTp[id] != null)
          ViewerItem(save: byTp[id]!.save, tripId: tripId, tp: byTp[id])
        else if (_last[id] != null)
          ViewerItem(save: _last[id]!.save, tripId: tripId, tp: _last[id], removed: true),
    ];
  }

  @override
  bool canEdit(WidgetRef ref, ViewerItem item) => ref.read(mySaveProvider(item.save.id)) == MySave.yes;

  @override
  String? adderLine(WidgetRef ref, ViewerItem item) =>
      adderText(item.tp?.addedBy, mineOrUnknown(ref.read(mySaveProvider(item.save.id))));

  @override
  Widget faceBottom(BuildContext c, WidgetRef ref, ViewerItem item) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        child: TripVoteBar(tripId: tripId, tp: item.tp?.tripPlaceId ?? -1, fallback: item.tp, size: VoteSize.bar),
      );

  @override
  List<MenuEntry> menu(BuildContext c, WidgetRef ref, ViewerItem item) => tripPlaceMenu(c, ref, this, item);

  @override
  Future<void> openMap(BuildContext c, ViewerItem item, Rect photoRect) {
    final tp = item.tp?.tripPlaceId;
    if (tp == null) return Future.value();
    return openTripMapFrom(c, tripId, focusTpId: tp, photoRect: photoRect, save: item.save);
  }

  /// 레일 [지도] · [정보] · [원본] · [⋯](맥락마다 앞뒤를 더하거나 뺌)
  RailAction railMap(BuildContext c, ViewerItem item, {Rect Function()? photoRect}) {
    final has = item.save.place.lat != null && item.save.place.lng != null;
    return RailAction(
      icon: TI.map,
      label: '지도',
      semanticsLabel: '지도에서 보기',
      dimmed: !has,
      onTap: () {
        if (!has) {
          Haptics.warning();
          toast(_kNoCoordsText);
          return;
        }
        final size = MediaQuery.sizeOf(c);
        unawaited(openMap(c, item, photoRect?.call() ?? Offset.zero & size));
      },
    );
  }

  RailAction railInfo(BuildContext c, ViewerItem item) => RailAction(
        icon: TI.info,
        label: '정보',
        semanticsLabel: '장소 정보',
        onTap: () => unawaited(openPlaceFace(c, this, item)),
      );

  RailAction railOriginal(BuildContext c, ViewerItem item) {
    final url = item.save.embedUrl ?? item.save.reelUrl;
    return RailAction(
      icon: TI.reel,
      label: '원본',
      semanticsLabel: '원본 릴스 재생',
      dimmed: url == null,
      onTap: () {
        if (url == null) {
          toast(_kNoReelText);
          return;
        }
        unawaited(openOriginalReel(c, item.save));
      },
    );
  }

  RailAction railMore(BuildContext c, WidgetRef ref, ViewerItem item) => RailAction(
        icon: TI.more,
        label: '',
        semanticsLabel: '더보기',
        onTap: () => unawaited(showPillMenu(c, entries: [MenuHeader(item.save.title), ...menu(c, ref, item)])),
      );
}

/// 원본 릴스 = W2 플레이어 시트(재생 원·V2 [릴스 보기]와 같은 시트, §7 V1). I 통합에서 바깥 열기 임시 길을 바꿈.
Future<void> openOriginalReel(BuildContext c, Save save) async {
  if ((save.embedUrl ?? '').isEmpty && (save.reelUrl ?? '').isEmpty) return;
  await showPlayerSheet(c, save);
}

/// 여행 맥락 ⋯ 줄(명세 M1 '여행 맥락 줄', 웹 place-menu.tsx): '여행에서 빼기'(danger → P4) · '이름 고치기'(canEdit) · '인스타에서 열기' · 준비 중 '예약'.
List<MenuEntry> tripPlaceMenu(BuildContext c, WidgetRef ref, TripViewerBase ctx, ViewerItem item) {
  final tp = item.tp?.tripPlaceId;
  final save = item.save;
  final detail = ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(ctx.tripId));
  final owner = detail?.trip.isOwner ?? false;
  String? decision;
  for (final p in detail?.places ?? const <TripPlace>[]) {
    if (p.tripPlaceId == tp) decision = p.decision;
  }
  Future<void> decide(String? d, String done) async {
    await runAction(c, () => ref.read(actionsProvider).decidePlace(ctx.tripId, tp!, d), success: done);
  }

  return [
    // 방장 결정: 투표와 상관없이 일정에 꼭 넣거나 뺀다(멤버의 거부권보다 먼저)
    if (tp != null && owner && !item.removed) ...[
      if (decision != 'include') MenuAction(TI.star, '방장 결정: 꼭 넣기', () => unawaited(decide('include', '일정에 꼭 넣을게요'))),
      if (decision != 'exclude') MenuAction(TI.minus, '방장 결정: 일정에서 빼기', () => unawaited(decide('exclude', '일정에서 뺄게요'))),
      if (decision != null) MenuAction(TI.close, '방장 결정 지우기', () => unawaited(decide(null, '방장 결정을 지웠어요'))),
    ],
    if (tp != null && !item.removed) MenuAction(TI.trash, '여행에서 빼기', () => unawaited(removeFromTripFlow(c, ref, ctx.tripId, tp)), danger: true),
    if (ctx.canEdit(ref, item)) MenuAction(TI.edit, '이름 고치기', () => unawaited(promptPlaceName(c, save))),
    if (save.reelUrl != null) MenuAction(TI.externalIcon, '인스타에서 열기', () => unawaited(openInstagram(save.reelUrl!))),
    const MenuSoon(SoonId.reservation),
  ];
}

/// P4 여행에서 빼기: [빼기] 기다림 → removeTripPlace → 시트 닫힘 → 열린 V1·V2 닫힘 → (장소 탭 행 150ms 접힘) → 토스트 '여행에서 뺐어요' + light.
Future<void> removeFromTripFlow(BuildContext c, WidgetRef ref, int tripId, int tp) async {
  final actions = ref.read(actionsProvider);
  final nav = Navigator.of(c);
  final ok = await confirmRemovePlace(c, onConfirm: () => actions.removeTripPlace(tripId, tp));
  if (!ok) return;
  // 열린 몰입 보기·장소 면(HeroFadeRoute)을 닫는다 — 장소 탭에서 연 메뉴면 아무것도 닫지 않음
  if (nav.mounted) nav.popUntil((r) => r is! HeroFadeRoute);
  toast(_kRemovedToast, tone: ToastTone.success);
  Haptics.light();
}

// ---------------------------------------------------------------------------
// 투표 줄(덮개 아래 · 장소 면 바닥)
// ---------------------------------------------------------------------------

/// 여행 장소 하나의 투표 줄. 캐시의 최신 표를 그리고, 누르면 castVote(같은 칸 다시 = 취소). 햅틱은 VoteControl이 낸다.
/// 실패하면 그 투표가 되돌려지고(actions) 토스트 + error. onCast를 주면 그쪽이 쓰기를 맡는다(투표 맥락의 자동 넘김·되돌리기).
class TripVoteBar extends ConsumerWidget {
  const TripVoteBar({super.key, required this.tripId, required this.tp, this.fallback, this.size = VoteSize.bar, this.onCast, this.onViewer = false});

  final int tripId;
  final int tp;

  /// 캐시에 없을 때(빠진 장소) 그릴 마지막 값
  final TripPlace? fallback;
  final VoteSize size;
  final void Function(VoteValue? next, TripPlace place)? onCast;

  /// 몰입 보기 위(검정 위 — 고르지 않은 칸 바탕을 흰 18%로)
  final bool onViewer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(cachedProvider(ResKey.trip(tripId))).data as TripDetail?;
    TripPlace? live;
    for (final p in d?.places ?? const <TripPlace>[]) {
      if (p.tripPlaceId == tp) live = p;
    }
    final p = live ?? fallback;
    if (p == null) return SizedBox(height: VoteControl.heightOf(size));
    final control = VoteControl(
      votes: p.votes,
      mine: p.myVote,
      size: size,
      disabled: live == null,
      onVote: (next) {
        final cb = onCast;
        if (cb != null) {
          cb(next, p);
          return;
        }
        final actions = ref.read(actionsProvider);
        unawaited(runAction(context, () => actions.castVote(tripId, tp, next), successHaptic: null));
      },
    );
    final bar = Semantics(container: true, label: '${p.save.title} 투표', child: control);
    if (!onViewer) return bar;
    // 몰입 보기(검정) 위에서는 다크 색으로 — 고른 칸이 흰색, 나머지는 어두운 면(라이트의 잉크 칸은 검정 위에서 묻힘)
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(extensions: [TripinColors.dark, TripinText.of(context)]),
      child: bar,
    );
  }
}

// ---------------------------------------------------------------------------
// trip — 여행 장소 몰입 보기(T4a 행 떼기 · R3 미리보기 카드)
// ---------------------------------------------------------------------------

class TripViewerContext extends TripViewerBase {
  TripViewerContext(super.tripId, List<int> order) : _order = List.of(order);

  final List<int> _order;

  @override
  ViewerKind get kind => ViewerKind.trip;

  @override
  List<ViewerItem> items(WidgetRef ref) => fill(watchDetail(ref), _order);

  @override
  String topLabel(int index, int total) => '여행 장소 · ${index + 1} / $total';

  @override
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => [
        railMap(c, item),
        railInfo(c, item),
        railOriginal(c, item),
        railMore(c, ref, item),
      ];

  @override
  Widget? overlayFooter(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => TripVoteBar(
        tripId: tripId,
        tp: item.tp?.tripPlaceId ?? -1,
        fallback: item.tp,
        size: VoteSize.bar,
        onViewer: true,
      );
}

// ---------------------------------------------------------------------------
// vote — 넘기며 투표(SM10)
// ---------------------------------------------------------------------------

class VoteViewerContext extends TripViewerBase {
  /// order = 연 순간 '내가 투표 안 한 곳'(장소 탭 순), known = 연 순간 여행에 있던 장소 전부(그 밖은 새로 담긴 곳 → 끝에 붙임)
  VoteViewerContext(super.tripId, List<int> order, Set<int> known)
      : _order = List.of(order),
        _known = {...known};

  final List<int> _order;
  final Set<int> _known;

  /// 되돌리기 더미(이 맥락에서 고른 투표 — 장소와 그때의 페이지)
  final List<({int tp, int index})> _undo = [];
  final ValueNotifier<int> undoCount = ValueNotifier(0);
  int _remaining = 0;

  /// 남은 곳(내가 아직 투표 안 한, 빠지지 않은 곳)
  int get remaining => _remaining;

  @override
  ViewerKind get kind => ViewerKind.vote;

  @override
  List<ViewerItem> items(WidgetRef ref) {
    final d = watchDetail(ref);
    if (d != null) {
      final fresh = [for (final p in d.places) if (!_known.contains(p.tripPlaceId)) p]..sort((a, b) => a.addedAt.compareTo(b.addedAt));
      for (final p in fresh) {
        _known.add(p.tripPlaceId);
        if (p.myVote == null) _order.add(p.tripPlaceId);
      }
    }
    final list = fill(d, _order);
    _remaining = list.where((i) => !i.removed && i.tp?.myVote == null).length;
    return list;
  }

  @override
  String topLabel(int index, int total) => '남은 곳 $_remaining';

  @override
  Widget topCenter(BuildContext c, WidgetRef ref, int index, int total) {
    final colors = TripinColors.of(c);
    final style = TripinText.of(c).caption.copyWith(fontWeight: FontWeight.w600, color: colors.onViewer2);
    return Semantics(
      label: topLabel(index, total),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('남은 곳 ', style: style),
          SplitFlap(value: '$_remaining', tone: SplitFlapTone.plain, style: TripinText.tabular(style)),
        ],
      ),
    );
  }

  @override
  Widget? topTrailing(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => ValueListenableBuilder<int>(
        valueListenable: undoCount,
        builder: (context, n, _) => n == 0
            ? const SizedBox.shrink()
            : Center(child: TTextButton('되돌리기', color: TripinColors.of(context).onScrim, onPressed: () => undoLast(ref, ctl))),
      );

  @override
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => [railInfo(c, item), railOriginal(c, item)];

  @override
  Widget? overlayFooter(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) {
    final tp = item.tp;
    if (tp == null) return null;
    return Semantics(
      customSemanticsActions: {const CustomSemanticsAction(label: '다음 장소'): ctl.next},
      child: TripVoteBar(
        tripId: tripId,
        tp: tp.tripPlaceId,
        fallback: tp,
        size: VoteSize.big,
        onViewer: true,
        onCast: (next, place) => cast(c, ref, ctl, place, next),
      ),
    );
  }

  /// 투표 칸 누름: castVote → 450ms 뒤 손을 대고 있지 않으면 다음 장(VoiceOver면 넘기지 않고 결과만 알림).
  /// 실패하면 그 투표가 되돌려지고(actions) 토스트 + error, 자동 넘김 취소(이미 넘어갔으면 그 장으로 돌아옴).
  void cast(BuildContext c, WidgetRef ref, ViewerControls ctl, TripPlace place, VoteValue? next) {
    final tp = place.tripPlaceId;
    final at = ctl.index;
    if (next != null) {
      _undo.add((tp: tp, index: at));
    } else {
      _undo.removeWhere((e) => e.tp == tp);
    }
    undoCount.value = _undo.length;
    final a11y = MediaQuery.accessibleNavigationOf(c);
    final view = View.of(c);
    final left = _remaining - (place.myVote == null && next != null ? 1 : 0) + (place.myVote != null && next == null ? 1 : 0);
    final run = ref.read(actionsProvider).castVote(tripId, tp, next);
    if (next != null) {
      if (a11y) {
        unawaited(SemanticsService.sendAnnouncement(view, '${_voteName(next)} 골랐어요, 남은 곳 $left', TextDirection.ltr));
      } else {
        ctl.nextIfIdle(const Duration(milliseconds: 450));
      }
    }
    unawaited(run.then<void>((_) {}, onError: (Object e) {
      reportActionError(e);
      _undo.removeWhere((x) => x.tp == tp && x.index == at);
      undoCount.value = _undo.length;
      if (next == null) return;
      if (ctl.index == at) {
        // 아직 넘어가지 않았으면 기다리던 자동 넘김을 새 (긴) 대기로 덮어 취소한다(nextIfIdle은 앞 대기를 버린다)
        ctl.nextIfIdle(const Duration(days: 1));
      } else if (ctl.index == at + 1) {
        ctl.prev();
      }
    }));
  }

  /// [되돌리기]: 마지막 투표를 null로(이 맥락에 들어온 곳은 원래 투표가 없었으므로 정확히 처음 상태) + 그 장으로 page 스프링 거꾸로 + selection.
  void undoLast(WidgetRef ref, ViewerControls ctl) {
    if (_undo.isEmpty) return;
    final e = _undo.removeLast();
    undoCount.value = _undo.length;
    Haptics.selection();
    unawaited(ref.read(actionsProvider).castVote(tripId, e.tp, null).then<void>((_) {}, onError: reportActionError));
    if (ctl.index == e.index + 1) {
      ctl.prev();
    } else if (ctl.index != e.index) {
      ctl.jumpTo(e.index);
    }
  }

  @override
  Widget? endCard(BuildContext c, WidgetRef ref, ViewerControls ctl) => VoteEndCard(ctl: ctl, atEnd: ctl.count > 0 && ctl.index >= ctl.count - 1);
}

/// 투표 끝 카드: 도장 '투표 완료' 쾅(heavy + 80ms success) + title2 '모든 장소에 투표했어요' + 바닥 [닫기](L).
/// 이 장에 닿는 순간(atEnd) 한 번 찍는다. 움직임 줄이기면 끝 모습(햅틱은 그대로 — 결과 신호).
class VoteEndCard extends StatefulWidget {
  const VoteEndCard({super.key, required this.ctl, required this.atEnd});

  final ViewerControls ctl;
  final bool atEnd;

  @override
  State<VoteEndCard> createState() => _VoteEndCardState();
}

class _VoteEndCardState extends State<VoteEndCard> {
  bool _stamped = false;
  bool _play = false;

  @override
  void initState() {
    super.initState();
    if (widget.atEnd) WidgetsBinding.instance.addPostFrameCallback((_) => _stamp());
  }

  @override
  void didUpdateWidget(VoteEndCard old) {
    super.didUpdateWidget(old);
    if (widget.atEnd && !_stamped) WidgetsBinding.instance.addPostFrameCallback((_) => _stamp());
  }

  void _stamp() {
    if (!mounted || _stamped) return;
    final reduce = reduceMotion(context);
    setState(() {
      _stamped = true;
      _play = !reduce;
    });
    if (reduce) _haptics();
  }

  void _haptics() {
    Haptics.heavy();
    Timer(const Duration(milliseconds: 80), Haptics.success);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 120,
                  child: Center(
                    child: _stamped
                        ? PassportStamp(
                            text: _kVoteDoneStamp,
                            mark: StampMark.check,
                            size: 96,
                            play: _play,
                            delay: const Duration(milliseconds: 150),
                            seed: 7,
                            onStamp: _haptics,
                            semanticsLabel: _kVoteDoneStamp,
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: T.s6),
                Semantics(
                  header: true,
                  child: Text(_kVoteDoneTitle, style: t.title2.copyWith(color: c.onScrim), textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: T.gutter,
          right: T.gutter,
          bottom: mq.padding.bottom + T.s4,
          child: _ViewerButton(label: '닫기', onTap: () => unawaited(widget.ctl.close())),
        ),
      ],
    );
  }
}

/// 검정 몰입 보기 위의 L 버튼(흰 바탕 · 검정 글자 — 잉크 버튼은 검정 위에서 묻힘)
class _ViewerButton extends StatelessWidget {
  const _ViewerButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: onTap,
      semanticsLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: T.hL),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.onScrim, borderRadius: BorderRadius.circular(T.hL / 2)),
        child: ExcludeSemantics(child: Text(label, style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.viewerBg))),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// route — 동선 따라 넘기기(SM11)
// ---------------------------------------------------------------------------

class RouteViewerContext extends TripViewerBase {
  RouteViewerContext(super.tripId, this.dayIndex);

  final int dayIndex;

  /// 마지막으로 멈춘 장(이동 줄이 그 신호로 그려짐)
  final ValueNotifier<int?> settledIndex = ValueNotifier(null);

  @override
  ViewerKind get kind => ViewerKind.route;

  @override
  String get heroScope => HeroScope.plan(tripId);

  Plan? _plan;

  @override
  List<ViewerItem> items(WidgetRef ref) {
    final plan = ref.watch(cachedProvider(ResKey.plan(tripId))).data as Plan?;
    final d = watchDetail(ref);
    _plan = plan ?? _plan;
    final days = _plan?.days ?? const <PlanDay>[];
    if (dayIndex < 0 || dayIndex >= days.length) return const [];
    final stops = days[dayIndex].stops;
    final byTp = {for (final p in d?.places ?? const <TripPlace>[]) p.tripPlaceId: p};
    byTp.forEach((k, v) => _last[k] = v);
    return [
      for (var i = 0; i < stops.length; i++)
        if ((byTp[stops[i].id] ?? _last[stops[i].id]) != null)
          ViewerItem(
            save: (byTp[stops[i].id] ?? _last[stops[i].id])!.save,
            tripId: tripId,
            tp: byTp[stops[i].id] ?? _last[stops[i].id],
            stop: stops[i],
            prevStop: i > 0 ? stops[i - 1] : null,
            dayIndex: dayIndex,
            stopIndex: i,
            removed: byTp[stops[i].id] == null,
          ),
    ];
  }

  /// 정류장 순번(0부터) → 항목 위치(저장을 못 찾은 정류장은 빠지므로)
  int indexOfStop(WidgetRef ref, int stopIndex) {
    final list = items(ref);
    final i = list.indexWhere((x) => x.stopIndex == stopIndex);
    return i < 0 ? 0 : i;
  }

  @override
  String topLabel(int index, int total) => '${dayIndex + 1}일차 · ${index + 1} / $total';

  @override
  Widget? topExtra(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) {
    final plan = _plan;
    final stop = item.stop;
    final i = item.stopIndex;
    if (plan == null || stop == null || i == null) return null;
    final leg = legText(plan, i, stop);
    if (leg == null) return null;
    final free = freeTimeText(item.prevStop, stop);
    return RouteLegLine(
      key: ValueKey('leg:${item.key}'),
      index: ctl.index,
      num: i + 1,
      fromStay: i == 0,
      text: free == null ? leg : '$leg · $free',
      settled: settledIndex,
    );
  }

  @override
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) {
    final url = item.stop?.directionsUrl;
    return [
      RailAction(
        icon: TI.directions,
        label: '길찾기',
        semanticsLabel: '길찾기',
        dimmed: url == null,
        onTap: url == null ? null : () => unawaited(openMapUrl(url)),
      ),
      railMap(c, item),
      railInfo(c, item),
      railOriginal(c, item),
      railMore(c, ref, item),
    ];
  }

  @override
  Future<void> openMap(BuildContext c, ViewerItem item, Rect photoRect) {
    final tp = item.tp?.tripPlaceId;
    if (tp == null) return Future.value();
    return openTripMapFrom(c, tripId, dayIndex: dayIndex, focusTpId: tp, photoRect: photoRect, save: item.save);
  }

  @override
  void onSettled(BuildContext c, ViewerItem item, int index) => settledIndex.value = index;
}

/// 이동 줄 40(SM11): scrim 알약 안에 [앞 표시] ─ ─ ─ [번호 핀] + '걸어서 3분 · 0.2km'.
/// 이 장이 멈추면(settled == index) 점선이 왼쪽 → 오른쪽으로 그려지고(700ms Ease.inOut) 끝 번호 핀 16이 떨어짐. 줄이기면 끝 모습.
class RouteLegLine extends StatefulWidget {
  const RouteLegLine({
    super.key,
    required this.index,
    required this.num,
    required this.fromStay,
    required this.text,
    required this.settled,
  });

  /// 이 장의 페이지 위치
  final int index;

  /// 도착 번호(1부터)
  final int num;

  /// 첫 정류장(출발점에서 옴)
  final bool fromStay;
  final String text;
  final ValueListenable<int?> settled;

  @override
  State<RouteLegLine> createState() => _RouteLegLineState();
}

class _RouteLegLineState extends State<RouteLegLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Dur.draw);
  bool _played = false;
  bool _pin = false;

  @override
  void initState() {
    super.initState();
    widget.settled.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    widget.settled.removeListener(_check);
    _c.dispose();
    super.dispose();
  }

  void _check() {
    if (!mounted || _played || widget.settled.value != widget.index) return;
    _played = true;
    if (reduceMotion(context)) {
      _c.value = 1;
      setState(() => _pin = true);
      return;
    }
    _c.forward().whenCompleteOrCancel(() {
      if (mounted) setState(() => _pin = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final reduce = reduceMotion(context);
    final style = t.caption.copyWith(fontWeight: FontWeight.w600, color: c.onScrim);
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: Align(
        alignment: Alignment.center,
        child: Container(
          height: 32,
          margin: const EdgeInsets.symmetric(horizontal: T.s4),
          padding: const EdgeInsets.symmetric(horizontal: T.s3),
          decoration: BoxDecoration(color: c.scrim, borderRadius: BorderRadius.circular(16)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 앞 표시: 출발점(숙소·시내 중심) = 숙소 핀 모양, 그 밖 = 앞 번호
              SizedBox.square(
                dimension: 18,
                child: widget.fromStay
                    ? const PinGlyph(kind: PinKind.stay, size: 18)
                    : PinGlyph(kind: PinKind.number, num: widget.num - 1, size: 18),
              ),
              SizedBox(
                width: 44,
                height: 18,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) => RouteLine(
                    points: const [Offset(4, 9), Offset(40, 9)],
                    curve: 0,
                    progress: reduce ? 1 : Ease.inOut.transform(_c.value),
                    dash: RouteDash.dot,
                    width: 2.5,
                    color: c.onScrim,
                  ),
                ),
              ),
              SizedBox(
                width: 18,
                height: 18,
                child: _pin
                    ? PinDrop(kind: PinKind.number, num: widget.num, size: 16, play: !reduce, ripple: false)
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: T.s2),
              Flexible(child: Text(widget.text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}
