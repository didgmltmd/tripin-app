// 릴스 카드(명세 §6.2-3, 웹 ui/reel/reel-card.tsx) — 이 서비스의 주인공.
// - 크기: m 169×300 · s 104×185(9:16, 반경 18). 부모 폭이 정해져 있으면 그 폭에 9:16(글자 배율 1.6 이상 1열 350×622).
// - 사진 모드: SessionImage cover(DecoratedBox — 목록 카드에 ClipRRect 쓰지 않음). active(화면 가운데에 멈춘 카드)이고 프레임 2장 이상이면
//   2.4초마다 다음 프레임으로 200ms 겹침 + 1.00 → 1.04 천천히 확대(TickerMode·CoveredScope·앱 뒤·움직임 줄이기면 멈춤 — AmbientGate).
//   아래 덮개 띠(scrim): 캡션 첫 줄 body2 700 흰 2줄 → 4 → 장소 줄 28. s는 캡션 없이 장소 줄만.
// - 포스터 모드(프레임 없음·다 실패): 종류 색(번갈이 톤) + 무늬 fg 16% → 위 왼쪽 재생 원·위 오른쪽 길이 칩 → 머리말(m: 종류 · 동네)
//   → 포스터 글씨 reelCaption(m 22/24 800 최대 4줄, s 17/22 800 최대 3줄 — 칩에 닿지 않게 줄 수를 줄임) → 아래 장소 칩(흰 18%, 28, 반경 14).
// - 상태 겹침(웹 문구): 찾는 중·다시 찾는 중 = ScanLine + '장소 찾는 중'/'위치를 다시 찾는 중' + 점 세 개 / 위치 확인 필요 = 경고 칩 /
//   확정 = 장소 줄 check / 여행에 담김 = 길이 칩 아래 4에 티켓 칩 '담김'(ink, 티켓 아이콘 12).
// - 같은 저장은 언제나 같은 얼굴(id로 무늬·톤). '찾는 중 → 찾음'이 되면 onPlaceFound(장소 칩 사각) 또는 카드 위로 핀이 튀었다 사라짐.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/models/save.dart';
import '../../util/format.dart';
import '../graphics/pattern.dart';
import '../graphics/pins.dart';
import '../graphics/scan_line.dart';
import '../icons/tripin_icon.dart';
import '../brand/logo.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/pressable.dart';
import '../widgets/skeleton.dart' show WaitDots;
import 'reel_state.dart';
import 'session_image.dart';

enum ReelSize { m, s }

Size reelSizeOf(ReelSize s) => s == ReelSize.m ? T.reelM : T.reelS;

/// 프레임 넘김 간격(웹 CYCLE_MS = 스캔 1.6초 × 1.5)
const kFrameCycle = Duration(milliseconds: 2400);

class ReelCard extends StatefulWidget {
  const ReelCard({
    super.key,
    required this.save,
    this.size = ReelSize.m,
    this.tripCount = 0,
    this.relocating = false,
    this.active = false,
    this.heroTag,
    this.onTap,
    this.onLongPress,
    this.placeChipKey,
    this.poster = false,
    this.bare = false,
    this.onPlaceFound,
    this.posterAltOverride,
  });

  final Save save;
  final ReelSize size;

  /// 이 저장이 담긴 여행 수: 1 '담김', 2 이상 '담김 2'
  final int tripCount;

  /// PATCH 뒤 위치를 다시 찾는 중
  final bool relocating;

  /// 화면 가운데에 멈춘 카드(프레임 넘김)
  final bool active;

  /// 'reel:$scope:$saveId'(lib/app/hero_tags.dart). 주면 Hero(transitionOnUserGestures)로 감쌈
  final String? heroTag;
  final VoidCallback? onTap;

  /// 꾹(350ms) — 카드 사각(화면 전역)을 넘김
  final void Function(Rect rect)? onLongPress;

  /// 장소 칩에 달 키(flyPin 출발 사각)
  final GlobalKey? placeChipKey;

  /// 프레임이 있어도 포스터로(ReelPoster)
  final bool poster;

  /// 재생·길이·캡션만(장소 줄·담김 칩은 상태 칩만) — 옆에서 이름을 이미 말하는 자리
  final bool bare;

