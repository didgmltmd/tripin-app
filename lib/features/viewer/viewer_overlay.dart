// 몰입 보기 덮개(명세 §7 V1 '덮개 순서·덮개 띠·상태 블록').
// - 덮개 띠: 사진·영상 위에서는 위가 투명하고 아래로 짙어지는 scrim(영상을 덩어리로 가리지 않게, 블러 없음). 윗변 = 종류 칩 줄 위 24(상태 블록과 무관하게 고정), 아래로 화면 끝까지.
//   높이 상한 = 화면 높이 × 0.40. 넘치면 캡션 1줄 → 그래도 넘치면 캡션을 숨기고 '더보기'만(메타 줄 끝). vote 맥락은 처음부터 '더보기'만.
//   전체 화면 포스터면 띠는 종류 색 단색(포스터 면과 다른 번갈이 톤).
// - 내용(위→아래): 종류 칩 24 + 현지 이름 → 제목 title2 2줄 + › → 메타 1줄 → 캡션 body2 2줄 + '더보기'.
//   옆 16, 오른쪽 84(레일과 겹치지 않음). 아래 끝 = 화면 − 아래 안전 영역 − 16(overlayFooter가 있으면 그 위 12).
// - 상태 블록: 띠 밖(사진 위), 아래 끝 = 띠 윗변 − 12, 위로만 자람. 상태가 바뀌면 150ms 크로스페이드.
// - SM7 몰입 보기판: 찾는 중 → 찾음이면 제목 위 16에서 핀이 솟아 1.2초 섰다 종류 칩 아이콘 자리로 들어감(햅틱 없음).
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_state.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart' show JaText;
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart' show WaitDots;
import '../../ui/widgets/toast.dart';
import '../../util/format.dart';
import '../place/place_sheets.dart';
import 'viewer_context.dart';

/// 덮개 옆 여백·레일 자리
const double kOverlaySide = 16, kOverlayRight = 84;

/// 덮개 띠 윗변 여백(종류 칩 줄 위 24)
const double kBandTopPad = 24;

/// 메타 한 줄: '규카츠 · 시부야 · 도쿄'(+ 여행 맥락이면 ' · 민준님이 담음') — 웹 placeHeadMeta
String placeHeadMeta(Save save, String? adder) {
  final p = save.place;
  final parts = <String>[];
  final base = placeMeta(p);
  if (base.isNotEmpty) parts.add(base);
  final city = p.city?.trim();
  final area = p.area?.trim();
  if (city != null && city.isNotEmpty && area != null && area.isNotEmpty && city != area) parts.add(city);
  if (adder != null && adder.isNotEmpty) parts.add(adder);
  return parts.join(' · ');
}

/// 덮개 배치 계산(캡션 줄 수) — 띠 높이 상한을 넘지 않게
int overlayCaptionLines({
  required BuildContext context,
  required Save save,
  required String meta,
  required bool hasFooter,
  required bool forceHide,
}) {
  final cap = (save.caption ?? '').trim();
  if (cap.isEmpty || forceHide) return 0;
  final mq = MediaQuery.of(context);
  final t = TripinText.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final w = mq.size.width - kOverlaySide - kOverlayRight;
  double lines(String s, TextStyle st, int max, double width) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: st),
      textDirection: TextDirection.ltr,
      maxLines: max,
      textScaler: scaler,
    )..layout(maxWidth: width);
    final h = tp.height;
    tp.dispose();
    return h;
  }

  final budget = mq.size.height * 0.40 - kBandTopPad - (mq.padding.bottom + T.s4) - (hasFooter ? 56 + T.s3 : 0);
  final title = lines(save.title, t.title2, 2, w - 24);
  final chip = math.max(24.0, scaler.scale(16) + 8);
  final metaH = meta.isEmpty ? 0.0 : lines(meta, t.caption, 1, w) + T.s1;
  final fixed = chip + T.s2 + title + metaH + T.s2;
  for (final n in [2, 1]) {
    // 캡션 원문은 일본어 글꼴로 그리므로(§3.3) 같은 스타일로 잰다
    if (fixed + lines(cap, TripinText.ja(t.body2), n, w - 56) <= budget) return n;
  }
  return 0;
}

/// 덮개 띠 + 내용 + 상태 블록 + 덮개 아래(footer). 화면 전체를 덮는 Stack 층(빈 곳은 누름 통과).
class ViewerOverlay extends ConsumerStatefulWidget {
  const ViewerOverlay({
    super.key,
    required this.ctx,
    required this.item,
    required this.poster,
    required this.alt,
    required this.footer,
    required this.onOpenFace,
    required this.onCaption,
    required this.relocating,
    this.shake,
  });

