// 몰입 보기 한 장(명세 §7 V1). 아래 → 위:
//  ① 사진 층(Hero — 프레임 사진 또는 전체 화면 포스터) + 누름 인식기(프레임 2장 이상: 왼쪽 1/3 이전·오른쪽 2/3 다음 / 저장 맥락: 두 번 누름 = SM3)
//  ② 이야기 막대(y = 위 안전 영역 + 6, 옆 12, 높이 2, 사이 4 — 프레임 0~1장이면 한 칸)
//  ③ 재생 원(진짜 버튼, 사진 층의 형제 — 두 번 누름 대기 없이 바로 플레이어 시트) x 24, y = 위 안전 영역 + 112
//  ④ 덮개(띠·내용·상태 블록·덮개 아래 footer) ⑤ 레일(아래 끝 = 화면 − 아래 안전 영역 − 200)
// 덮개·레일·막대·재생 원은 chrome(Hero가 끝난 뒤 150ms 페이드 인)을 따른다.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/scan_line.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart' show ReelFlight, kFrameCycle;
import '../../ui/reel/reel_full.dart';
import '../../ui/reel/reel_state.dart';
import '../../ui/reel/session_image.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/toast.dart';
import '../../app/hero_tags.dart';
import '../../util/format.dart';
import '../place/open_place_face.dart';
import '../place/place_sheets.dart';
import '../places/filters.dart' show isPlace, hasCoords;
import 'player_sheet.dart';
import 'viewer_context.dart';
import 'viewer_overlay.dart';
import 'viewer_rail.dart';

/// 재생 원 줄 위 끝(x 24, 원 32)
double playTop(BuildContext context) => ReelFull.playTop(context);

/// 캡션 시트(fraction 0.6, 원문 그대로 — 일본어가 섞일 수 있어 일본어 글꼴, §3.3)
Future<void> showCaptionSheet(BuildContext context, Save save) => showAppSheet<void>(
      context,
      title: '캡션',
      height: const SheetHeight.fraction(0.6),
      body: (context) {
        final c = TripinColors.of(context);
        final t = TripinText.of(context);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: Text(save.caption ?? '', style: TripinText.ja(t.body2.copyWith(color: c.text1))),
        );
      },
    );

class ViewerPage extends ConsumerStatefulWidget {
  const ViewerPage({
    super.key,
    required this.ctx,
    required this.item,
    required this.index,
    required this.total,
    required this.active,
    required this.controls,
    required this.chrome,
  });

  final ViewerContext ctx;
  final ViewerItem item;
  final int index;
  final int total;

  /// 지금 보이는 장(프레임 넘김·포스터 무늬 흐름은 이 장 하나만)
  final bool active;
  final ViewerControls controls;

  /// 덮개·레일·막대 투명도(0 → 1, Hero 뒤 150ms)
  final Animation<double> chrome;

  @override
  ConsumerState<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends ConsumerState<ViewerPage> with TickerProviderStateMixin, AmbientGate<ViewerPage> {
  final GlobalKey _photo = GlobalKey();
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final AnimationController _zoom = AnimationController(vsync: this, duration: kFrameCycle);
  int _frame = 0, _prevFrame = 0;
  bool _framesDead = false;
  Timer? _cycle;
  Offset? _doubleAt;

  Save get _save => widget.item.save;
  List<String> get _frames => _save.frames;
  bool get _photoMode => !_framesDead && !ReelFull.isPoster(_save);
  bool get _multi => _photoMode && _frames.length > 1;

  @override
  bool get ambientWanted => widget.active && _multi;

  @override
  void onAmbientChanged(bool on) {
    _cycle?.cancel();
    if (!on) {
      _zoom.stop();
      return;
    }
    _zoom.forward(from: 0);
    _cycle = Timer.periodic(kFrameCycle, (_) {
      if (mounted) _goFrame(_frame + 1, wrap: true);
    });
  }

  @override
  void didUpdateWidget(ViewerPage old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active || old.item.save.frames.length != widget.item.save.frames.length) refreshAmbient();
  }