  /// 찾는 중 → 찾음이 된 순간(장소 칩 사각, 화면 전역). 없으면 카드 위로 핀이 튀었다 사라짐
  final ValueChanged<Rect>? onPlaceFound;

  /// 번갈이 톤을 직접(시험·갤러리). 없으면 캐시의 내 저장 목록 규칙
  final bool? posterAltOverride;

  @override
  State<ReelCard> createState() => _ReelCardState();
}

class _ReelCardState extends State<ReelCard> with TickerProviderStateMixin, AmbientGate<ReelCard> {
  bool _framesDead = false;
  int _idx = 0;
  int _prevIdx = 0;
  Timer? _cycle;
  late final AnimationController _fade;
  late final AnimationController _zoom;
  AnimationController? _pop;
  late ReelState _state = reelStateOf(widget.save, relocating: widget.relocating);
  final GlobalKey _chip = GlobalKey();

  GlobalKey get _chipKey => widget.placeChipKey ?? _chip;

  @override
  void initState() {
    _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
    _zoom = AnimationController(vsync: this, duration: kFrameCycle);
    super.initState();
  }

  bool get _hasFrames =>
      !widget.poster && !_framesDead && widget.save.frames.isNotEmpty && !SessionImage.recentlyFailed(widget.save.frames.first);

  @override
  bool get ambientWanted => widget.active && _hasFrames && widget.save.frames.length > 1;

  @override
  void onAmbientChanged(bool on) {
    _cycle?.cancel();
    if (on) {
      _zoom.forward(from: 0);
      _cycle = Timer.periodic(kFrameCycle, (_) {
        if (!mounted) return;
        setState(() {
          _prevIdx = _idx;
          _idx = (_idx + 1) % widget.save.frames.length;
        });
        _fade.forward(from: 0);
        _zoom.forward(from: 0);
      });
    } else {
      _zoom.stop();
    }
  }