  final ViewerContext ctx;
  final ViewerItem item;

  /// 전체 화면 포스터(띠 색이 종류 색)
  final bool poster;
  final bool alt;
  final Widget? footer;
  final VoidCallback onOpenFace;
  final VoidCallback onCaption;
  final bool relocating;

  /// SM3 장소 없음 흔들기(0→1)
  final Animation<double>? shake;

  @override
  ConsumerState<ViewerOverlay> createState() => _ViewerOverlayState();
}

class _ViewerOverlayState extends ConsumerState<ViewerOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _found = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  late ReelState _state = reelStateOf(widget.item.save, relocating: widget.relocating);

  @override
  void didUpdateWidget(ViewerOverlay old) {
    super.didUpdateWidget(old);
    final now = reelStateOf(widget.item.save, relocating: widget.relocating);
    if (old.item.save.id == widget.item.save.id && isFinding(_state) && now == ReelState.found) {
      if (reduceMotion(context)) {
        _found.value = 1;
      } else {
        _found.forward(from: 0);
      }
    }
    if (old.item.save.id != widget.item.save.id) _found.value = 0;
    _state = now;
  }

  @override
  void dispose() {
    _found.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final ctx = widget.ctx;
    final item = widget.item;
    final save = item.save;
    final canEdit = ctx.canEdit(ref, item);
    final adder = ctx.adderLine(ref, item);
    final meta = placeHeadMeta(save, adder);
    final hasFooter = widget.footer != null;
    final captionLines = overlayCaptionLines(
      context: context,
      save: save,
      meta: meta,
      hasFooter: hasFooter,
      forceHide: ctx.kind == ViewerKind.vote,
    );
    final hasCaption = (save.caption ?? '').trim().isNotEmpty;
    final cat = c.cat(save.place.category);
    // 사진·영상 위: 위 끝은 투명, 제목 줄쯤에서 글씨가 읽힐 만큼 짙어지고 아래 끝이 가장 짙다
    final bandPaint = widget.poster
        ? BoxDecoration(color: cat.face(alt: !widget.alt))
        : BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.scrim.withValues(alpha: 0), c.scrim.withValues(alpha: 0.5), c.scrim.withValues(alpha: 0.66)],
              stops: const [0, 0.32, 1],
            ),
          );
    final fg1 = c.onScrim;
    final fg2 = c.onViewer2;
    final notPlace = save.place.status == PlaceStatus.notPlace;
    final local = placeSubline(save);

    final chip = Row(
      children: [
        Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: T.s2),
          decoration: BoxDecoration(color: notPlace ? c.scrim : cat.bg, borderRadius: BorderRadius.circular(12)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FoundIcon(
                anim: _found,
                child: TripinIcon(notPlace ? TI.reel : categoryIcon(save.place.category), size: 14, color: cat.fg),
              ),
              const SizedBox(width: T.s1),
              Text(notPlace ? '릴스' : catLabel(save.place.category), style: t.micro.copyWith(fontWeight: FontWeight.w700, color: cat.fg)),
            ],
          ),
        ),
        if (local != null) ...[
          const SizedBox(width: T.s2),
          Flexible(child: JaText(local, style: t.caption.copyWith(fontWeight: FontWeight.w600, color: fg2), maxLines: 1)),
        ],
      ],
    );

    final more = Pressable(
      onTap: widget.onCaption,
      semanticsLabel: '캡션 더보기',
      child: Padding(
        padding: const EdgeInsets.only(left: T.s2, top: T.s1, bottom: T.s1),
        child: Text('더보기', style: t.caption.copyWith(fontWeight: FontWeight.w700, color: fg1)),
      ),
    );

    final title = Stack(
      clipBehavior: Clip.none,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Text(TripinText.keepAll(save.title), key: const ValueKey('viewer-title'), style: t.title2.copyWith(color: fg1), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            Padding(padding: const EdgeInsets.only(bottom: 4), child: TripinIcon(TI.chevronRight, size: 20, color: fg2)),
          ],
        ),
        Positioned(left: 0, top: -16, child: _FoundPin(anim: _found, category: save.place.category)),
      ],
    );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: widget.onOpenFace,
          scale: 1,
          semanticsLabel: '${save.title}, 장소 정보 보기',
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                chip,
                const SizedBox(height: T.s2),
                title,
                if (meta.isNotEmpty || (hasCaption && captionLines == 0)) ...[
                  const SizedBox(height: T.s1),
                  Row(
                    children: [
                      Flexible(child: Text(meta, style: t.caption.copyWith(color: fg2), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (hasCaption && captionLines == 0) more,
                    ],
                  ),
                ],
                if (hasCaption && captionLines > 0) ...[
                  const SizedBox(height: T.s2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          reelCaptionText(save.caption, null),
                          // 캡션 원문 = 일본어가 섞일 수 있는 글자(§3.3)
                          style: TripinText.ja(t.body2.copyWith(color: fg1)),
                          maxLines: captionLines,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      more,
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );

    Widget content = Padding(padding: const EdgeInsets.only(right: kOverlayRight - kOverlaySide), child: body);
    final shake = widget.shake;
    if (shake != null) {
      content = AnimatedBuilder(
        animation: shake,
        child: content,
        builder: (context, child) {
          final v = shake.value;
          final dx = v <= 0 || v >= 1 ? 0.0 : math.sin(v * math.pi * 6) * 6;
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
      );
    }

    final band = DecoratedBox(
      decoration: bandPaint,
      child: Padding(
        padding: EdgeInsets.fromLTRB(kOverlaySide, kBandTopPad, kOverlaySide, mq.padding.bottom + T.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            content,
            if (hasFooter) ...[const SizedBox(height: T.s3), widget.footer!],
          ],
        ),
      ),
    );

    final block = _StateBlock(
      save: save,
      state: reelStateOf(save, relocating: widget.relocating),
      canEdit: canEdit,
      mine: ref.watch(mySaveProvider(save.id)),
      addedBy: item.tp?.addedBy,
      removed: item.removed,
      readonly: ctx.kind == ViewerKind.readonly,
    );

    return CustomMultiChildLayout(
      delegate: _OverlayLayout(),
      children: [
        LayoutId(id: _Slot.band, child: band),
        LayoutId(id: _Slot.block, child: block),
      ],
    );
  }
}

enum _Slot { band, block }

class _OverlayLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final bandSize = layoutChild(_Slot.band, BoxConstraints(minWidth: size.width, maxWidth: size.width, maxHeight: size.height));
    final bandTop = size.height - bandSize.height;
    positionChild(_Slot.band, Offset(0, bandTop));
    final blockSize = layoutChild(_Slot.block, BoxConstraints(maxWidth: size.width - kOverlaySide * 2, maxHeight: math.max(0, bandTop - T.s3)));
    positionChild(_Slot.block, Offset(kOverlaySide, bandTop - T.s3 - blockSize.height));
  }

  @override
  bool shouldRelayout(_OverlayLayout oldDelegate) => false;
}

