// 몰입 보기 배경(명세 §6.2-3 ReelFull, §7 V1). 화면 전체.
// - 프레임 있음: SessionImage cover, active면 2.4초마다 다음(200ms 겹침) + 1.00 → 1.04 확대(배경 루프 — 덮임·탭·앱 뒤·움직임 줄이기면 멈춤).
// - 프레임 없음(전체 화면 포스터): 바탕 cat.bg(번갈이 톤) + 무늬 fg 14%(cover) + 무늬가 12초에 걸쳐 위로 24 흘렀다 돌아옴(이 화면 루프 1개)
//   + 포스터 글씨 reelCaption(hero 34/40 800 fg, 최대 5줄, 옆 24, 오른쪽 84) — 위 = 재생 원 줄(위 안전 영역 + 112, 32) 아래 16.
//   재생 원(진짜 버튼)·덮개 띠(cat.bgAlt 단색)·레일은 V1 화면(W2)이 그린다 — 자리는 ReelFull.playTop / posterTextTop.
// - 찾는 중·다시 찾는 중이면 화면 전체에 ScanLine.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/models/save.dart';
import '../../util/format.dart';
import '../graphics/pattern.dart';
import '../graphics/scan_line.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'reel_card.dart' show kFrameCycle;
import 'reel_state.dart';
import 'session_image.dart';

class ReelFull extends StatefulWidget {
  const ReelFull({super.key, required this.save, required this.active, this.relocating = false, this.alt});

  final Save save;

  /// 지금 보이는 페이지(프레임 넘김은 이 페이지 하나만)
  final bool active;
  final bool relocating;
  final bool? alt;

  /// 재생 원 줄 위 끝(x 24, 원 32)
  static double playTop(BuildContext context) => MediaQuery.paddingOf(context).top + 112;

  /// 포스터 글씨 위 끝(재생 원 줄 32 아래 16)
  static double posterTextTop(BuildContext context) => playTop(context) + 32 + 16;

  /// 이 저장이 전체 화면 포스터로 그려지는지(덮개 띠 색을 cat.bgAlt로 바꿀 때)
  static bool isPoster(Save s) => s.frames.isEmpty || SessionImage.recentlyFailed(s.frames.first);

  @override
  State<ReelFull> createState() => _ReelFullState();
}

class _ReelFullState extends State<ReelFull> with TickerProviderStateMixin, AmbientGate<ReelFull> {
  late final AnimationController _zoom;
  late final AnimationController _fade;
  Timer? _cycle;
  int _idx = 0, _prev = 0;
  bool _dead = false;

  @override
  void initState() {
    _zoom = AnimationController(vsync: this, duration: kFrameCycle);
    _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
    super.initState();
  }

  bool get _frames => !_dead && !ReelFull.isPoster(widget.save);

  @override
  bool get ambientWanted => widget.active;

  @override
  void onAmbientChanged(bool on) {
    _cycle?.cancel();
    if (!on) {
      _zoom.stop();
      return;
    }
    if (_frames && widget.save.frames.length > 1) {
      _zoom.forward(from: 0);
      _cycle = Timer.periodic(kFrameCycle, (_) {
        if (!mounted) return;
        setState(() {
          _prev = _idx;
          _idx = (_idx + 1) % widget.save.frames.length;
        });
        _fade.forward(from: 0);
        _zoom.forward(from: 0);
      });
    }
  }

  @override
  void didUpdateWidget(ReelFull old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) refreshAmbient();
  }

  @override
  void dispose() {
    _cycle?.cancel();
    _zoom.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final st = reelStateOf(widget.save, relocating: widget.relocating);
    final layers = <Widget>[
      if (_frames) _photo(context) else _Poster(save: widget.save, alt: widget.alt ?? posterAlt(widget.save.id, peekMySaves(context)), loop: widget.active),
      if (isFinding(st)) const ScanLine(),
    ];
    return ExcludeSemantics(
      child: ColoredBox(color: c.viewerBg, child: Stack(fit: StackFit.expand, children: layers)),
    );
  }

  Widget _photo(BuildContext context) {
    final frames = widget.save.frames;
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    DecorationImage img(int i) => DecorationImage(
          image: SessionImage(frames[i], width: size.width, dpr: dpr),
          fit: BoxFit.cover,
          onError: (_, _) {
            if (!mounted) return;
            if (frames.length <= 1 || (_idx + 1) % frames.length == 0) {
              setState(() => _dead = true);
            } else {
              setState(() => _idx = (_idx + 1) % frames.length);
            }
          },
        );
    return AnimatedBuilder(
      animation: Listenable.merge([_zoom, _fade]),
      builder: (context, _) => Transform.scale(
        scale: ambientOn ? 1 + 0.04 * _zoom.value : 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_fade.value < 1 && _prev != _idx) DecoratedBox(decoration: BoxDecoration(image: img(_prev))),
            Opacity(opacity: _fade.value, child: DecoratedBox(decoration: BoxDecoration(image: img(_idx)))),
          ],
        ),
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.save, required this.alt, required this.loop});
  final Save save;
  final bool alt;
  final bool loop;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final cat = c.cat(save.place.category);
    final pattern = Pattern(kind: patternFor(save.id), seed: save.id, color: cat.fg, opacity: 0.14);
    return DecoratedBox(
      decoration: BoxDecoration(color: cat.face(alt: alt)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 무늬가 12초에 걸쳐 위로 24 흘렀다 돌아옴(넘치게 그려 가장자리가 비지 않게)
          Positioned(
            left: 0,
            right: 0,
            top: -24,
            bottom: -24,
            child: AmbientLoop(
              period: Dur.loopSlow,
              reverse: true,
              enabled: loop,
              builder: (context, v, child) => Transform.translate(offset: Offset(0, -24 * Ease.inOut.transform(v)), child: child),
              child: pattern,
            ),
          ),
          Positioned(
            left: 24,
            right: 84,
            top: ReelFull.posterTextTop(context),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Text(
                TripinText.keepAll(reelCaption(save)),
                style: TripinText.ja(t.hero.copyWith(color: cat.fg)),
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