  @override
  void didUpdateWidget(ReelCard old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active || old.save.frames.length != widget.save.frames.length || old.poster != widget.poster) {
      refreshAmbient();
    }
    final now = reelStateOf(widget.save, relocating: widget.relocating);
    if (isFinding(_state) && now == ReelState.found && !reduceMotion(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _found());
    }
    _state = now;
  }

  void _found() {
    if (!mounted) return;
    final cb = widget.onPlaceFound;
    final box = _chipKey.currentContext?.findRenderObject();
    if (cb != null && box is RenderBox && box.attached) {
      cb(box.localToGlobal(Offset.zero) & box.size);
      return;
    }
    _pop?.dispose();
    setState(() => _pop = AnimationController(vsync: this, duration: Dur.scene + Dur.base)..forward());
  }

  @override
  void dispose() {
    _cycle?.cancel();
    _fade.dispose();
    _zoom.dispose();
    _pop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nominal = reelSizeOf(widget.size);
    return LayoutBuilder(
      builder: (context, box) {
        // 격자 칸처럼 폭이 딱 정해지면 그 폭, 아니면 명목 크기(m 169 · s 104 — 남는 폭보다 크면 줄임)
        final w = box.hasTightWidth ? box.maxWidth : (box.maxWidth < nominal.width ? box.maxWidth : nominal.width);
        final h = (w * 16 / 9).roundToDouble(); // 169 → 300 · 104 → 185 · 350 → 622
        return SizedBox(width: w, height: h, child: _card(context, Size(w, h)));
      },
    );
  }

  Widget _card(BuildContext context, Size size) {
    final save = widget.save;
    final s = widget.size;
    final st = _state;
    final hasFrames = _hasFrames;
    final dur = reelDuration(save.duration);
    final trips = widget.bare ? 0 : widget.tripCount;
    final showPlace = !widget.bare || isFinding(st) || st == ReelState.noLocation;
    final alt = widget.posterAltOverride ?? posterAlt(save.id, peekMySaves(context));

    final media = <Widget>[
      Positioned.fill(
        child: PosterFace(
          save: save,
          size: hasFrames ? null : s,
          alt: alt,
          chipReserve: _chipReserve(s, st, showPlace),
          // s(104 폭)는 오른쪽 위 칩 줄(길이 22 + 4 + 담김 22)이 포스터 글씨 첫 줄(위 36)에 닿는다 → 칩 아래 4부터(I 통합, W2 보고)
          top: s == ReelSize.s && trips > 0 ? 8 + (dur != null ? 22 + 4 : 0) + 22 + 4 : null,
        ),
      ),
      if (hasFrames) Positioned.fill(child: _frames(size)),
      if (isFinding(st)) const Positioned.fill(child: ScanLine()),
      // 위 줄: 재생 원 · 길이 칩 · 담김 칩
      Positioned(
        top: 8,
        left: 8,
        child: _PlayDot(size: s == ReelSize.m ? 26 : 22, icon: s == ReelSize.m ? 14 : 10),
      ),
      if (dur != null || trips > 0)
        Positioned(
          top: 8,
          right: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (dur != null) _DurChip(dur),
              if (trips > 0) ...[if (dur != null) const SizedBox(height: 4), _TripChip(trips)],
            ],
          ),
        ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: hasFrames
            ? _Band(save: save, size: s, state: st, showPlace: showPlace, chipKey: _chipKey)
            : Padding(
                padding: EdgeInsets.all(s == ReelSize.m ? 8 : 6),
                child: showPlace
                    ? Align(alignment: Alignment.centerLeft, child: PlaceLine(save: save, state: st, onPoster: true, size: s, key: _chipKey))
                    : const SizedBox.shrink(),
              ),
      ),
    ];
    Widget card = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(T.rReel),
        child: Stack(fit: StackFit.expand, children: media),
      ),
    );
    final tag = widget.heroTag;
    if (tag != null) {
      card = Hero(
        tag: tag,
        transitionOnUserGestures: true,
        flightShuttleBuilder: ReelFlight.shuttle(save, alt: alt),
        child: card,
      );
    }
    final pop = _pop;
    final withPop = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: RepaintBoundary(child: card)),
        if (pop != null) _PopPin(anim: pop, save: save, width: size.width),
      ],
    );
    final label = [
      reelCaption(save),
      if (reelPlaceName(save) != null && st == ReelState.found) reelPlaceName(save)!,
      if (dur != null) '릴스 $dur',
      if (trips == 1) '여행에 담김',
      if (trips > 1) '여행 $trips곳에 담김',
    ].join(', ');
    if (widget.onTap == null && widget.onLongPress == null) {
      return Semantics(label: label, image: true, excludeSemantics: true, child: withPop);
    }
    return Pressable(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              final box = context.findRenderObject();
              if (box is RenderBox && box.attached) widget.onLongPress!(box.localToGlobal(Offset.zero) & box.size);
            },
      semanticsLabel: label,
      child: ExcludeSemantics(child: withPop),
    );
  }

  double _chipReserve(ReelSize s, ReelState st, bool showPlace) {
    if (!showPlace || st == ReelState.notPlace) return s == ReelSize.m ? 8 : 6;
    return (s == ReelSize.m ? 8 : 6) * 2 + (s == ReelSize.m ? 28 : 36);
  }

  Widget _frames(Size size) {
    final frames = widget.save.frames;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    DecorationImage img(int i) => DecorationImage(
          image: SessionImage(frames[i], width: size.width, dpr: dpr),
          fit: BoxFit.cover,
          onError: (e, st) {
            if (!mounted || _framesDead) return;
            // 지금 것이 실패하면 다음, 모두 실패면 포스터
            if (frames.length <= 1) {
              setState(() => _framesDead = true);
            } else {
              setState(() => _idx = (_idx + 1) % frames.length);
              if (_idx == 0) setState(() => _framesDead = true);
            }
          },
        );
    return AnimatedBuilder(
      animation: Listenable.merge([_fade, _zoom]),
      builder: (context, _) {
        final z = ambientOn ? 1 + 0.04 * _zoom.value : 1.0;
        return Transform.scale(
          scale: z,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_fade.value < 1 && _prevIdx != _idx) DecoratedBox(decoration: BoxDecoration(image: img(_prevIdx))),
              Opacity(opacity: _fade.value, child: DecoratedBox(decoration: BoxDecoration(image: img(_idx)))),
            ],
          ),
        );
      },
    );
  }
}

