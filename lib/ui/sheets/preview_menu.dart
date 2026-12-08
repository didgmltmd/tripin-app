// PreviewMenu(명세 §5.4 · M1): 꾹 누른 카드가 화면 가운데 위로 떠오름(240×427, 화면에 안 들어가면 비율을 지키며 줄임, 최소 폭 180)
// + 그 아래 8에 PillMenu 같은 목록. 뒤는 backdrop.
// - 닫기: 바깥 누름(카드는 원래 칸으로 돌아감) · 줄 고름 · 카드 누름(= onPreviewTap — 그 카드를 몰입 보기로) · 뒤로.
// - 들어 올림 햅틱(medium, SM4)은 꾹을 인식한 쪽(부른 화면)이 낸다. 메뉴 자체는 햅틱 없음.
// - 열림: 카드가 from에서 떠오름(350ms Ease.out), 목록은 120ms 뒤 페이드. 닫힘은 거꾸로 250ms. 움직임 줄이기: 150ms 페이드.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pill_menu.dart';

/// 떠오른 카드 자리 계산(시험·화면이 같이 씀)
({Rect card, Rect list}) previewMenuLayout(MediaQueryData mq, double listHeight) {
  final top = mq.padding.top + T.s3;
  final bottom = mq.size.height - mq.padding.bottom - T.pillGap;
  final avail = bottom - top;
  final ratio = T.reelPreview.height / T.reelPreview.width;
  var w = T.reelPreview.width;
  var h = T.reelPreview.height;
  final room = avail - T.s2 - listHeight;
  if (h > room) {
    h = math.max(room, 180 * ratio);
    w = h / ratio;
  }
  w = math.max(w, 180);
  h = w * ratio;
  final total = h + T.s2 + listHeight;
  final y0 = top + math.max(0, (avail - total) / 2);
  final card = Rect.fromLTWH((mq.size.width - w) / 2, y0, w, h);
  final list = Rect.fromLTWH(16, card.bottom + T.s2, mq.size.width - 32, listHeight);
  return (card: card, list: list);
}

/// 꾹 누른 카드의 미리보기 메뉴(루트 Navigator). preview = 떠오를 카드 그림(240×427 상자를 채움).
Future<void> showPreviewMenu(
  BuildContext context, {
  required Widget preview,
  required Rect from,
  required List<MenuEntry> entries,
  VoidCallback? onPreviewTap,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  return nav.push<void>(_PreviewRoute(preview: preview, from: from, entries: entries, onPreviewTap: onPreviewTap, backdrop: c.backdrop));
}

class _PreviewRoute extends PopupRoute<void> {
  _PreviewRoute({required this.preview, required this.from, required this.entries, required this.onPreviewTap, required this.backdrop});

  final Widget preview;
  final Rect from;
  final List<MenuEntry> entries;
  final VoidCallback? onPreviewTap;
  final Color backdrop;

  bool get _reduce {
    final c = navigator?.context;
    if (c == null || !c.mounted) return false;
    return MediaQuery.maybeDisableAnimationsOf(c) ?? false;
  }

  @override
  Color? get barrierColor => backdrop;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '닫기';

  @override
  Duration get transitionDuration => _reduce ? Dur.fast : Dur.pop;

  @override
  Duration get reverseTransitionDuration => _reduce ? Dur.fast : Dur.base;

  void _pick(MenuAction a) {
    if (isActive) navigator?.pop();
    a.onTap();
  }

  void _tapCard() {
    if (isActive) navigator?.pop();
    onPreviewTap?.call();
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final mq = MediaQuery.of(context);
    final layout = previewMenuLayout(mq, menuHeightOf(entries));
    final reduce = _reduce;
    final lift = CurvedAnimation(parent: animation, curve: Ease.out);
    final listIn = CurvedAnimation(parent: animation, curve: const Interval(120 / 350, 1, curve: Ease.out));
    return DefaultTextStyle(
      style: TripinText.of(context).body1.copyWith(color: TripinColors.of(context).text1),
      child: Stack(
      children: [
        AnimatedBuilder(
          animation: lift,
          child: GestureDetector(
            onTap: _tapCard,
            child: Semantics(button: true, label: '열기', child: ClipRRect(borderRadius: BorderRadius.circular(T.rReel), child: preview)),
          ),
          builder: (context, child) {
            final r = reduce ? layout.card : Rect.lerp(from, layout.card, lift.value)!;
            return Positioned.fromRect(
              rect: r,
              child: reduce ? FadeTransition(opacity: animation, child: child) : child!,
            );
          },
        ),
        Positioned.fromRect(
          rect: layout.list,
          child: FadeTransition(
            opacity: reduce ? animation : listIn,
            child: Align(
              alignment: Alignment.topCenter,
              child: MenuList(entries: entries, onPicked: _pick),
            ),
          ),
        ),
      ],
    ),
    );
  }
}
