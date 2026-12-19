// 몰입 보기 한 장(명세 §7 V1). 아래 → 위:
//  ① 사진 층(Hero — 프레임 사진 또는 전체 화면 포스터) + 누름 인식기(영상: 한 번 누름 = 멈춤·재생 / 프레임 2장 이상: 왼쪽 1/3 이전·오른쪽 2/3 다음 / 저장 맥락: 두 번 누름 = SM3)
//  ①′ 영상 층(Save.videoUrl이 있을 때 — 서버가 받아 둔 릴스 영상). 열자마자 소리 끈 채 자동 재생·반복하고 화면을 꽉 채운다(프레임 사진과 같은 맞춤).
//      Hero 밖에 두고 chrome과 같이 나타난다(나는 동안·닫히는 동안에는 아래 프레임 사진만 보임). 받는 중·준비 중에는 첫 프레임 사진이 그대로 보인다.
//      이 장이 안 보이면(다른 장·덮임·시트가 위에 뜸·앱이 뒤로) 멈추고, 다른 장으로 넘어가면 처음으로 되감는다. 움직임 줄이기면 자동 재생하지 않는다.
//      영상을 못 받으면(404·준비 실패) 영상 없이 ①의 프레임 사진 + ③ 재생 원으로 돌아간다.
//  ② 이야기 막대(y = 위 안전 영역 + 6, 옆 12, 높이 2, 사이 4 — 프레임 0~1장이면 한 칸. 영상이면 한 칸이 재생 진행만큼 찬다)
//  ③ 재생 원(진짜 버튼, 사진 층의 형제 — 두 번 누름 대기 없이 바로 플레이어 시트) x 24, y = 위 안전 영역 + 112
//      영상이면 같은 자리·같은 크기의 소리 버튼(끔·켬 — 앱이 켜져 있는 동안 모든 릴스가 같이 씀)으로 바뀐다. 받는 중에는 둘레에 진행 고리.
//  ③′ 멈춤 표시(영상을 눌러 멈췄을 때 화면 가운데 64 원 + 재생 삼각형, 누름을 받지 않음)
//  ④ 덮개(띠·내용·상태 블록·덮개 아래 footer) ⑤ 레일(아래 끝 = 화면 − 아래 안전 영역 − 200)
// 덮개·레일·막대·재생 원은 chrome(Hero가 끝난 뒤 150ms 페이드 인)을 따른다.
import 'dart:async';
import 'dart:math' as math;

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
import '../../ui/reel/reel_playback.dart';
import '../../ui/reel/reel_state.dart';
import '../../ui/reel/reel_video_store.dart';
import '../../ui/reel/session_image.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/toast.dart';
import '../../app/hero_tags.dart';
import '../../app/route_watch.dart';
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

  /// 영상 재생(Save.videoUrl이 있을 때만). _videoFor = 지금 붙어 있는 주소
  ReelPlayback? _video;
  String? _videoFor;
  ReelPhase? _videoPhase;

  Save get _save => widget.item.save;
  List<String> get _frames => _save.frames;
  bool get _photoMode => !_framesDead && !ReelFull.isPoster(_save);

  /// 영상이 주인공인 장(받는 중·준비 중 포함, 실패하면 아님)
  bool get _videoMode => _video != null && _video!.phase != ReelPhase.failed;
  bool get _multi => _photoMode && !_videoMode && _frames.length > 1;

  /// 루트에 시트·메뉴가 뜨고 닫히는 것(가지 Navigator 안의 이 화면은 ModalRoute로는 알 수 없다)
  late final ValueNotifier<int> _rootRoutes = RouteWatch.root.changes;

  @override
  void initState() {
    super.initState();
    _rootRoutes.addListener(_syncVideo);
    _attachVideo();
  }

  /// 저장의 영상 주소에 맞춰 재생 객체를 붙이거나 뗀다(폴링으로 영상이 뒤늦게 생기면 그때 붙는다).
  void _attachVideo() {
    final rel = _save.videoUrl;
    if (rel == _videoFor) return;
    _video?.removeListener(_onVideo);
    _video?.dispose();
    _video = null;
    _videoPhase = null;
    _videoFor = rel;
    if (rel == null || rel.isEmpty || ReelVideoStore.recentlyFailed(rel)) return;
    _video = ReelPlayback(rel)..addListener(_onVideo);
    _videoPhase = _video!.phase;
  }

  /// 재생 위치는 그것을 그리는 조각만 듣는다(ListenableBuilder). 여기서는 단계가 바뀔 때만 장 전체를 다시 그린다.
  void _onVideo() {
    final v = _video;
    if (!mounted || v == null || v.phase == _videoPhase) return;
    setState(() => _videoPhase = v.phase);
    refreshAmbient();
  }

  /// 보일 때만 재생: 지금 장 · 앱이 앞 · 덮이지 않음 · 위에 시트나 다른 화면이 없음
  void _syncVideo() {
    final v = _video;
    if (v == null || !mounted) return;
    final on = widget.active && playbackVisible(context) && (ModalRoute.isCurrentOf(context) ?? true) && RouteWatch.root.popups.isEmpty;
    v.setVisible(on, autoplay: !reduceMotion(context));
  }

  @override
  void refreshAmbient() {
    super.refreshAmbient();
    _syncVideo();
  }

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
    _attachVideo();
    if (old.active && !widget.active) _video?.leave(); // 다른 장으로 넘어감 → 다시 오면 처음부터
    refreshAmbient();
  }

  @override
  void dispose() {
    _cycle?.cancel();
    _rootRoutes.removeListener(_syncVideo);
    _video?.removeListener(_onVideo);
    _video?.dispose();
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
      // 목록 카드와 같은 셔틀(사진 폭 = 출발·목적지 중 큰 폭 — ReelFlight.flightPhotoWidth)
      flightShuttleBuilder: ReelFlight.shuttle(_save, alt: alt),
      child: RepaintBoundary(key: _photo, child: photo),
    );
    final tapFrames = _multi;
    final tapVideo = _videoPhase == ReelPhase.ready;
    final double2 = widget.ctx.doubleTapToAdd;
    if (!tapFrames && !tapVideo && !double2) return hero;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        if (tapFrames || tapVideo)
          TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            () => TapGestureRecognizer(debugOwner: this),
            (r) => r.onTapUp = tapVideo ? (_) => _video?.toggle() : _onTapUp,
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
          Positioned(
            top: mq.padding.top + 6,
            left: 12,
            right: 12,
            height: 2,
            child: _videoMode
                ? ListenableBuilder(listenable: _video!, builder: (context, _) => _StoryBars(count: 1, index: 0, progress: _video?.progress ?? 0))
                : _StoryBars(count: _multi ? _frames.length : 1, index: _frame),
          ),
          // 영상이면 소리 버튼(재생 원과 같은 자리·같은 크기 — 영상이 뒤늦게 붙어도 자리가 움직이지 않음)
          if (_videoMode)
            Positioned(left: 24 - 6, top: playTop(context) - 6, child: _SoundButton(video: _video!, duration: dur))
          // 재생 원(진짜 버튼)
          else if (_hasOriginal)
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
          // 멈춤 표시(가운데) — 누름은 아래 사진 층이 받는다
          if (_videoMode) Positioned.fill(child: IgnorePointer(child: Center(child: _PausedMark(video: _video!)))),
        ],
      ),
    );

    // 영상 층: chrome과 같이 나타나고(Hero가 나는 동안·닫히는 동안에는 아래 프레임 사진만), 준비되면 150ms에 떠오른다
    final video = _video;
    final videoLayer = video == null
        ? null
        : IgnorePointer(
            child: ExcludeSemantics(
              child: FadeTransition(
                opacity: widget.chrome,
                child: ListenableBuilder(
                  listenable: video,
                  builder: (context, _) {
                    final p = video.player;
                    return AnimatedOpacity(
                      opacity: p == null ? 0 : 1,
                      duration: reduceMotion(context) ? Duration.zero : Dur.fast,
                      child: p == null ? const SizedBox.expand() : SizedBox.expand(child: ReelVideoView(p)),
                    );
                  },
                ),
              ),
            ),
          );

    final actions = <CustomSemanticsAction, VoidCallback>{
      if (ctx.doubleTapToAdd && isPlace(_save))
        const CustomSemanticsAction(label: '여행에 담기'): () => startAddToTrip(context, _save),
      if (ctx.kind != ViewerKind.readonly && ctx.kind != ViewerKind.notPlace && hasCoords(_save))
        const CustomSemanticsAction(label: '지도에서 보기'): () => ctx.openMap(context, item, Offset.zero & mq.size),
      const CustomSemanticsAction(label: '장소 정보'): _openFace,
      if (_videoPhase == ReelPhase.ready) const CustomSemanticsAction(label: '영상 멈추기 또는 재생'): () => _video?.toggle(),
      if (_videoMode) const CustomSemanticsAction(label: '소리 켜기 또는 끄기'): () => ReelSound.muted.value = !ReelSound.muted.value,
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
          if (videoLayer != null) Positioned.fill(child: videoLayer),
          Positioned.fill(child: chrome),
        ],
      ),
    );
  }
}