/// SM7 몰입 보기판 핀: 0~250ms 솟음 → 1.2초 섬 → 250ms 작아지며 종류 칩 아이콘 자리로
class _FoundPin extends StatelessWidget {
  const _FoundPin({required this.anim, required this.category});
  final Animation<double> anim;
  final PlaceCategory category;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: anim,
        builder: (context, _) {
          final ms = anim.value * 1700;
          if (anim.value <= 0 || anim.value >= 1) return const SizedBox.shrink();
          final pop = SpringCurve(Springs.pop);
          double s, dy;
          if (ms < 250) {
            s = pop.transform((ms / 250).clamp(0.0, 1.0));
            dy = -12 * Ease.out.transform(ms / 250);
          } else if (ms < 1450) {
            s = 1;
            dy = -12;
          } else {
            final q = Ease.out.transform(((ms - 1450) / 250).clamp(0.0, 1.0));
            s = 1 - 0.6 * q;
            dy = -12 + 12 * q;
          }
          return IgnorePointer(
            child: Transform.translate(
              offset: Offset(0, dy - 22),
              child: Transform.scale(
                scale: s,
                alignment: Alignment.bottomCenter,
                child: PinGlyph(kind: PinKind.category, category: category, tone: PinTone.category, size: 28),
              ),
            ),
          );
        },
      );
}

/// 핀이 들어간 뒤 종류 칩 아이콘이 한 번 튐
class _FoundIcon extends StatelessWidget {
  const _FoundIcon({required this.anim, required this.child});
  final Animation<double> anim;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: anim,
        child: child,
        builder: (context, child) {
          final v = anim.value;
          final s = v > 0.85 && v < 1 ? 1 + 0.15 * math.sin((v - 0.85) / 0.15 * math.pi) : 1.0;
          return Transform.scale(scale: s, child: child);
        },
      );
}

/// 상태 블록(찾음이면 없음). 찾는 중 두 가지는 scrim 알약, 나머지는 흰 카드(raised, 반경 16, 안쪽 12, 폭 290).
class _StateBlock extends StatelessWidget {
  const _StateBlock({
    required this.save,
    required this.state,
    required this.canEdit,
    required this.mine,
    required this.addedBy,
    required this.removed,
    required this.readonly,
  });