// ---------- 포스터 얼굴 ----------

/// 종류 색 면 + 옅은 무늬 + (size가 있으면) 머리말·포스터 글씨. size가 null이면 글자 없음(사진 밑·썸네일).
class PosterFace extends StatelessWidget {
  const PosterFace({super.key, required this.save, this.size, this.alt = false, this.chipReserve = 44, this.top});

  final Save save;
  final ReelSize? size;
  final bool alt;

  /// 아래 장소 칩이 차지하는 높이(포스터 글씨가 닿지 않게)
  final double chipReserve;

  /// 포스터 글씨 위 여백(없으면 m 44 · s 36)
  final double? top;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final cat = c.cat(save.place.category);
    final bg = cat.face(alt: alt);
    final s = size;
    return DecoratedBox(
      decoration: BoxDecoration(color: bg),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Pattern(kind: patternFor(save.id), seed: save.id, color: cat.fg, opacity: 0.16),
          if (s != null) _PosterText(save: save, size: s, fg: cat.fg, chipReserve: chipReserve, top: top),
        ],
      ),
    );
  }
}

class _PosterText extends StatelessWidget {
  const _PosterText({required this.save, required this.size, required this.fg, required this.chipReserve, this.top});
  final Save save;
  final ReelSize size;
  final Color fg;
  final double chipReserve;
  final double? top;

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    final m = size == ReelSize.m;
    final notPlace = save.place.status == PlaceStatus.notPlace;
    final cat = save.place.category;
    final area = _nz(save.place.area) ?? _nz(save.place.city);
    final kicker = notPlace ? '릴스' : (area != null ? '${catLabel(cat)} · $area' : catLabel(cat));
    final headStyle = (m
            ? TripinText.resize(t.title2, 22, 24, weight: FontWeight.w800, letterSpacing: 22 * -0.03)
            : TripinText.resize(t.body1, 17, 22, weight: FontWeight.w800, letterSpacing: 17 * -0.03))
        .copyWith(color: fg);
    final top = this.top ?? (m ? 44.0 : 36.0);
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context);
        final kickerH = m ? scale.scale(16) + 8 : 0.0;
        final lineH = scale.scale(headStyle.fontSize!) * headStyle.height!;
        final avail = box.maxHeight - top - kickerH - chipReserve;
        final maxLines = m ? 4 : 3;
        final lines = (avail / lineH).floor().clamp(1, maxLines);
        return Padding(
          padding: EdgeInsets.only(top: top, left: m ? 12 : 8, right: m ? 12 : 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m) ...[
                Row(
                  children: [
                    TripinIcon(notPlace ? TI.reel : categoryIcon(cat), size: 14, color: fg),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(kicker, style: t.micro.copyWith(fontWeight: FontWeight.w700, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Text(TripinText.keepAll(reelCaption(save)), style: TripinText.ja(headStyle), maxLines: lines, overflow: TextOverflow.ellipsis),
            ],
          ),
        );
      },
    );
  }
}

String? _nz(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

// ---------- 위 줄 칩 ----------

class _PlayDot extends StatelessWidget {
  const _PlayDot({required this.size, required this.icon});
  final double size, icon;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.only(left: 2),
      decoration: BoxDecoration(color: c.scrim, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: TripinIcon(TI.play, size: icon, color: c.onScrim, filled: true),
    );
  }
}

class _DurChip extends StatelessWidget {
  const _DurChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: c.scrim, borderRadius: BorderRadius.circular(11)),
      alignment: Alignment.center,
      child: Text(text, style: TripinText.tabular(t.micro.copyWith(fontWeight: FontWeight.w700, color: c.onScrim))),
    );
  }
}

class _TripChip extends StatelessWidget {
  const _TripChip(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(11)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TripinIcon(TI.tabTrips, size: 12, color: c.onInk),
          const SizedBox(width: 4),
          Text(count > 1 ? '담김 $count' : '담김', style: TripinText.tabular(t.micro.copyWith(color: c.onInk))),
        ],
      ),
    );
  }
}

