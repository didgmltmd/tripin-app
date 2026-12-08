// V2 장소 면(명세 §7 V2, W2). 종이 바탕, 세로 스크롤만(이웃 장소로 넘기지 않음).
//  TopBar 56(← · 제목(머리 카드가 가려진 뒤 페이드 인) · ⋯) → 머리(릴스 카드 140×249 Hero bare + 오른쪽 칸) → 메타 1줄
//  → 위치 블록 350×160 → [길찾기][구글 지도](M secondary 2칸, 찾음일 때만) → 정보 줄(주소·가격대·영업시간 ▾·하이라이트) → 캡션 상자
//  → 바닥 고정 줄(ctx.faceBottom).
// SM18: V1 사진 → 머리 카드(같은 Hero 태그). 오른쪽 칸·아래 내용은 Hero 진행 30%부터 오른쪽 40에서 페이드 인.
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/hero_tags.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/disclosure.dart';
import '../../ui/widgets/icon_btn.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/top_bar.dart';
import '../../util/format.dart';
import '../places/filters.dart' show hasCoords;
import '../viewer/player_sheet.dart';
import '../viewer/viewer_context.dart';
import '../viewer/viewer_overlay.dart' show placeHeadMeta;
import 'location_block.dart';
import 'open_link.dart';
import 'place_sheets.dart';

/// 찾은 출처(웹 reel.tsx placeSource): found → user면 '직접 적은 이름으로 찾았어요', 그 밖 '캡션에서 찾은 장소예요'
/// / no_location이고 user가 아니면 '캡션에서 찾은 장소예요' / 그 밖 없음.
String? placeSource(Save save, bool relocating) {
  final p = save.place;
  if (relocating) return null;
  if (p.status == PlaceStatus.found) return p.source == 'user' ? '직접 적은 이름으로 찾았어요' : '캡션에서 찾은 장소예요';
  if (p.status == PlaceStatus.noLocation && p.source != 'user') return '캡션에서 찾은 장소예요';
  return null;
}

/// '3시간 전에 보냄 · 37초' · '방금 보냄'(웹 reelMeta)
String reelMetaLine(Save save) {
  final when = ago(save.createdAt);
  final sent = when == '방금' ? '방금 보냄' : '$when에 보냄';
  return save.duration != null ? '$sent · ${save.duration}초' : sent;
}

class PlaceFaceScreen extends ConsumerStatefulWidget {
  const PlaceFaceScreen({super.key, required this.ctx, required this.item});
  final ViewerContext ctx;
  final ViewerItem item;

  @override
  ConsumerState<PlaceFaceScreen> createState() => _PlaceFaceScreenState();
}

