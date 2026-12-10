// O1 온보딩(명세 §7 O1, 웹 screens/onboarding.tsx 문구). 탭바 없는 종이 바탕, 세로 PageView 3장(Springs.page 스냅).
//  y 55  이야기 막대 3칸(옆 20, 높이 3, 사이 6) — 누르면 그 장으로. 지금 장 막대는 장면이 도는 동안 차오름(움직임 줄이기면 바로 참)
//  y 82  장면 350×262(장마다 처음 보일 때 한 번, 그 뒤 끝 모습) — 글자가 커지면 장면이 줄어 글자 자리를 내줌(넘침 0)
//  y 368 제목 hero 34/40 KineticTitle · y 456 보조 body2 text2(최대 3줄)
//  y 690 '위로 넘기기'(caption + chevron-up, 0.8초 뒤 6pt 튐 1번, 마지막 장에서는 자리를 지킨 채 사라짐)
//  y 738 [시작하기] L primary(옆 20, 아래 안전 영역 + 16) — 어느 장에서나.
// [시작하기] → A2 로그인(start) → 가입 성공: 연결이 없으면 같은 동기 호출 안에서 go('/places') → push('/connect?from=start'),
//   있으면 go('/places'). 시트를 닫으면 그대로. (성공 햅틱은 로그인 시트가 낸다.)
// S1에서 넘어온 첫 진입이면 첫 장 그림이 핀 자리(화면 가운데 96×120)에서 커진다.
import 'dart:async';

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/graphics/kinetic_title.dart';
import '../auth/login_sheet.dart' show takeRecoverAsked;
import '../auth/require_login.dart';
import 'onboarding_scene.dart';
import 'timeline.dart';

/// 장마다 문구(장 1 = 웹 온보딩 그대로, 장 2·3 = 명세 O12 안)
const List<({String title, String sub})> kOnboardingPages = [
  (title: '릴스로 본 맛집,\n지도에 모아 볼까요?', sub: '인스타 DM으로 릴스를 보내면 장소를 찾아 저장해요. 친구와 여행 동선도 함께 짜요.'),
  (title: '보낸 릴스마다 핀이 꽂혀요', sub: '보낸 릴스는 장소를 찾아 지도에 핀으로 꽂혀요.'),
  (title: '친구와 동선을 함께 짜요', sub: '여행을 만들고 친구를 초대해 투표하고 하루 동선을 짜요.'),
];

const String kSwipeHint = '위로 넘기기';
const String kStartLabel = '시작하기';

/// S1 → O1 넘김 표시(S1이 분기 직전에 켬, O1이 처음 그릴 때 한 번 씀)
abstract final class SplashHandoff {
  static bool fromSplash = false;
}

