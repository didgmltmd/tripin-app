// 위 바(명세 §6.1 TopBar): 56 + 위 안전 영역, 바탕 bg(backgroundOpacity 0~1 — 1이면 불투명), 제목 body1 700 가운데.
// 왼쪽 ←(뒤로) 또는 ×(닫기). 바 아래에 OfflineBand를 바 상자 밖으로 붙여 그린다(그래서 화면은 TopBar를 Stack의 맨 위 자식으로 둔다).
// 스크롤 연동(바탕 비침)은 부른 쪽이 backgroundOpacity로.
import 'package:flutter/widgets.dart';

import '../icons/tripin_icon.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'icon_btn.dart';
import 'offline_band.dart';

enum TopLeading { back, close, none }

class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    this.leading = TopLeading.back,
    this.title,
    this.showTitle = true,
    this.actions = const [],
    this.backgroundOpacity = 1,
    this.onLeading,
    this.band = true,
  });

  final TopLeading leading;
  final String? title;
  final bool showTitle;
  final List<Widget> actions;
  final double backgroundOpacity;

  /// 기본: Navigator.maybePop
  final VoidCallback? onLeading;

  /// 바 아래 오프라인 띠
  final bool band;

  /// 바 높이(위 안전 영역 포함)
  static double heightOf(BuildContext context) => MediaQuery.paddingOf(context).top + T.topBar;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final lead = switch (leading) {
      TopLeading.back => TIconButton(TI.back, label: '뒤로', onPressed: onLeading ?? () => Navigator.maybePop(context)),
      TopLeading.close => TIconButton(TI.close, label: '닫기', onPressed: onLeading ?? () => Navigator.maybePop(context)),
      TopLeading.none => const SizedBox(width: T.tap),
    };
    final bar = Container(
      height: top + T.topBar,
      padding: EdgeInsets.only(top: top, left: 6, right: 6),
      color: c.bg.withValues(alpha: backgroundOpacity.clamp(0.0, 1.0)),
      child: NavigationToolbar(
        leading: lead,
        middle: title == null
            ? null
            : AnimatedOpacity(
                opacity: showTitle ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: Semantics(
                  header: true,
                  child: Text(title!, style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
        trailing: actions.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: actions),
        middleSpacing: 8,
      ),
    );
    if (!band) return bar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        bar,
        Positioned(left: 0, right: 0, top: top + T.topBar, child: const OfflineBand()),
      ],
    );
  }
}
