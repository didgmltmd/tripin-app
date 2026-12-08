// 배지(명세 §6.1 TBadge — Material `Badge`와 이름이 겹치지 않게). 높이 24, 반경 12, 옆 8, micro.
// accent = accentSoft/accentText · warning · success · neutral(surface/text2)
import 'package:flutter/widgets.dart';

import '../icons/tripin_icon.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

enum BadgeTone { accent, warning, success, neutral, ink }

class TBadge extends StatelessWidget {
  const TBadge(this.label, {super.key, this.tone = BadgeTone.neutral, this.icon});

  final String label;
  final BadgeTone tone;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final (Color bg, Color fg) = switch (tone) {
      BadgeTone.accent => (c.accentSoft, c.accentText),
      BadgeTone.warning => (c.warningSoft, c.warning),
      BadgeTone.success => (c.successSoft, c.success),
      BadgeTone.neutral => (c.surface, c.text2),
      BadgeTone.ink => (c.ink, c.onInk),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[TripinIcon(icon!, size: 12, color: fg), const SizedBox(width: 4)],
            Text(label, style: t.micro.copyWith(color: fg), maxLines: 1),
          ],
        ),
      ),
    );
  }
}