class _PlaceFaceScreenState extends ConsumerState<PlaceFaceScreen> {
  final ScrollController _scroll = ScrollController();
  bool _titleShown = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final shown = _scroll.hasClients && _scroll.offset > T.reelFaceHead.height - 24;
      if (shown != _titleShown) setState(() => _titleShown = shown);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  ViewerItem _live() {
    final items = widget.ctx.items(ref);
    for (final i in items) {
      if (i.key == widget.item.key) return i;
    }
    return widget.item;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final ctx = widget.ctx;
    final item = _live();
    final save = item.save;
    final relocating = ref.watch(relocatingProvider).isRelocating(save.id);
    final mine = ref.watch(mySaveProvider(save.id));
    final canEdit = ctx.canEdit(ref, item);
    final readonly = ctx.kind == ViewerKind.readonly;
    final route = ModalRoute.of(context);
    final anim = route?.animation ?? kAlwaysCompleteAnimation;
    final reduce = reduceMotion(context);
    final enter = reduce ? anim : CurvedAnimation(parent: anim, curve: const Interval(0.3, 1, curve: Ease.out));
    Widget slideIn(Widget child) => FadeTransition(
          opacity: enter,
          child: AnimatedBuilder(
            animation: enter,
            child: child,
            builder: (context, child) => Transform.translate(offset: Offset(reduce ? 0 : 40 * (1 - enter.value), 0), child: child),
          ),
        );

    final local = placeSubline(save);
    final source = placeSource(save, relocating);
    final notPlace = save.place.status == PlaceStatus.notPlace;
    final cat = c.cat(save.place.category);
    final hasReel = (save.embedUrl ?? '').isNotEmpty || (save.reelUrl ?? '').isNotEmpty;
    final adder = ctx.adderLine(ref, item);
    final meta = placeHeadMeta(save, adder);
    final topH = TopBar.heightOf(context) + OfflineBand.inset(context);

    final head = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: T.reelFaceHead.width,
          child: ReelCard(
            save: save,
            bare: true,
            relocating: relocating,
            active: true,
            heroTag: reelHeroTag(ctx.heroScope, save.id),
            onTap: hasReel ? () => showPlayerSheet(context, save) : null,
          ),
        ),
        const SizedBox(width: T.s4),
        Expanded(
          child: slideIn(
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: T.reelFaceHead.height),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: T.s2),
                    decoration: BoxDecoration(color: notPlace ? c.surface : cat.bg, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TripinIcon(notPlace ? TI.reel : categoryIcon(save.place.category), size: 14, color: notPlace ? c.text2 : cat.fg),
                        const SizedBox(width: T.s1),
                        Text(
                          notPlace ? '릴스' : catLabel(save.place.category),
                          style: t.micro.copyWith(fontWeight: FontWeight.w700, color: notPlace ? c.text2 : cat.fg),
                        ),
                      ],
                    ),
                  ),
                  if (local != null) ...[
                    const SizedBox(height: T.s2),
                    JaText(local, style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.text2), maxLines: 2),
                  ],
                  const SizedBox(height: T.s1),
                  Semantics(
                    header: true,
                    child: Text(TripinText.keepAll(save.title), style: t.title2.copyWith(color: c.text1), maxLines: 3, overflow: TextOverflow.ellipsis),
                  ),
                  if (source != null) ...[
                    const SizedBox(height: T.s2),
                    Row(
                      children: [
                        TripinIcon(save.place.status == PlaceStatus.found ? TI.checkCircle : TI.info, size: 16, color: c.success),
                        const SizedBox(width: T.s1),
                        Flexible(child: Text(source, style: t.caption.copyWith(color: c.text2))),
                      ],
                    ),
                  ],
                  const SizedBox(height: T.s1),
                  Text(reelMetaLine(save), style: TripinText.tabular(t.caption.copyWith(color: c.text3))),
                  if (hasReel) ...[
                    const SizedBox(height: T.s3),
                    TButton('릴스 보기', size: TButtonSize.s, tone: TButtonTone.secondary, icon: TI.play, onPressed: () => showPlayerSheet(context, save)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final p = save.place;
    final dir = hasCoords(save) ? p.directionsUrl : null;
    final showButtons = !relocating && p.status != PlaceStatus.analyzing && p.status != PlaceStatus.notPlace && (dir != null || p.mapsUrl != null);
    final hours = (p.hours ?? const <String>[]).where((h) => h.trim().isNotEmpty).toList();
    final highlights = p.highlights.where((h) => h.trim().isNotEmpty).toList();
    final info = <Widget>[
      if ((p.address ?? '').isNotEmpty) InfoRow(TI.address, JaText(p.address!, style: t.body2.copyWith(color: c.text1), maxLines: 3)),
      if ((p.price ?? '').isNotEmpty) InfoRow(TI.price, Text(p.price!, style: t.body2.copyWith(color: c.text1))),
      if (hours.isNotEmpty)
        InfoRow(
          TI.hours,
          Disclosure(
            '영업시간',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final h in hours) JaText(h, style: TripinText.tabular(t.body2.copyWith(color: c.text1)), maxLines: 2)],
            ),
          ),
        ),
      if (highlights.isNotEmpty) InfoRow(TI.info, JaText(highlights.join(' · '), style: t.body2.copyWith(color: c.text1), maxLines: 4)),
    ];
    final caption = (save.caption ?? '').trim();

    final below = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (meta.isNotEmpty) ...[
          const SizedBox(height: T.s4),
          Text(meta, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: T.s3),
        LocationBlock(
          save: save,
          canEdit: canEdit,
          relocating: relocating,
          addedBy: item.tp?.addedBy,
          mine: mine,
          readonly: readonly,
          onMap: readonly ? null : (rect) => ctx.openMap(context, item, rect),
        ),
        if (showButtons) ...[
          const SizedBox(height: T.s3),
          Row(
            children: [
              if (dir != null)
                Expanded(
                  child: TButton('길찾기', size: TButtonSize.m, tone: TButtonTone.secondary, icon: TI.directions, full: true, onPressed: () => openExternal(dir, map: true)),
                ),
              if (dir != null && p.mapsUrl != null) const SizedBox(width: T.s2),
              if (p.mapsUrl != null)
                Expanded(
                  child: TButton('구글 지도', size: TButtonSize.m, tone: TButtonTone.secondary, icon: TI.externalIcon, full: true, onPressed: () => openExternal(p.mapsUrl!, map: true)),
                ),
            ],
          ),
        ],
        if (info.isNotEmpty) ...[
          const SizedBox(height: T.s4),
          ...info,
        ],
        if (caption.isNotEmpty) ...[
          const SizedBox(height: T.s4),
          _CaptionBox(caption: caption),
        ],
      ],
    );

    return Scaffold(
      primary: true,
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(T.gutter, topH, T.gutter, T.s8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [head, slideIn(below)],
                    ),
                  ),
                ),
                slideIn(ctx.faceBottom(context, ref, item)),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: TopBar(
              title: save.title,
              showTitle: _titleShown,
              actions: [
                if (!readonly) TIconButton(TI.more, label: '더보기', onPressed: () => showPlaceMenu(context, ctx, item)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 캡션 상자(Surface 반경 16, 4줄 … 더보기 / 접기 — 웹 CaptionBox)
class _CaptionBox extends StatefulWidget {
  const _CaptionBox({required this.caption});
  final String caption;

  @override
  State<_CaptionBox> createState() => _CaptionBoxState();
}

class _CaptionBoxState extends State<_CaptionBox> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    // 캡션 원문 = 일본어가 섞일 수 있는 글자(§3.3) — 잴 때와 그릴 때 같은 스타일
    final style = TripinText.ja(t.body2.copyWith(color: c.text1));
    return Container(
      padding: const EdgeInsets.all(T.s4),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
      child: LayoutBuilder(
        builder: (context, box) {
          final tp = TextPainter(
            text: TextSpan(text: widget.caption, style: style),
            textDirection: TextDirection.ltr,
            maxLines: 4,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: box.maxWidth);
          final over = tp.didExceedMaxLines;
          tp.dispose();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.caption, style: style, maxLines: _open ? null : 4, overflow: _open ? null : TextOverflow.ellipsis),
              if (over || _open)
                Align(
                  alignment: Alignment.centerRight,
                  child: Pressable(
                    onTap: () => setState(() => _open = !_open),
                    semanticsLabel: _open ? '접기' : '더보기',
                    child: Padding(
                      padding: const EdgeInsets.only(top: T.s2, left: T.s3),
                      child: Text(_open ? '접기' : '더보기', style: t.captionStrong.copyWith(color: c.text2)),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
