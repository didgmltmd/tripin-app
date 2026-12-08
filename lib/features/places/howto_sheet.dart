// P6 장소 더하기(명세 §7 P6, 웹 features/howto-sheet.tsx 문구·세 경우 그대로, W2).
// showHowtoSheet(context, {Rect? from}) = showPillSheet(높이 540, from) — 알약 + 에서는 알약에서, 그 밖은 그 버튼 사각에서 자란다(SM9).
// - 맨 위 장면 350×150(웹 HowtoScene): 릴스 카드에서 종이비행기가 점선 따라 지도 조각으로 → 종류 핀이 꽂힘(1.3초, 열 때 한 번).
// - 본문: 계정 이름을 앎 → 'DM으로 릴스 보내기' / 모름·연결됨 → 같은 줄(누르면 3단계가 그 자리에서 펼쳐짐, 시트 높이 그대로)
//   / 모름·미연결 → '인스타 계정 연결하기'가 주인공. 그 아래 연결 상태 줄 + 준비 중 두 줄.
// - 알약 자리 주 버튼: 계정을 앎 → [DM 보내러 가기] / 미연결 → [인스타 계정 연결하기](→ /connect) / 모름·연결됨 → [닫기].
// - 인스타로 나갔다 돌아오면 시트를 접고(300ms) 장소 탭에서 새 저장이 떨어지는 것을 보여 준다(PlacesBridge.instaOut).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart' show AppNav;
import '../../copy/soon.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../ui/graphics/paper_plane.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/graphics/scenes/scene_parts.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/sheets/pill_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../util/format.dart' show accountTo, igName;
import '../place/open_link.dart';
import 'places_bridge.dart';

const double kHowtoSheetHeight = 540;

/// 시트 제목(웹 레이어 title)
const String kHowtoTitle = '장소 더하기';

Future<void> showHowtoSheet(BuildContext context, {Rect? from}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final s = container.read(sessionProvider);
  final account = cleanAccount(s.account);
  final linked = s.links.isNotEmpty;
  void goConnect(BuildContext sheet) {
    SheetScope.close<void>(sheet);
    final router = AppNav.router;
    if (router != null) unawaited(router.push('/connect'));
  }

  final PillCta cta;
  if (account != null) {
    cta = PillCta.custom(
      (c) => PillCtaButton('DM 보내러 가기', icon: TI.send, onPressed: () {
        PlacesBridge.instaOut();
        unawaited(openExternal(dmUrl(account)));
      }),
    );
  } else if (!linked) {
    cta = PillCta.custom((c) => PillCtaButton('인스타 계정 연결하기', icon: TI.link, onPressed: () => goConnect(c)));
  } else {
    cta = PillCta.custom((c) => PillCtaButton('닫기', onPressed: () => SheetScope.close<void>(c)));
  }
  return showPillSheet<void>(
    context,
    height: kHowtoSheetHeight,
    from: from,
    semanticsLabel: kHowtoTitle,
    cta: cta,
    body: (context) => HowtoBody(onConnect: () => goConnect(context)),
  );
}

/// 저장하는 법 3단계(T1 빈 상태 '연결됨·저장 0'과 이 시트가 함께 씀)
class HowtoSteps extends StatelessWidget {
  const HowtoSteps({super.key, required this.account});
  final String? account;

  @override
  Widget build(BuildContext context) {
    final a = cleanAccount(account);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const InfoRow(TI.reel, Text('인스타에서 릴스를 열고')),
        const InfoRow(TI.share, Text('공유 버튼을 눌러')),
        InfoRow(TI.send, Text(a != null ? '${accountTo(a)} 보내요' : '연결 코드를 보냈던 DM 방을 골라 보내요')),
      ],
    );
  }
}

class HowtoBody extends ConsumerStatefulWidget {
  const HowtoBody({super.key, required this.onConnect});
  final VoidCallback onConnect;

  @override
  ConsumerState<HowtoBody> createState() => _HowtoBodyState();
}

class _HowtoBodyState extends ConsumerState<HowtoBody> {
  bool _open = false;
  AppLifecycleListener? _life;