/// 배치 상수(390×844 기준 — 위·아래 안전 영역에서 잰 값)
abstract final class OnbLayout {
  static const double barsTop = 8; // 47 + 8 = 55
  static const double sceneTop = 35; // 47 + 35 = 82
  static const Size scene = Size(350, 262);
  static const double hintH = 24;
  static const double hintGap = 24; // 힌트 아래 ~ 버튼 위
  static const double buttonBottom = 16; // 아래 안전 영역 위 16
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> with TickerProviderStateMixin {
  final PageController _pages = PageController();
  int _page = 0;
  final Set<int> _seen = {};
  final Set<int> _played = {};
  bool _starting = false;
  bool _reduce = false;
  bool _init = false;

  /// 지금 장 막대 차오름(장면 길이)
  late final AnimationController _bar = timelineController(this, kSceneLength, value: 1);

  /// '위로 넘기기' 튐(0.8초 뒤 한 번)
  late final AnimationController _hint = timelineController(this, const Duration(milliseconds: 1250), value: 1);

  /// S1 핀 자리에서 첫 장 그림이 커짐
  late final AnimationController _intro;
  bool _fromSplash = false;

  @override
  void initState() {
    super.initState();
    _intro = timelineController(this, const Duration(milliseconds: 600), value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _reduce = reduceMotion(context);
    _fromSplash = SplashHandoff.fromSplash && !_reduce;
    SplashHandoff.fromSplash = false;
    _markSeen(0);
    if (!_reduce) {
      _hint.forward(from: 0);
      if (_fromSplash) _intro.forward(from: 0);
    }
  }

  void _markSeen(int i) {
    if (_seen.contains(i)) return;
    _seen.add(i);
    if (!_reduce) {
      _played.add(i);
      _bar.forward(from: 0);
    } else {
      _bar.value = 1;
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    _bar.dispose();
    _hint.dispose();
    _intro.dispose();
    super.dispose();
  }

  void _goTo(int i) {
    if (i == _page || i < 0 || i > 2) return;
    if (_reduce) {
      _pages.jumpToPage(i);
      return;
    }
    unawaited(_pages.animateToPage(i, duration: springSettle(Springs.page), curve: SpringCurve(Springs.page)));
  }

  final _startKey = GlobalKey();

  Rect? _rectOfStart() {
    final box = _startKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    try {
      final router = GoRouter.of(context);
      final user = await requireLogin(context, LoginReason.start, from: _rectOfStart()); // 시트가 [시작하기]에서 자람
      // 시트에서 '인스타로 찾기'로 가입했으면 연결 화면을 찾기 모드로(코드를 글로 보내는 안내 — 서버 되찾기 조건)
      final recover = takeRecoverAsked();
      if (user == null || !mounted) return;
      final links = ref.read(sessionProvider).links;
      // 같은 동기 호출 안에서 go → push(연결 화면의 ←·가장자리·'나중에 할게요'가 모두 /places로 pop)
      router.go('/places');
      if (links.isEmpty) unawaited(router.push(recover ? '/connect?from=recover' : '/connect?from=start'));
    } finally {
      _starting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final top = mq.padding.top;
    final bottom = mq.padding.bottom;
    final buttonTop = mq.size.height - bottom - OnbLayout.buttonBottom - T.hL;
    final hintTop = buttonTop - OnbLayout.hintGap - OnbLayout.hintH;
    final pageTop = top + OnbLayout.barsTop + 3 + 16;
    final last = _page == 2;
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // 장들(세로 넘기기)
          Positioned(
            left: 0,
            right: 0,
            top: pageTop,
            bottom: mq.size.height - hintTop + 8,
            child: PageView.builder(
              controller: _pages,
              scrollDirection: Axis.vertical,
              physics: _reduce ? const PageScrollPhysics() : const _SpringPagePhysics(),
              itemCount: kOnboardingPages.length,
              onPageChanged: (i) {
                setState(() => _page = i);
                _markSeen(i);
              },
              itemBuilder: (context, i) => _Page(
                index: i,
                play: _played.contains(i) && i == _page,
                sceneTop: top + OnbLayout.sceneTop - pageTop,
                intro: i == 0 && _fromSplash ? _intro : null,
              ),
            ),
          ),
          // 이야기 막대 3칸
          Positioned(
            left: T.gutter,
            right: T.gutter,
            top: top + OnbLayout.barsTop - 20,
            height: 44,
            child: _StoryBars(page: _page, fill: _bar, onTap: _goTo),
          ),
          // '위로 넘기기'
          Positioned(
            left: 0,
            right: 0,
            top: hintTop,
            height: OnbLayout.hintH,
            child: AnimatedOpacity(
              opacity: last ? 0 : 1,
              duration: Dur.fast,
              child: IgnorePointer(
                ignoring: last,
                child: Semantics(
                  button: true,
                  label: kSwipeHint,
                  onTap: () => _goTo(_page + 1),
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _goTo(_page + 1),
                    child: AnimatedBuilder(
                      animation: _hint,
                      builder: (context, child) {
                        final line = Timeline(_hint.value, 1250);
                        final up = line.seg(800, 180, Ease.out);
                        final down = line.seg(980, 270, Curves.easeIn);
                        return Transform.translate(offset: Offset(0, -6 * (up - down)), child: child);
                      },
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            RotatedBox(quarterTurns: 2, child: TripinIcon(TI.chevronDown, size: 16, color: c.text2)),
                            const SizedBox(width: 4),
                            Text(kSwipeHint, style: t.caption.copyWith(color: c.text2)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // [시작하기]
          Positioned(
            left: T.gutter,
            right: T.gutter,
            top: buttonTop,
            child: KeyedSubtree(key: _startKey, child: TButton(kStartLabel, full: true, onPressed: _start)),
          ),
        ],
      ),
    );
  }
}

/// 한 장: 장면(최대 350×262, 글자가 커지면 줄어듦) → 24 → 제목 → 8 → 보조
class _Page extends StatelessWidget {
  const _Page({required this.index, required this.play, required this.sceneTop, this.intro});

  final int index;
  final bool play;
  final double sceneTop;
  final Animation<double>? intro;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final copy = kOnboardingPages[index];
    Widget scene = OnboardingScene(page: index, play: play);
    final i = intro;
    if (i != null) scene = _FromPin(animation: i, child: scene);
    return Padding(
      padding: EdgeInsets.fromLTRB(T.gutter, sceneTop, T.gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: OnbLayout.scene.height),
              child: Center(
                child: AspectRatio(aspectRatio: OnbLayout.scene.aspectRatio, child: scene),
              ),
            ),
          ),
          const SizedBox(height: T.s6),
          KineticTitle(
            copy.title,
            style: t.hero.copyWith(color: c.text1),
            play: play,
            delay: Beat.title,
            step: const Duration(milliseconds: 60),
          ),
          const SizedBox(height: T.s2),
          RiseIn(
            play: play,
            delay: Beat.sub,
            child: Text(
              TripinText.keepAll(copy.sub),
              style: t.body2.copyWith(color: c.text2),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// 첫 장 그림이 S1 핀 자리(화면 가운데 96×120)에서 제자리로 커진다(Springs.soft)
class _FromPin extends StatelessWidget {
  const _FromPin({required this.animation, required this.child});
  final Animation<double> animation;
  final Widget child;

  static final _soft = SpringCurve(Springs.soft);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final v = animation.value;
      if (v >= 1) return child!;
      final p = _soft.transform(v);
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return Opacity(opacity: v, child: child);
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final screen = MediaQuery.sizeOf(context);
      final pin = Rect.fromCenter(center: screen.center(Offset.zero), width: 96, height: 120);
      final s0 = pin.width / rect.width;
      final dx = (pin.center.dx - rect.center.dx) * (1 - p);
      final dy = (pin.center.dy - rect.center.dy) * (1 - p);
      final s = s0 + (1 - s0) * p;
      return Opacity(
        opacity: (v * 3).clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(dx, dy),
          child: Transform.scale(scale: s, child: child),
        ),
      );
    },
  );
}

/// 이야기 막대 3칸(지나온 장 = 잉크, 지금 장 = 차오름, 앞 장 = 선 색). 칸 누름 = 그 장으로.
class _StoryBars extends StatelessWidget {
  const _StoryBars({required this.page, required this.fill, required this.onTap});
  final int page;
  final Animation<double> fill;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == page,
              label: '${i + 1}번째 장, 3장 중',
              onTap: () => onTap(i),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: Center(
                  child: SizedBox(
                    height: 3,
                    child: AnimatedBuilder(
                      animation: fill,
                      builder: (context, _) {
                        final v = i < page ? 1.0 : (i == page ? fill.value : 0.0);
                        return CustomPaint(
                          painter: _BarPainter(track: c.line, ink: c.text1, value: v),
                          size: Size.infinite,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({required this.track, required this.ink, required this.value});
  final Color track, ink;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = track);
    if (value > 0) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width * value, size.height), r), Paint()..color = ink);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.value != value || old.track != track || old.ink != ink;
}

/// 손을 뗀 뒤 Springs.page로 스냅하는 페이지 물리
class _SpringPagePhysics extends PageScrollPhysics {
  const _SpringPagePhysics({super.parent});

  @override
  _SpringPagePhysics applyTo(ScrollPhysics? ancestor) => _SpringPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => Springs.page;
}
