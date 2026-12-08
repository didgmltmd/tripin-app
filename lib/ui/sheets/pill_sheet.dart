// PillSheet(명세 §5.4 · SM9): 알약 자리에서 위로 자라는 한 장의 면(P6 장소 더하기·R2 장소 담기).
// - 폭 = 알약 폭(화면 − 32), 위 모서리 28, 아래 모서리 32(= 알약 반경). 면의 맨 아래 64가 알약 자리이고 그 안에 주 버튼(342×48, 반경 24, 잉크).
// - 알약 + 에서 열 때: 알약 사각의 윗변만 위로 올라가 면이 됨(420ms Ease.out). 알약 자리에서는 탭 글자·아이콘이 위로 12 빠지며 150ms에 사라지고
//   같은 자리에 주 버튼이 아래에서 12 올라오며 나타남('알약이 버튼으로 변신'). '+'는 45° 돌아 '×'가 되어 면 오른쪽 위(닫기)로 옮겨감(250ms).
//   면 내용은 120ms 뒤 올라옴. 닫기는 거꾸로 300ms.
// - from(알약 + 밖의 버튼에서 열 때): 그 사각에서 자라 아래 끝이 알약 자리에 내려앉는다.
//   알약이 숨은 화면(V1·V2)·from이 있을 때는 '+ → ×' 변신·탭 글자 빠짐을 생략하고 주 버튼만 페이드 인.
// - 높이: 시트마다 고정(P6 540, R2 = maxSheetHeight). 닫기: 끌어 내리기·바깥 누름·뒤로·오른쪽 위 × 44.
// - 움직임 줄이기: 150ms 페이드, 아이콘만 바뀜.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../app/shell.dart' show ChromeController, PillTabBar;
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/icon_btn.dart';
import '../widgets/pressable.dart';
import '../widgets/skeleton.dart';
import 'app_sheet.dart';

/// 알약 자리 주 버튼(342×48, 반경 24, 잉크)
class PillCta {
  const PillCta(this.label, {this.onPressed, this.icon, this.busy}) : builder = null;

  /// 글자·켜짐이 바뀌는 버튼(예: R2 '3곳 담기'): builder가 PillCtaButton을 돌려준다
  const PillCta.custom(WidgetBuilder this.builder)
      : label = '',
        onPressed = null,
        icon = null,
        busy = null;

  final String label;
  final VoidCallback? onPressed;
  final String? icon;

  /// 요청 동안 true → 점 세 개(같은 폭·높이)
  final ValueListenable<bool>? busy;
  final WidgetBuilder? builder;
}