/// 소리 버튼(영상일 때 재생 원 자리). 원 32 + 길이 글자. 받는 중에는 원 둘레에 진행 고리.
class _SoundButton extends StatelessWidget {
  const _SoundButton({required this.video, required this.duration});
  final ReelPlayback video;

  /// '0:30' 같은 길이 글자(없으면 원만)
  final String? duration;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: ReelSound.muted,
      builder: (context, muted, _) => Pressable(
        onTap: () => ReelSound.muted.value = !muted,
        semanticsLabel: muted ? '소리 켜기' : '소리 끄기',
        child: ExcludeSemantics(
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 32,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(color: c.scrim, shape: BoxShape.circle),
                        child: Center(child: TripinIcon(muted ? TX.soundOff : TX.soundOn, size: 16, color: c.onScrim)),
                      ),
                      ListenableBuilder(
                        listenable: video,
                        builder: (context, _) {
                          final loading = video.downloadProgress;
                          if (loading == null) return const SizedBox.shrink();
                          return ValueListenableBuilder<double>(
                            valueListenable: loading,
                            builder: (context, v, _) => CustomPaint(painter: _RingPainter(v, c.onScrim)),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                if (duration != null) ...[
                  const SizedBox(width: T.s2),
                  Text(duration!, style: TripinText.tabular(t.caption.copyWith(fontWeight: FontWeight.w600, color: c.onScrim))),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 받는 중 진행 고리(원 32의 둘레, 굵기 2, 12시에서 시계 방향)
class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (value <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc((Offset.zero & size).deflate(1), -math.pi / 2, 2 * math.pi * value.clamp(0.0, 1.0), false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// 멈춤 표시: 영상을 눌러 멈췄을 때만 보인다(150ms). 원 64 + 재생 삼각형 28.
class _PausedMark extends StatelessWidget {
  const _PausedMark({required this.video});
  final ReelPlayback video;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return ListenableBuilder(
      listenable: video,
      builder: (context, child) => AnimatedOpacity(
        opacity: video.userPaused && video.player != null ? 1 : 0,
        duration: reduceMotion(context) ? Duration.zero : Dur.fast,
        child: child,
      ),
      child: ExcludeSemantics(
        child: Container(
          width: 64,
          height: 64,
          padding: const EdgeInsets.only(left: 4),
          decoration: BoxDecoration(color: c.scrim, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: TripinIcon(TI.play, size: 28, color: c.onScrim, filled: true),
        ),
      ),
    );
  }
}

/// 이야기 막대(칸 사이 4). 지금 칸까지 채움. progress가 있으면(영상) 한 칸이 그만큼만 찬다.
class _StoryBars extends StatelessWidget {
  const _StoryBars({required this.count, required this.index, this.progress});
  final int count;
  final int index;

  /// 영상 재생 진행(0~1). null이면 칸 단위로 채움.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final p = progress;
    if (p != null) {
      return ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(1),
          child: ColoredBox(
            color: c.onScrim.withValues(alpha: 0.35),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(widthFactor: p.clamp(0.0, 1.0), heightFactor: 1, child: ColoredBox(color: c.onScrim)),
            ),
          ),
        ),
      );
    }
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
