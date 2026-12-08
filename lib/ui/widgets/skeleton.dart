// 스켈레톤 묶음(명세 §6.1 Skeleton, 웹 ui/skeleton.tsx)과 기다림 점 세 개.
// - 실제 내용과 같은 크기·같은 자리. SkeletonScope 하나가 1.2초 주기로 surface와 surfacePress 사이 숨쉬기(화면당 컨트롤러 1개).
// - DelayedSkeleton: 200ms 안에 끝나면 아무것도 안 그림, 넘으면 스켈레톤, 내용이 오면 같은 자리에서 바로(연출 없음).
// - WaitDots: 스피너 대신 점 세 개(6pt, 사이 4, 1.2초 · 150ms 차례 — 웹 data-wait='dots').
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../graphics/ticket/ticket_kind.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

// ---------- 점 세 개 ----------

class WaitDots extends StatefulWidget {
  const WaitDots({super.key, this.color, this.size = 6, this.gap = 4, this.semanticsLabel});

  final Color? color;
  final double size;
  final double gap;

  /// 주면 '불러오는 중' 같은 이름을 읽어 줌
  final String? semanticsLabel;

  @override
  State<WaitDots> createState() => _WaitDotsState();
}

class _WaitDotsState extends State<WaitDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // 웹 @keyframes dots: 0·80·100% → .25, 40% → 1 (ease-in-out)
  static double _alpha(double t) {
    final p = t % 1;
    if (p <= 0.4) return 0.25 + 0.75 * Curves.easeInOut.transform(p / 0.4);
    if (p <= 0.8) return 1 - 0.75 * Curves.easeInOut.transform((p - 0.4) / 0.4);
    return 0.25;
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? DefaultTextStyle.of(context).style.color ?? TripinColors.of(context).text2;
    final dots = AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) SizedBox(width: widget.gap),
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: color.withValues(alpha: color.a * _alpha(_c.value - i * 0.125)),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
    if (widget.semanticsLabel == null) return ExcludeSemantics(child: dots);
    return Semantics(label: widget.semanticsLabel, liveRegion: true, child: ExcludeSemantics(child: dots));
  }
}

// ---------- 숨쉬기 범위 ----------

class _SkTick extends InheritedNotifier<Animation<double>> {
  const _SkTick({required Animation<double> anim, required super.child}) : super(notifier: anim);
}

/// 스켈레톤 조각들이 함께 숨쉬는 범위(화면당 하나). 없으면 조각은 surface로 멈춰 있다.
class SkeletonScope extends StatefulWidget {
  const SkeletonScope({super.key, required this.child});
  final Widget child;

  @override
  State<SkeletonScope> createState() => _SkeletonScopeState();
}

class _SkeletonScopeState extends State<SkeletonScope> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SkTick(anim: _c, child: widget.child);
}

Color _skColor(BuildContext context) {
  final c = TripinColors.of(context);
  final a = context.dependOnInheritedWidgetOfExactType<_SkTick>()?.notifier;
  if (a == null) return c.surface;
  return Color.lerp(c.surface, c.surfacePress, Curves.easeInOut.transform(a.value))!;
}

/// 상자 자리(썸네일·지도·버튼·칩)
class SkBox extends StatelessWidget {
  const SkBox({super.key, this.w, required this.h, this.r = T.rMd});
  final double? w;
  final double h;
  final double r;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: _skColor(context), borderRadius: BorderRadius.circular(r)),
        ),
      );
}

/// 글자 한 줄 자리: 높이 = 그 단의 줄 높이, 칠한 막대 = 글자 크기
class SkLine extends StatelessWidget {
  const SkLine(this.style, {super.key, this.widthFactor = 1});
  final TextStyle style;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final fs = style.fontSize ?? 15;
    final lh = fs * (style.height ?? 1.4);
    return ExcludeSemantics(
      child: SizedBox(
        height: lh,
        child: FractionallySizedBox(
          widthFactor: widthFactor,
          alignment: Alignment.centerLeft,
          child: Center(
            child: Container(
              height: fs * 0.9,
              decoration: BoxDecoration(color: _skColor(context), borderRadius: BorderRadius.circular(T.rSm / 2)),
            ),
          ),
        ),
      ),
    );
  }
}

/// 릴스 격자 자리(2열, 옆 20, 사이 12 — 카드 169×300 비율 9:16)
class SkReelGrid extends StatelessWidget {
  const SkReelGrid(this.n, {super.key, this.columns = 2});
  final int n;
  final int columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - T.gutter * 2 - T.s3 * (columns - 1)) / columns;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Wrap(
              spacing: T.s3,
              runSpacing: T.s3,
              children: [for (var i = 0; i < n; i++) SkBox(w: w, h: w * 16 / 9, r: T.rReel)],
            ),
          );
        },
      );
}

/// 티켓 자리(변형 높이 그대로)
class SkTicket extends StatelessWidget {
  const SkTicket(this.variant, {super.key});
  final TicketVariant variant;

  @override
  Widget build(BuildContext context) => SkBox(h: ticketHeight(variant), r: T.rXl);
}

/// 목록 행 자리(행 높이 그대로, 옆 20)
class SkRows extends StatelessWidget {
  const SkRows(this.n, {super.key, this.height = 64, this.thumb = false});
  final int n;
  final double height;
  final bool thumb;

  @override
  Widget build(BuildContext context) {
    final tt = TripinText.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: Row(
                children: [
                  if (thumb) ...[const SkBox(w: 48, h: 48, r: T.rMd), const SizedBox(width: T.s3)],
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [SkLine(tt.body1, widthFactor: 0.6 - (i % 3) * 0.1), SkLine(tt.caption, widthFactor: 0.35)],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 연결 코드 칸 자리(4칸, 높이 76 — F4 코드 칸과 같은 자리)
class SkCodeCells extends StatelessWidget {
  const SkCodeCells({super.key, this.count = 4, this.cellHeight = 76});
  final int count;
  final double cellHeight;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: T.s2),
            SkBox(w: 64, h: cellHeight, r: T.rLg),
          ],
        ],
      );
}

/// 200ms 규칙(웹 useFrameSkeleton): 그 안에 끝나면 아무것도 안 그림, 넘으면 skeleton, 내용이 오면 같은 자리에서 바로 child.
class DelayedSkeleton extends StatefulWidget {
  const DelayedSkeleton({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
    this.delay = const Duration(milliseconds: 200),
    this.onSkeletonShown,
  });

  final bool loading;
  final Widget skeleton;
  final Widget child;
  final Duration delay;

  /// 스켈레톤을 한 번이라도 그렸을 때(PlayOnce.markSkeleton에 넘김 — 그 뒤 내용은 연출 없이)
  final VoidCallback? onSkeletonShown;

  @override
  State<DelayedSkeleton> createState() => _DelayedSkeletonState();
}

class _DelayedSkeletonState extends State<DelayedSkeleton> {
  Timer? _t;
  bool _late = false;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() {
    _t?.cancel();
    _late = false;
    if (!widget.loading) return;
    _t = Timer(widget.delay, () {
      if (!mounted) return;
      setState(() => _late = true);
      widget.onSkeletonShown?.call();
    });
  }

  @override
  void didUpdateWidget(DelayedSkeleton old) {
    super.didUpdateWidget(old);
    if (old.loading != widget.loading) {
      if (widget.loading) {
        _arm();
      } else {
        _t?.cancel();
      }
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.loading) return widget.child;
    if (!_late) return const SizedBox.shrink();
    return widget.skeleton;
  }
}