/// 알약 자리 주 버튼 모양(PillCta.custom에서 씀)
class PillCtaButton extends StatelessWidget {
  const PillCtaButton(this.label, {super.key, this.onPressed, this.icon, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final enabled = onPressed != null && !loading;
    final off = onPressed == null && !loading;
    final fg = off ? c.onInk.withValues(alpha: 0.4) : c.onInk;
    final bg = off ? c.ink.withValues(alpha: 0.4) : c.ink;
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[TripinIcon(icon!, size: 20, color: fg), const SizedBox(width: T.s2)],
        Flexible(child: Text(label, style: t.body1.copyWith(color: fg), maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        enabled: enabled,
        button: false,
        child: Container(
          height: 48,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
          padding: const EdgeInsets.symmetric(horizontal: T.s4),
          child: loading
              ? Stack(alignment: Alignment.center, children: [Visibility.maintain(visible: false, child: content), WaitDots(color: c.onInk)])
              : content,
        ),
      ),
    );
  }
}

/// PillSheet를 연다. 루트 Navigator에 뜬다. from = 알약 + 밖의 버튼 사각(없으면 알약에서).
Future<R?> showPillSheet<R>(
  BuildContext context, {
  required double height,
  required WidgetBuilder body,
  required PillCta? cta,
  Rect? from,
  double fromRadius = T.rPill,
  String? semanticsLabel,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  final pillFrom = from == null || _samePill(context, from);
  final route = FloatingSheetRoute<R>(
    height: SheetHeight.fixed(height),
    backdrop: c.backdrop,
    from: pillFrom ? null : from,
    fromRadius: fromRadius,
    fadeContent: false,
    semanticsLabel: semanticsLabel,
    builder: (context) => _PillSheetBody(body: body, cta: cta, morph: pillFrom),
  );
  return nav.push<R>(route);
}

bool _samePill(BuildContext context, Rect r) {
  final p = T.pillRect(context);
  return (p.left - r.left).abs() < 1 && (p.top - r.top).abs() < 1 && (p.width - r.width).abs() < 1 && (p.height - r.height).abs() < 1;
}

class _PillSheetBody extends StatelessWidget {
  const _PillSheetBody({required this.body, required this.cta, required this.morph});
  final WidgetBuilder body;
  final PillCta? cta;

  /// 알약에서 열었는지(변신 연출 후보 — 알약이 보였을 때만 실제로 함)
  final bool morph;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context)! as FloatingSheetRoute<Object?>;
    final anim = route.animation!;
    final reduce = reduceMotion(context);
    final doMorph = morph && route.pillWasVisible && !reduce;
    final contentIn = CurvedAnimation(parent: anim, curve: const Interval(120 / 420, 1, curve: Ease.out), reverseCurve: Ease.out);
    // 탭 글자 빠짐(150ms) · 주 버튼 올라옴(80~230ms) · + → ×(250ms)
    final ghostOut = CurvedAnimation(parent: anim, curve: const Interval(0, 150 / 420, curve: Ease.out));
    final ctaIn = doMorph
        ? CurvedAnimation(parent: anim, curve: const Interval(80 / 420, 230 / 420, curve: Ease.out))
        : (reduce ? anim : contentIn);
    final plus = CurvedAnimation(parent: anim, curve: const Interval(0, 250 / 420, curve: Ease.out));

    final ctaWidget = cta == null
        ? const SizedBox.shrink()
        : (cta!.builder != null
            ? Builder(builder: cta!.builder!)
            : (cta!.busy == null
                ? PillCtaButton(cta!.label, onPressed: cta!.onPressed, icon: cta!.icon)
                : ValueListenableBuilder<bool>(
                    valueListenable: cta!.busy!,
                    builder: (context, b, _) => PillCtaButton(cta!.label, onPressed: cta!.onPressed, icon: cta!.icon, loading: b),
                  )));

    final close = TIconButton(TI.close, label: '닫기', onPressed: () => SheetScope.close<Object?>(context));

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 머리 56: 끌기 + 오른쪽 위 닫기(변신 중에는 움직이는 ×가 대신 보임)
                SheetDragArea(
                  child: SizedBox(
                    height: 56,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: T.s2, right: T.s2),
                        child: doMorph
                            ? AnimatedBuilder(
                                animation: anim,
                                child: close,
                                builder: (context, child) =>
                                    Opacity(opacity: anim.value >= 1 ? 1 : 0, child: IgnorePointer(ignoring: anim.value < 1, child: child)),
                              )
                            : close,
                      ),
                    ),
                  ),
                ),
                Expanded(child: FadeTransition(opacity: reduce ? anim : contentIn, child: Builder(builder: body))),
                // 알약 자리 64: 주 버튼
                SizedBox(
                  height: T.tabBar,
                  child: Padding(
                    padding: const EdgeInsets.all(T.s2),
                    child: AnimatedBuilder(
                      animation: ctaIn,
                      child: ctaWidget,
                      builder: (context, child) => Opacity(
                        opacity: ctaIn.value.clamp(0.0, 1.0),
                        child: Transform.translate(offset: Offset(0, doMorph ? 12 * (1 - ctaIn.value) : 0), child: child),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (doMorph) ...[
              // 알약 그림(탭 글자·아이콘)이 위로 12 빠지며 사라짐
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: T.tabBar,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: ghostOut,
                    builder: (context, child) => ghostOut.value >= 1
                        ? const SizedBox.shrink()
                        : Opacity(
                            opacity: 1 - ghostOut.value,
                            child: Transform.translate(offset: Offset(0, -12 * ghostOut.value), child: child),
                          ),
                    child: _GhostTabs(width: w),
                  ),
                ),
              ),
              // + → ×: 행동 버튼 자리에서 오른쪽 위 닫기 자리로, 45° 돌며
              AnimatedBuilder(
                animation: anim,
                builder: (context, _) {
                  final p = plus.value;
                  if (anim.value >= 1) return const SizedBox.shrink();
                  final c = TripinColors.of(context);
                  final from = Offset(w - T.s2 - 24, h - T.s2 - 24);
                  final to = Offset(w - T.s2 - 22, T.s2 + 22);
                  // 돌기·옆 이동은 250ms, 위로는 자라는 면의 윗변을 타고(면과 같은 곡선) — 면 밖으로 나가 잘리지 않게
                  final up = Ease.out.transform(anim.value.clamp(0.0, 1.0));
                  final at = Offset(from.dx + (to.dx - from.dx) * p, from.dy + (to.dy - from.dy) * up);
                  final circle = 48 * (1 - p);
                  return Positioned(
                    left: at.dx - 24,
                    top: at.dy - 24,
                    width: 48,
                    height: 48,
                    child: IgnorePointer(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (circle > 1)
                            Container(width: circle, height: circle, decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle)),
                          Transform.rotate(
                            angle: math.pi / 4 * p,
                            child: TripinIcon(TI.plus, size: 24, color: Color.lerp(c.onAccent, c.text1, p)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

/// 변신 전 알약 그림(바탕 없이 — 시트 면이 이미 raised). 행동 버튼 원은 움직이는 ×가 대신한다.
class _GhostTabs extends StatelessWidget {
  const _GhostTabs({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    final ctl = ChromeController.instance;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: T.tabBar,
        child: ClipRect(
          // 행동 버튼 원(오른쪽 64)은 잘라 낸다
          clipper: _LeftClip(width - T.s2 - 48),
          child: PillTabBar(index: ctl.branchIndex, onTab: (_) {}, ghost: true, bare: true),
        ),
      ),
    );
  }
}

class _LeftClip extends CustomClipper<Rect> {
  _LeftClip(this.right);
  final double right;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, 0, right, size.height);

  @override
  bool shouldReclip(_LeftClip old) => old.right != right;
}