  @override
  void dispose() {
    _cycle?.cancel();
    _shake.dispose();
    _fade.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _goFrame(int i, {bool wrap = false}) {
    final n = _frames.length;
    if (n < 2) return;
    final next = wrap ? i % n : i.clamp(0, n - 1);
    if (next == _frame) return;
    setState(() {
      _prevFrame = _frame;
      _frame = next;
    });
    if (reduceMotion(context)) {
      _fade.value = 1;
    } else {
      _fade.forward(from: 0);
    }
    if (ambientOn) {
      _zoom.forward(from: 0);
      // 손으로 넘기면 자동 넘김 박자를 다시 잰다
      _cycle?.cancel();
      _cycle = Timer.periodic(kFrameCycle, (_) {
        if (mounted) _goFrame(_frame + 1, wrap: true);
      });
    }
  }

  void _onTapUp(TapUpDetails d) {
    final w = MediaQuery.sizeOf(context).width;
    if (d.globalPosition.dx < w / 3) {
      _goFrame(_frame - 1);
    } else {
      _goFrame(_frame + 1);
    }
  }

  /// SM3 두 번 누름: 장소 있음 → 핀 + P5 / 장소 없음 → 덮개 흔들기 + warning + 토스트
  void _onDoubleTap() {
    final at = _doubleAt ?? MediaQuery.sizeOf(context).center(Offset.zero);
    if (!isPlace(_save)) {
      Haptics.warning();
      toast('장소를 찾으면 여행에 담을 수 있어요');
      if (!reduceMotion(context)) _shake.forward(from: 0);
      return;
    }
    Haptics.medium();
    unawaited(startAddToTrip(context, _save, fromPoint: at, doubleTap: true));
  }

  void _openFace() => openPlaceFace(context, widget.ctx, widget.item);

  bool get _hasOriginal => (_save.embedUrl ?? '').isNotEmpty || (_save.reelUrl ?? '').isNotEmpty;

  Widget _photoLayer(BuildContext context) {
    final c = TripinColors.of(context);
    final alt = posterAlt(_save.id, peekMySaves(context));
    Widget photo;
    if (_photoMode) {
      final width = MediaQuery.sizeOf(context).width;
      void failed() {
        if (!mounted || _framesDead) return;
        if (_frames.length <= 1 || (_frame + 1) % _frames.length == 0) {
          setState(() => _framesDead = true);
          refreshAmbient();
        } else {
          setState(() => _frame = (_frame + 1) % _frames.length);
        }
      }

      // SessionPhoto(gapless): 화면 폭 버킷이 아직이면 목록 카드가 이미 디코드한 같은 사진을 먼저 그린다
      // → Hero가 내려앉는 순간 사진이 비어 검정이 비치지 않음.
      photo = ColoredBox(
        color: c.viewerBg,
        child: AnimatedBuilder(
          animation: Listenable.merge([_fade, _zoom]),
          builder: (context, _) => Transform.scale(
            scale: ambientOn ? 1 + 0.04 * _zoom.value : 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_fade.value < 1 && _prevFrame != _frame) SessionPhoto(_frames[_prevFrame], key: const ValueKey('prev'), width: width),
                FadeTransition(
                  key: const ValueKey('cur'),
                  opacity: _fade,
                  child: SessionPhoto(_frames[_frame], width: width, onError: failed),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      photo = ReelFull(save: _save, active: widget.active, relocating: ref.watch(relocatingProvider).isRelocating(_save.id), alt: alt);
    }
    final finding = isFinding(reelStateOf(_save, relocating: ref.watch(relocatingProvider).isRelocating(_save.id)));
    if (_photoMode && finding) photo = Stack(fit: StackFit.expand, children: [photo, const ScanLine()]);
    final hero = Hero(
      tag: reelHeroTag(widget.ctx.heroScope, _save.id),
      transitionOnUserGestures: true,
      flightShuttleBuilder: (ctx, anim, dir, from, to) {
        // 사진 디코드 폭은 비행 내내 목적지 폭으로 고정(ReelFlight 참고)
        final photoWidth = ReelFlight.widthOf(to);
        return AnimatedBuilder(
          animation: anim,
          builder: (context, _) => ReelFlight(save: _save, radius: T.rReel * (1 - anim.value), alt: alt, photoWidth: photoWidth),
        );
      },
      child: RepaintBoundary(key: _photo, child: photo),
    );
    final tapFrames = _multi;
    final double2 = widget.ctx.doubleTapToAdd;
    if (!tapFrames && !double2) return hero;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        if (tapFrames)
          TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            () => TapGestureRecognizer(debugOwner: this),
            (r) => r.onTapUp = _onTapUp,
          ),
        if (double2)
          DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
            () => DoubleTapGestureRecognizer(debugOwner: this),
            (r) => r
              ..onDoubleTapDown = ((d) => _doubleAt = d.globalPosition)
              ..onDoubleTap = _onDoubleTap,
          ),
      },
      child: hero,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final ctx = widget.ctx;
    final item = widget.item;
    final relocating = ref.watch(relocatingProvider).isRelocating(_save.id);
    final rail = ctx.rail(context, ref, item, widget.controls);
    final footer = ctx.overlayFooter(context, ref, item, widget.controls);
    final poster = !_photoMode;
    final alt = posterAlt(_save.id, peekMySaves(context));
    final dur = reelDuration(_save.duration);
    final st = reelStateOf(_save, relocating: relocating);
    final stateWord = switch (st) {
      ReelState.found => '찾음',
      ReelState.analyzing => '장소 찾는 중',
      ReelState.relocating => '위치를 다시 찾는 중',
      ReelState.noLocation => '위치를 못 찾았어요',
      ReelState.notPlace => '장소가 없는 릴스',
    };
    final name = reelPlaceName(_save) ?? _save.title;
    final label = [
      '릴스 ${widget.index + 1} / ${widget.total}',
      name,
      if (placeMeta(_save.place).isNotEmpty) placeMeta(_save.place),
      stateWord,
    ].join(', ');

    final chrome = FadeTransition(
      opacity: widget.chrome,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 이야기 막대
          Positioned(top: mq.padding.top + 6, left: 12, right: 12, height: 2, child: _StoryBars(count: _multi ? _frames.length : 1, index: _frame)),
          // 재생 원(진짜 버튼)
          if (_hasOriginal)
            Positioned(
              left: 24 - 6,
              top: playTop(context) - 6,
              child: Pressable(
                onTap: () => showPlayerSheet(context, _save),
                semanticsLabel: '원본 릴스 재생',
                child: ExcludeSemantics(
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          padding: const EdgeInsets.only(left: 2),
                          decoration: BoxDecoration(color: c.scrim, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: TripinIcon(TI.play, size: 16, color: c.onScrim, filled: true),
                        ),
                        if (dur != null) ...[
                          const SizedBox(width: T.s2),
                          Text(dur, style: TripinText.tabular(t.caption.copyWith(fontWeight: FontWeight.w600, color: c.onScrim))),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: ViewerOverlay(
              ctx: ctx,
              item: item,
              poster: poster,
              alt: alt,
              footer: footer,
              relocating: relocating,
              shake: _shake,
              onOpenFace: _openFace,
              onCaption: () => showCaptionSheet(context, _save),
            ),
          ),
          if (rail.isNotEmpty) Positioned(right: 12 - 4, bottom: railBottomInset(context), child: ViewerRail(actions: rail)),
        ],
      ),
    );

    final actions = <CustomSemanticsAction, VoidCallback>{
      if (ctx.doubleTapToAdd && isPlace(_save))
        const CustomSemanticsAction(label: '여행에 담기'): () => startAddToTrip(context, _save),
      if (ctx.kind != ViewerKind.readonly && ctx.kind != ViewerKind.notPlace && hasCoords(_save))
        const CustomSemanticsAction(label: '지도에서 보기'): () => ctx.openMap(context, item, Offset.zero & mq.size),
      const CustomSemanticsAction(label: '장소 정보'): _openFace,
      if (_hasOriginal) const CustomSemanticsAction(label: '원본 릴스 재생'): () => showPlayerSheet(context, _save),
      const CustomSemanticsAction(label: '다음 릴스'): widget.controls.next,
      const CustomSemanticsAction(label: '이전 릴스'): widget.controls.prev,
    };

    return Semantics(
      container: true,
      label: label,
      customSemanticsActions: actions,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: _photoLayer(context)),
          Positioned.fill(child: chrome),
        ],
      ),
    );
  }
}

/// 이야기 막대(칸 사이 4). 지금 칸까지 채움.
class _StoryBars extends StatelessWidget {
  const _StoryBars({required this.count, required this.index});
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: T.s1),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: i <= index || count == 1 ? c.onScrim : c.onScrim.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