// ---------- 사진 모드 아래 띠 ----------

class _Band extends StatelessWidget {
  const _Band({required this.save, required this.size, required this.state, required this.showPlace, required this.chipKey});
  final Save save;
  final ReelSize size;
  final ReelState state;
  final bool showPlace;
  final GlobalKey chipKey;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final m = size == ReelSize.m;
    return Container(
      color: c.scrim,
      padding: m ? const EdgeInsets.fromLTRB(12, 8, 12, 12) : const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m)
            Text(
              TripinText.keepAll(reelCaption(save)),
              style: TripinText.ja(t.body2.copyWith(fontWeight: FontWeight.w700, color: c.onScrim)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (m && showPlace && state != ReelState.notPlace) const SizedBox(height: 4),
          if (showPlace) PlaceLine(key: chipKey, save: save, state: state, onPoster: false, size: size),
        ],
      ),
    );
  }
}

/// 장소 줄·칩(웹 PlaceLine): 띠 위 찾음은 글자 줄(높이 28), 그 밖(포스터 위·찾는 중·경고)은 칩.
class PlaceLine extends StatelessWidget {
  const PlaceLine({super.key, required this.save, required this.state, required this.onPoster, this.size = ReelSize.m});

  final Save save;
  final ReelState state;
  final bool onPoster;
  final ReelSize size;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final chip = onPoster || state != ReelState.found;
    final style = t.captionStrong.copyWith(color: c.onScrim);
    final List<Widget> kids;
    var warn = false;
    switch (state) {
      case ReelState.analyzing:
      case ReelState.relocating:
        kids = [
          WaitDots(color: c.onScrim, size: 5, gap: 3),
          const SizedBox(width: 6),
          Flexible(child: Text(state == ReelState.relocating ? '위치를 다시 찾는 중' : '장소 찾는 중', style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ];
      case ReelState.noLocation:
        warn = true;
        kids = [
          TripinIcon(TI.warning, size: 14, color: c.warning),
          const SizedBox(width: 6),
          Flexible(child: Text('위치 확인 필요', style: style.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ];
      case ReelState.notPlace:
        return const SizedBox.shrink();
      case ReelState.found:
        final name = reelPlaceName(save);
        if (name == null) return const SizedBox.shrink();
        kids = [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: CustomPaint(
              size: const Size(8, 10),
              painter: BrandPinPainter(fill: c.onAccent),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              TripinText.keepAll(name),
              style: TripinText.ja(style),
              maxLines: size == ReelSize.s && chip ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (save.placeConfirmed != null) ...[
            const SizedBox(width: 4),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: c.success, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: TripinIcon(TI.check, size: 10, color: c.onInk, stroke: 3),
            ),
          ],
        ];
    }
    final row = Row(mainAxisSize: MainAxisSize.min, children: kids);
    if (!chip) return SizedBox(height: 28, child: row);
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
      decoration: BoxDecoration(
        color: warn ? c.raised : c.posterChip,
        borderRadius: BorderRadius.circular(14),
      ),
      child: row,
    );
  }
}

// ---------- 튀어나오는 핀(지도가 안 보이는 화면) ----------

class _PopPin extends StatelessWidget {
  const _PopPin({required this.anim, required this.save, required this.width});
  final Animation<double> anim;
  final Save save;
  final double width;

  @override
  Widget build(BuildContext context) {
    final box = pinBoxSize(PinKind.reel, 40);
    return Positioned(
      left: width / 2 - box.width / 2,
      top: -box.height / 2,
      width: box.width,
      height: box.height,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: anim,
          builder: (context, child) {
            // 웹: opacity [0,1,1,0], y [12,-28,-30,-44], scale [.4,1.12,1,.9], times [0,.3,.78,1]
            final t = anim.value;
            double lerp3(List<double> v) {
              if (t < 0.3) return v[0] + (v[1] - v[0]) * Ease.out.transform(t / 0.3);
              if (t < 0.78) return v[1] + (v[2] - v[1]) * ((t - 0.3) / 0.48);
              return v[2] + (v[3] - v[2]) * ((t - 0.78) / 0.22);
            }

            return Opacity(
              opacity: lerp3([0, 1, 1, 0]).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, lerp3([12, -28, -30, -44])),
                child: Transform.scale(scale: lerp3([0.4, 1.12, 1, 0.9]), child: child),
              ),
            );
          },
          child: PinGlyph(kind: PinKind.reel, category: save.place.category, size: 40),
        ),
      ),
    );
  }
}