  final Save save;
  final ReelState state;
  final bool canEdit;
  final MySave mine;
  final String? addedBy;
  final bool removed;
  final bool readonly;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final key = '${state.name}:${save.placeGuess}:${save.placeConfirmed}:$canEdit:${mine.name}';
    Widget? block;
    switch (state) {
      case ReelState.found:
        block = null;
      case ReelState.analyzing:
        block = const _Pill(text: '장소 찾는 중');
      case ReelState.relocating:
        block = const _Pill(text: '위치를 다시 찾는 중이에요');
      case ReelState.notPlace:
        block = _Card(
          children: [
            Row(
              children: [
                TripinIcon(TI.reel, size: 20, color: c.text2),
                const SizedBox(width: T.s2),
                Expanded(child: Text('장소가 없는 릴스예요', style: t.body2.copyWith(color: c.text2))),
              ],
            ),
            if (canEdit) ...[
              const SizedBox(height: T.s2),
              Align(
                alignment: Alignment.centerLeft,
                child: TButton('장소가 있다면 이름 적기', size: TButtonSize.s, tone: TButtonTone.tertiary, onPressed: () => renamePlace(context, save)),
              ),
            ],
          ],
        );
      case ReelState.noLocation:
        final guess = save.placeGuess?.trim();
        if (canEdit && guess != null && guess.isNotEmpty && (save.placeConfirmed ?? '').isEmpty) {
          block = _Card(
            children: [
              Text('‘$guess’ 맞나요?', style: t.body2Strong.copyWith(color: c.text1)),
              const SizedBox(height: 2),
              Text('맞으면 이 이름으로 다시 찾아볼게요', style: t.caption.copyWith(color: c.text2)),
              const SizedBox(height: T.s3),
              Row(
                children: [
                  _ConfirmGuess(save: save, guess: guess),
                  const SizedBox(width: T.s2),
                  TButton('이름 고치기', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => renamePlace(context, save)),
                ],
              ),
            ],
          );
        } else {
          block = _Card(
            children: [
              Row(
                children: [
                  TripinIcon(TI.warning, size: 20, color: c.warning),
                  const SizedBox(width: T.s2),
                  Expanded(child: Text('위치를 못 찾았어요', style: t.body2.copyWith(color: c.text1))),
                ],
              ),
              if (canEdit) ...[
                const SizedBox(height: 2),
                Text('이름을 고치면 다시 찾아볼게요', style: t.caption.copyWith(color: c.text2)),
                const SizedBox(height: T.s3),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TButton('이름 고치기', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => renamePlace(context, save)),
                ),
              ] else if (!readonly && mine == MySave.no) ...[
                const SizedBox(height: 2),
                Text(fixerText(addedBy), style: t.caption.copyWith(color: c.text2)),
              ],
            ],
          );
        }
    }
    final removedLine = removed
        ? const Padding(
            padding: EdgeInsets.only(bottom: T.s2),
            child: _Pill(text: '이 장소는 여행에서 빠졌어요', icon: TI.warning),
          )
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?removedLine,
        AnimatedSwitcher(
          duration: Dur.fast,
          layoutBuilder: (current, previous) => Stack(alignment: Alignment.bottomLeft, children: [...previous, ?current]),
          child: KeyedSubtree(key: ValueKey(key), child: block ?? const SizedBox.shrink()),
        ),
      ],
    );
  }
}

class _ConfirmGuess extends StatefulWidget {
  const _ConfirmGuess({required this.save, required this.guess});
  final Save save;
  final String guess;

  @override
  State<_ConfirmGuess> createState() => _ConfirmGuessState();
}

class _ConfirmGuessState extends State<_ConfirmGuess> {
  final ValueNotifier<bool> _busy = ValueNotifier(false);

  @override
  void dispose() {
    _busy.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await runAction(
      context,
      () => container.read(actionsProvider).confirmPlace(widget.save.id, widget.guess),
      busy: _busy,
      successHaptic: Haptic.light,
    );
    if (ok) toast('‘${widget.guess}’ 이름으로 다시 찾아볼게요');
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: _busy,
        builder: (context, busy, _) => TButton('맞아요', size: TButtonSize.s, loading: busy, onPressed: _go),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.icon});
  final String text;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: T.s3, vertical: T.s1),
      decoration: BoxDecoration(color: c.scrim, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) TripinIcon(icon!, size: 16, color: c.warning) else WaitDots(color: c.onScrim, size: 5),
          const SizedBox(width: T.s2),
          Flexible(child: Text(text, style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.onScrim))),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Container(
      width: 290,
      padding: const EdgeInsets.all(T.s3),
      decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rLg), boxShadow: c.shadow2, border: c.outline),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}
