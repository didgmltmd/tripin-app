// 몰입 보기 레일(명세 §7 V1): 원 48(scrim 바탕, 흰 아이콘 24) + 4 + 글자 micro 흰(16), 칸 사이 12, 오른쪽 12,
// 레일 아래 끝 y = 화면 − 아래 안전 영역 − 200(844 → 610) 고정. 글자 배율 1.4 넘으면 글자를 숨긴다(아이콘 + 접근 이름 유지).
// 흐린 칸(좌표 없음·원본 없음)도 누를 수 있다 — 맥락이 토스트·warning을 낸다.
import 'package:flutter/widgets.dart';

import '../../ui/icons/tripin_icon.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/pressable.dart';
import 'viewer_context.dart';

/// 레일 아래 끝이 화면 아래 끝에서 떨어진 거리(아래 안전 영역 + 200)
double railBottomInset(BuildContext context) => MediaQuery.paddingOf(context).bottom + 200;

class ViewerRail extends StatelessWidget {
  const ViewerRail({super.key, required this.actions});
  final List<RailAction> actions;

  @override
  Widget build(BuildContext context) {
    final showLabels = MediaQuery.textScalerOf(context).scale(10) <= 14.0 + 1e-6;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(height: T.s3),
          _RailCell(a: actions[i], showLabel: showLabels),
        ],
      ],
    );
  }
}

class _RailCell extends StatelessWidget {
  const _RailCell({required this.a, required this.showLabel});
  final RailAction a;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fg = a.dimmed ? c.onViewer2 : c.onScrim;
    final circle = Container(
      key: a.key,
      width: T.rail,
      height: T.rail,
      decoration: BoxDecoration(color: c.scrim, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Opacity(opacity: a.dimmed ? 0.45 : 1, child: TripinIcon(a.icon, size: 24, color: c.onScrim)),
    );
    final label = a.labelOverride ??
        Text(a.label, style: t.micro.copyWith(color: fg, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.clip);
    return Pressable(
      onTap: a.onTap,
      semanticsLabel: a.semanticsLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: 56,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              circle,
              if (showLabel) ...[
                const SizedBox(height: T.s1),
                SizedBox(height: 16, child: Center(child: DefaultTextStyle.merge(style: TextStyle(color: fg), child: label))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