  @override
  void initState() {
    super.initState();
    // 인스타로 나갔다 돌아오면 시트를 접는다(300ms)
    _life = AppLifecycleListener(
      onResume: () {
        if (!mounted || !PlacesBridge.instaPending) return;
        SheetScope.close<void>(context);
      },
    );
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final s = ref.watch(sessionProvider);
    final account = cleanAccount(s.account);
    final linked = s.links.isNotEmpty;

    final Widget hero;
    if (account != null) {
      hero = _HeroRow(
        icon: TI.send,
        label: 'DM으로 릴스 보내기',
        caption: '${accountTo(account)} 보내면 장소를 찾아 저장해요',
        onTap: () {
          PlacesBridge.instaOut();
          unawaited(openExternal(dmUrl(account)));
        },
      );
    } else if (linked) {
      hero = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroRow(
            icon: TI.send,
            label: 'DM으로 릴스 보내기',
            caption: '연결 코드를 보냈던 DM 방에 공유하면 장소를 찾아 저장해요',
            trailing: AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: Dur.base,
              child: TripinIcon(TI.chevronDown, size: 20, color: c.text2),
            ),
            expanded: _open,
            onTap: () => setState(() => _open = !_open),
          ),
          ClipRect(
            child: AnimatedAlign(
              alignment: Alignment.topCenter,
              heightFactor: _open ? 1 : 0,
              duration: reduceMotion(context) ? Duration.zero : Dur.base,
              curve: Ease.out,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(T.gutter + 8, 0, T.gutter, T.s2),
                child: HowtoSteps(account: null),
              ),
            ),
          ),
        ],
      );
    } else {
      hero = _HeroRow(
        icon: TI.link,
        label: '인스타 계정 연결하기',
        caption: '연결 코드를 DM으로 보내면 그다음부터 릴스가 여기 모여요',
        trailing: TripinIcon(TI.chevronRight, size: 20, color: c.text2),
        onTap: widget.onConnect,
      );
    }

    final scroll = SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: T.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: T.s1),
            child: SizedBox(height: 150, child: HowtoScene()),
          ),
          const SizedBox(height: T.s2),
          hero,
          if (!linked && account != null)
            _HeroRow(
              icon: TI.link,
              label: '인스타 계정 연결하기',
              caption: '연결해야 DM으로 보낸 릴스가 여기 모여요',
              trailing: TripinIcon(TI.chevronRight, size: 20, color: c.text2),
              onTap: widget.onConnect,
            ),
          if (linked)
            for (final l in s.links)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s2),
                child: Row(
                  children: [
                    TripinIcon(TI.checkCircle, size: 20, color: c.success),
                    const SizedBox(width: T.s3),
                    Expanded(
                      child: Text(
                        (l.username ?? '').isNotEmpty ? '${igName(l.username)} 계정으로 보낸 릴스가 저장돼요' : '연결한 인스타 계정으로 보낸 릴스가 저장돼요',
                        style: t.body2.copyWith(color: c.text1),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: T.s2),
          const SoonRow(SoonId.googleMapsImport),
          const SoonRow(SoonId.screenshotSave),
        ],
      ),
    );

    // 제목은 머리 줄(56)에 — PillSheet 머리는 닫기(×)만 있어 본문이 위로 올려 그린다
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: scroll),
        Positioned(
          left: T.gutter,
          right: 64,
          top: -56 + T.s5,
          child: Semantics(
            header: true,
            child: Text(kHowtoTitle, style: t.title2.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
    );
  }
}

/// 큰 줄 64(아이콘 원 40 + 이름 body1 700 + 설명 caption)
class _HeroRow extends StatelessWidget {
  const _HeroRow({required this.icon, required this.label, required this.caption, required this.onTap, this.trailing, this.expanded});

  final String icon;
  final String label;
  final String caption;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Semantics(
      expanded: expanded,
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        semanticsLabel: '$label, $caption',
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s2),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c.accentSoft, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: TripinIcon(icon, size: 22, color: c.accentText),
                  ),
                  const SizedBox(width: T.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1)),
                        const SizedBox(height: 2),
                        Text(caption, style: t.caption.copyWith(color: c.text2)),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: T.s2), trailing!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- 장면: 릴스 → DM(종이비행기) → 지도에 핀(웹 HowtoScene, viewBox 320×112) ----------

const List<Offset> _kSceneRoute = [Offset(82, 34), Offset(150, 14), Offset(226, 34)];
const Offset _kScenePin = Offset(250, 78);

class HowtoScene extends StatefulWidget {
  const HowtoScene({super.key, this.play = true});
  final bool play;

  @override
  State<HowtoScene> createState() => _HowtoSceneState();
}

class _HowtoSceneState extends State<HowtoScene> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  bool _started = false;
  bool _pinPlay = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.play && !reduceMotion(context)) {
      _pinPlay = true;
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _at(double ms, double from, double dur) => ((ms - from) / dur).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final colors = TripinColors.of(context);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          const vb = Size(320, 112);
          final s = math.min(box.maxWidth / vb.width, box.maxHeight / vb.height);
          final ox = (box.maxWidth - vb.width * s) / 2, oy = (box.maxHeight - vb.height * s) / 2;
          Offset map(Offset p) => Offset(ox + p.dx * s, oy + p.dy * s);
          final route = [for (final p in _kSceneRoute) map(p)];
          final pinSize = 26 * s;
          final pinBox = pinBoxSize(PinKind.category, pinSize);
          final pinTip = map(_kScenePin);
          final anchor = pinAnchor(PinKind.category, pinSize);
          return AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final ms = _c.value * 1300;
              final reel = _c.value >= 1 ? 1.0 : SpringCurve(Springs.enter).transform(_at(ms, 120, 450));
              final draw = Ease.inOut.transform(_at(ms, 300, 600));
              final plane = Ease.inOut.transform(_at(ms, 300, 650));
              final pinOn = _c.value >= 1 || ms >= 920;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _ScenePainter(colors, s, Offset(ox, oy), reel),
                    ),
                  ),
                  Positioned.fill(child: RouteLine(points: route, curve: 0.6, progress: draw, width: 2.5)),
                  if (plane > 0 && plane < 1) Positioned.fill(child: PaperPlane(points: route, curve: 0.6, progress: plane, size: 16 * s)),
                  if (pinOn)
                    Positioned(
                      left: pinTip.dx - anchor.dx,
                      top: pinTip.dy - anchor.dy,
                      width: pinBox.width,
                      height: pinBox.height,
                      child: PinDrop(
                        kind: PinKind.category,
                        category: PlaceCategory.restaurant,
                        tone: PinTone.category,
                        size: pinSize,
                        play: _pinPlay,
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.c, this.s, this.o, this.reel);
  final TripinColors c;
  final double s;
  final Offset o;
  final double reel;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(o.dx, o.dy)
      ..scale(s);
    paintMapPatch(canvas, const Rect.fromLTWH(188, 12, 120, 90), c, seed: 7, radius: 16);
    if (reel > 0) {
      canvas.saveLayer(null, Paint()..color = c.viewerBg.withValues(alpha: reel.clamp(0.0, 1.0)));
      paintMiniReel(canvas, Offset(58, 60 + 14 * (1 - reel)), 44, PlaceCategory.restaurant, c, rot: -8);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.reel != reel || old.s != s || old.c != c;
}
