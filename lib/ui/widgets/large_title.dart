// 탭 루트 머리(명세 §6.1 LargeTitleScaffold, §6.1-a 배치). 390 기준, y는 위 안전 영역 아래부터:
//  머리 줄 0~52(leading 왼쪽 — 장소 탭 Segmented, trailing 오른쪽 — 내 아바타 36) · 큰 제목 52~92(hero) · 보조 줄 96~114(caption text2)
//  · 고정 줄 122~174(pinned — 칩 줄, 위로 스크롤하면 머리 줄 아래에 붙음) · 본문 174~.
// 스크롤 0 → 40: 큰 제목·보조 줄이 위로 밀려 사라지고 머리 줄 가운데 작은 제목(body1 700)이 150ms 페이드 인 + 머리 줄 아래 1pt line.
// 머리 줄·고정 줄은 언제나 불투명 bg. 오프라인이면 머리 줄 아래 띠 36이 붙고 그 아래 모두 36 내려감.
// 바깥 틀은 Scaffold(primary: true) + 주 스크롤 PrimaryScrollController → 상태 표시줄 누름 = 맨 위로(Flutter 기본 동작).
// 당겨서 새로 고침은 PinRefresh(onRefresh가 있을 때). 스크롤 끝 패딩 = T.contentBottom(알약 높이 고정이라 변하지 않음).
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'offline_band.dart';
import 'pin_refresh.dart';

class LargeTitleScaffold extends StatefulWidget {
  const LargeTitleScaffold({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.subtitle,
    this.pinned,
    required this.slivers,
    this.onRefresh,
    this.controller,
    this.smallTitle,
    this.pinnedHeight = 52,
  });

  /// 큰 제목(Text면 hero로 그리고, 같은 글자를 작은 제목으로 씀)
  final Widget title;
  final Widget? leading;
  final Widget? trailing;
  final Widget? subtitle;

  /// 고정 줄(칩 줄 52)
  final Widget? pinned;
  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;

  /// 작은 제목(없으면 title이 Text일 때 그 글자)
  final Widget? smallTitle;
  final double pinnedHeight;

  /// 머리 줄 높이
  static const double headerHeight = 52;

  @override
  State<LargeTitleScaffold> createState() => _LargeTitleScaffoldState();
}

class _LargeTitleScaffoldState extends State<LargeTitleScaffold> {
  bool _collapsed = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final c = n.metrics.pixels > 40;
    if (c != _collapsed) setState(() => _collapsed = c);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final inset = OfflineBand.inset(context);
    final titleW = widget.title;
    final small = widget.smallTitle ??
        (titleW is Text && titleW.data != null
            ? Text(titleW.data!, style: t.body1.copyWith(fontWeight: FontWeight.w700, color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)
            : null);
    final scroll = CustomScrollView(
      primary: widget.controller == null,
      controller: widget.controller,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 40,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      header: true,
                      child: DefaultTextStyle(
                        style: t.hero.copyWith(color: c.text1),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: titleW,
                      ),
                    ),
                  ),
                ),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 18),
                    child: DefaultTextStyle(style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis, child: widget.subtitle!),
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        if (widget.pinned != null)
          SliverPersistentHeader(pinned: true, delegate: _Pinned(widget.pinned!, widget.pinnedHeight, c.bg)),
        ...widget.slivers,
        SliverToBoxAdapter(child: SizedBox(height: T.contentBottom(context))),
      ],
    );
    final refresh = widget.onRefresh;
    final body = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: refresh == null ? scroll : PinRefresh(onRefresh: refresh, child: scroll),
    );
    final scaffold = Scaffold(
      primary: true,
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned(left: 0, right: 0, bottom: 0, top: top + LargeTitleScaffold.headerHeight + inset, child: body),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: top + LargeTitleScaffold.headerHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.bg,
                border: Border(bottom: BorderSide(color: _collapsed ? c.line : c.bg.withValues(alpha: 0))),
              ),
              child: Padding(
                padding: EdgeInsets.only(top: top, left: T.gutter - 4, right: T.gutter - 4),
                child: NavigationToolbar(
                  leading: widget.leading,
                  trailing: widget.trailing,
                  middle: small == null
                      ? null
                      : AnimatedOpacity(opacity: _collapsed ? 1 : 0, duration: const Duration(milliseconds: 150), child: ExcludeSemantics(child: small)),
                  centerMiddle: true,
                ),
              ),
            ),
          ),
          Positioned(left: 0, right: 0, top: top + LargeTitleScaffold.headerHeight, child: const OfflineBand()),
        ],
      ),
    );
    final ctl = widget.controller;
    return ctl == null ? scaffold : PrimaryScrollController(controller: ctl, child: scaffold);
  }
}

class _Pinned extends SliverPersistentHeaderDelegate {
  _Pinned(this.child, this.height, this.bg);
  final Widget child;
  final double height;
  final Color bg;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => ColoredBox(color: bg, child: child);

  @override
  bool shouldRebuild(_Pinned old) => old.child != child || old.height != height || old.bg != bg;
}
