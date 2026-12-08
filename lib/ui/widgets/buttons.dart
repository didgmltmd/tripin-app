// 버튼(명세 §6.1 TButton, 웹 ui/button.tsx). L 56 반경 28 · M 44 반경 22 · S 40(누름 44) 반경 20.
// primary = ink/onInk · secondary = surface/text1 · tertiary = 투명/text2 · danger = dangerSoft/danger.
// loading이면 글자 자리에 점 세 개(같은 폭·높이 — 버튼 크기가 출렁이지 않음), 버튼 비활성. 꺼짐은 투명도 .4.
import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../icons/tripin_icon.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pressable.dart';
import 'skeleton.dart';

enum TButtonSize { l, m, s }

enum TButtonTone { primary, secondary, tertiary, danger }

class TButton extends StatelessWidget {
  const TButton(
    this.label, {
    super.key,
    this.onPressed,
    this.size = TButtonSize.l,
    this.tone = TButtonTone.primary,
    this.icon,
    this.full = false,
    this.loading = false,
    this.haptic,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final TButtonSize size;
  final TButtonTone tone;

  /// 아이콘 이름(TI.*) — 글자 앞 20
  final String? icon;

  /// 가로 꽉 채움
  final bool full;
  final bool loading;

  /// 누를 때 햅틱(§7 표에 적힌 곳만)
  final Haptic? haptic;
  final String? semanticsLabel;

  static double heightOf(TButtonSize s) => switch (s) {
        TButtonSize.l => T.hL,
        TButtonSize.m => T.hM,
        TButtonSize.s => T.hS,
      };

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final (Color bg, Color fg) = switch (tone) {
      TButtonTone.primary => (c.ink, c.onInk),
      TButtonTone.secondary => (c.surface, c.text1),
      TButtonTone.tertiary => (kClear, c.text2),
      TButtonTone.danger => (c.dangerSoft, c.danger),
    };
    final h = heightOf(size);
    final pad = switch (size) {
      TButtonSize.l => T.s5,
      TButtonSize.m => T.s4,
      TButtonSize.s => T.s3,
    };
    final enabled = onPressed != null && !loading;
    // 꺼짐(로딩 아님): 바탕·글자 투명도 .4
    final off = onPressed == null && !loading;
    final fgE = off ? fg.withValues(alpha: fg.a * 0.4) : fg;
    final bgE = off ? bg.withValues(alpha: bg.a * 0.4) : bg;
    final style = (size == TButtonSize.s ? t.body2Strong : t.body1).copyWith(color: fgE);
    // 글자·아이콘 줄(로딩이면 같은 자리를 차지한 채 숨기고 점 세 개를 얹음 — 폭이 바뀌지 않게)
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[TripinIcon(icon!, size: 20, color: fgE), const SizedBox(width: T.s2)],
        Flexible(child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center)),
      ],
    );
    final body = Container(
      height: h,
      constraints: BoxConstraints(minWidth: h),
      padding: EdgeInsets.symmetric(horizontal: pad),
      decoration: BoxDecoration(color: bgE, borderRadius: BorderRadius.circular(h / 2)),
      // alignment를 주면 느슨한 폭에서 가로를 꽉 채우므로 Center(widthFactor: 1)로 글자 폭만큼
      child: Center(
        widthFactor: 1,
        child: loading
          ? Stack(
              alignment: Alignment.center,
              children: [
                Visibility.maintain(visible: false, child: content),
                WaitDots(color: fg),
              ],
            )
          : content,
      ),
    );
    // S는 보이는 높이 40, 누름 상자 44
    final boxed = size == TButtonSize.s ? SizedBox(height: T.tap, child: Center(widthFactor: full ? null : 1, child: body)) : body;
    return Semantics(
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      button: true,
      enabled: enabled,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        enabled: enabled,
        tapHaptic: haptic,
        button: false,
        child: full ? SizedBox(width: double.infinity, child: boxed) : boxed,
      ),
    );
  }
}

/// 글자 버튼(웹 btn-text): 바탕 없이 글자만, 누름 상자 44. CtaBar의 after 줄('나중에 할게요') 등.
class TTextButton extends StatelessWidget {
  const TTextButton(this.label, {super.key, this.onPressed, this.color, this.strong = true});

  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fg = color ?? c.text2;
    return Pressable(
      onTap: onPressed,
      enabled: onPressed != null,
      semanticsLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: T.tap, minWidth: T.tap),
        child: Center(
          widthFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.s2),
            child: ExcludeSemantics(
              child: Text(label, style: (strong ? t.body2Strong : t.body2).copyWith(color: onPressed == null ? fg.withValues(alpha: 0.4) : fg)),
            ),
          ),
        ),
      ),
    );
  }
}