// ---------- 누르지 않는 포스터 · 비행 모양 ----------

/// 누르지 않는 포스터(완료·옮기기 부채꼴·온보딩) — 프레임을 쓰지 않음
class ReelPoster extends StatelessWidget {
  const ReelPoster({super.key, required this.save, this.size = ReelSize.m, this.tripCount = 0, this.alt});

  final Save save;
  final ReelSize size;
  final int tripCount;
  final bool? alt;

  @override
  Widget build(BuildContext context) => ReelCard(save: save, size: size, poster: true, tripCount: tripCount, posterAltOverride: alt);
}

/// Hero 비행 중 모양: 사진(첫 프레임) 또는 포스터 바탕+무늬만, 반경 보간(글자 없음).
/// 사진은 [SessionPhoto](gapless) — 디코드 폭은 비행 내내 [photoWidth]로 고정한다(없으면 화면 폭 = 몰입 보기와 같은 키).
/// 매 프레임 바뀌는 비행 크기로 키를 만들면 프레임마다 새로 읽느라 사진이 비고 아래 포스터가 깜빡인다(2026-12-08 원인).
class ReelFlight extends StatelessWidget {
  const ReelFlight({super.key, required this.save, required this.radius, this.alt = false, this.photoWidth});
  final Save save;
  final double radius;
  final bool alt;

  /// 사진 디코드 기준 폭(pt, 비행 내내 고정). null이면 화면 폭.
  final double? photoWidth;

  /// 릴스 Hero의 비행 셔틀(목록 카드·장소 면 카드·몰입 보기 사진 층 공용 — 모든 릴스 Hero가 이것을 쓴다).
  /// Flutter는 목적지 Hero의 builder를 먼저 쓰므로(heroes.dart: toHero ?? fromHero) 여는 쪽·닫는 쪽 어느 Hero의 builder가 불려도
  /// 같은 셔틀이 나와야 한다. 사진 폭은 [flightPhotoWidth](출발·목적지 중 큰 폭)로 비행 내내 고정.
  static HeroFlightShuttleBuilder shuttle(Save save, {required bool alt}) => (ctx, anim, dir, from, to) {
        final photoWidth = flightPhotoWidth(from, to);
        return AnimatedBuilder(
          animation: anim,
          builder: (context, _) => ReelFlight(save: save, radius: T.rReel * (1 - anim.value), alt: alt, photoWidth: photoWidth),
        );
      };

  /// 비행 사진 디코드 폭 = 출발·목적지 Hero 중 큰 폭(몰입 보기가 끼면 화면 폭 — 이미 디코드해 둔 버킷).
  /// 목적지 폭만 쓰면 몰입 보기 → 목록으로 돌아갈 때 카드 폭 버킷(작은 사진)을 첫 프레임부터 그려, 선명하다가 흐려진다.
  /// 둘 다 모르면 null(화면 폭).
  static double? flightPhotoWidth(BuildContext from, BuildContext to) {
    final a = widthOf(from), b = widthOf(to);
    if (a == null || b == null) return a ?? b;
    return a > b ? a : b;
  }

  /// Hero 폭(flightShuttleBuilder의 from·to HeroContext) — 비행이 시작될 때 둘 다 배치돼 있다. 모르면 null.
  static double? widthOf(BuildContext heroContext) {
    final box = heroContext.findRenderObject();
    if (box is RenderBox && box.hasSize && box.size.width > 0) return box.size.width;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final frame = save.frames.isEmpty || SessionImage.recentlyFailed(save.frames.first) ? null : save.frames.first;
    final w = photoWidth ?? MediaQuery.sizeOf(context).width;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          PosterFace(save: save, alt: alt),
          if (frame != null) SessionPhoto(frame, key: ValueKey(frame), width: w),
        ],
      ),
    );
  }
}
