// 아이콘 버튼(명세 §6.1 TIconButton): 원 44, label은 접근 이름(필수).
// tone: plain(바탕 없음, text1) · surface(종이 회색 원) · raised(흰 원 + 그림자) · scrim(사진 위 어두운 원, 흰 아이콘)
import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../icons/tripin_icon.dart';
import '../theme/tripin_colors.dart';
import 'pressable.dart';

enum TIconTone { plain, surface, raised, scrim }

class TIconButton extends StatelessWidget {
  const TIconButton(
    this.icon, {
    super.key,
    required this.label,
    this.onPressed,
    this.size = 44,
    this.iconSize = 24,
    this.tone = TIconTone.plain,
    this.color,
    this.haptic,
    this.filled = false,
  });

  final String icon;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final TIconTone tone;

  /// 아이콘 색(기본: tone에 맞춤)
  final Color? color;
  final Haptic? haptic;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final (Color? bg, Color fg, List<BoxShadow> sh) = switch (tone) {
      TIconTone.plain => (null, c.text1, const <BoxShadow>[]),
      TIconTone.surface => (c.surface, c.text1, const <BoxShadow>[]),
      TIconTone.raised => (c.raised, c.text1, c.shadow1),
      TIconTone.scrim => (c.scrim, c.onScrim, const <BoxShadow>[]),
    };
    final fgE = color ?? fg;
    final off = onPressed == null;
    return Pressable(
      onTap: onPressed,
      enabled: !off,
      tapHaptic: haptic,
      semanticsLabel: label,
      scale: 0.92,
      child: SizedBox.square(
        dimension: size < 44 ? 44 : size,
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              boxShadow: sh,
              border: tone == TIconTone.raised ? c.outline : null,
            ),
            alignment: Alignment.center,
            child: TripinIcon(icon, size: iconSize, color: off ? fgE.withValues(alpha: 0.4) : fgE, filled: filled),
          ),
        ),
      ),
    );
  }
}
