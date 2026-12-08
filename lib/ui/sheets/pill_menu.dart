// PillMenu(명세 §5.4 · G5): ⋯ 메뉴 = 알약 바로 위(아래 끝 = 알약 위 − 8)에 폭 358(화면 − 32) 흰 목록, 줄 52, 반경 20.
// - 뒤는 backdrop이되 알약 사각만 구멍(알약은 보인 채, 누르면 메뉴만 닫힘). 알약이 없는 화면에서는 아래 끝 = 아래 안전 영역 + 8.
// - 높이 = 줄 수 × 52(+ 머리 56). 닫기: 바깥 누름 · 줄 고름 · 아래로 쓸기 · 뒤로.
// - 열림: 아래 8에서 올라오며 페이드(250ms Ease.out), 닫힘 150ms 페이드. 햅틱 없음(§8.4 — 메뉴 열기).
// MenuEntry는 PillMenu·PreviewMenu·ViewerContext.menu가 같은 꼴을 쓴다.
import 'package:flutter/widgets.dart';

import '../../app/shell.dart' show ChromeController;
import '../../copy/soon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/rows.dart';

/// 메뉴 한 줄
sealed class MenuEntry {
  const MenuEntry();
}

/// 누르면 메뉴가 닫히고 onTap
class MenuAction extends MenuEntry {
  const MenuAction(this.icon, this.label, this.onTap, {this.danger = false});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// 준비 중 줄(누를 수 없음). soonShown(id)가 false(준비 중 숨김 빌드)면 줄째 빠진다 — 메뉴를 만드는 쪽이 감싸지 않는다.
class MenuSoon extends MenuEntry implements MaybeShown {
  const MenuSoon(this.id);
  final SoonId id;

  @override
  bool get shown => soonShown(id);
}

/// 묶음 머리(56)
class MenuHeader extends MenuEntry {
  const MenuHeader(this.title);
  final String title;
}

/// 메뉴 줄 높이
const double kMenuRowH = 52;
const double kMenuHeaderH = 56;

/// 실제로 그리는 줄: 숨은 준비 중 줄을 빼고, 그 때문에 아래 줄이 하나도 남지 않은 머리(다음 머리나 끝까지)도 뺀다.
/// (처음부터 아래 줄이 없는 머리는 부른 쪽이 정한 모양이라 그대로 둔다.)
/// MenuList·menuHeightOf가 같은 목록을 쓴다(높이 계산과 그림이 어긋나지 않게).
List<MenuEntry> shownMenuEntries(List<MenuEntry> entries) {
  final out = <MenuEntry>[];
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    if (e is MenuHeader) {
      final end = entries.indexWhere((x) => x is MenuHeader, i + 1);
      final group = entries.sublist(i + 1, end < 0 ? entries.length : end);
      if (group.isNotEmpty && !anyShown(group)) continue;
    } else if (e is MaybeShown && !(e as MaybeShown).shown) {
      continue;
    }
    out.add(e);
  }
  return out;
}

double menuHeightOf(List<MenuEntry> entries, {bool header = false}) {
  var h = header ? kMenuHeaderH : 0.0;
  for (final e in shownMenuEntries(entries)) {
    h += e is MenuHeader ? kMenuHeaderH : kMenuRowH;
  }
  return h;
}

/// 메뉴 목록(흰 판, 반경 20). PillMenu·PreviewMenu가 씀.
class MenuList extends StatelessWidget {
  const MenuList({super.key, required this.entries, this.header, required this.onPicked});

  final List<MenuEntry> entries;
  final Widget? header;

  /// 줄을 골랐을 때(메뉴를 닫은 뒤 그 일을 한다)
  final void Function(MenuAction a) onPicked;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rXl), boxShadow: c.shadow2, border: c.outline),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(T.rXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) SizedBox(height: kMenuHeaderH, child: header),
            for (final e in shownMenuEntries(entries))
              switch (e) {
                MenuAction() => MenuRow(e.icon, e.label, danger: e.danger, onTap: () => onPicked(e)),
                MenuSoon() => SoonRow(e.id),
                MenuHeader() => SizedBox(
                    height: kMenuHeaderH,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Semantics(
                          header: true,
                          child: Text(e.title, style: t.body2Strong.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  ),
              },
          ],
        ),
      ),
    );
  }
}

/// ⋯ 메뉴를 연다(루트 Navigator). 고른 MenuAction의 onTap은 메뉴가 닫힌 뒤 불린다.
/// 그릴 줄이 하나도 없으면(모두 숨은 준비 중 줄) 열지 않는다.
Future<void> showPillMenu(BuildContext context, {required List<MenuEntry> entries, Widget? header}) {
  if (header == null && shownMenuEntries(entries).isEmpty) return Future.value();
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  return nav.push<void>(_PillMenuRoute(entries: entries, header: header, backdrop: c.backdrop));
}

class _PillMenuRoute extends PopupRoute<void> {
  _PillMenuRoute({required this.entries, required this.header, required this.backdrop});

  final List<MenuEntry> entries;
  final Widget? header;
  final Color backdrop;

  /// 열 때 알약이 보였는지 → 구멍·자리
  final bool pill = ChromeController.instance.pillVisible;

  bool get _reduce {
    final c = navigator?.context;
    if (c == null || !c.mounted) return false;
    return MediaQuery.maybeDisableAnimationsOf(c) ?? false;
  }

  @override
  Color? get barrierColor => null; // 직접 칠함(알약 구멍)

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '닫기';

  @override
  Duration get transitionDuration => _reduce ? Dur.fast : Dur.base;

  @override
  Duration get reverseTransitionDuration => Dur.fast;

  void _pick(MenuAction a) {
    if (isActive) navigator?.pop();
    a.onTap();
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final mq = MediaQuery.of(context);
    final pillRect = T.pillRect(context);
    final bottom = pill ? mq.size.height - (pillRect.top - T.pillGap) : mq.padding.bottom + T.pillGap;
    final fade = CurvedAnimation(parent: animation, curve: Ease.out);
    final c = TripinColors.of(context);
    return DefaultTextStyle(
      style: TripinText.of(context).body1.copyWith(color: c.text1),
      child: Stack(
      children: [
        // 바탕(알약 사각만 구멍) — 누르면 닫힘
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => navigator?.pop(),
            child: FadeTransition(
              opacity: fade,
              child: CustomPaint(painter: _HolePainter(color: backdrop, hole: pill ? pillRect : null)),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: bottom,
          child: GestureDetector(
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) > 200) navigator?.pop();
            },
            child: AnimatedBuilder(
              animation: fade,
              builder: (context, child) => Opacity(
                opacity: fade.value.clamp(0.0, 1.0),
                child: Transform.translate(offset: Offset(0, _reduce ? 0 : Move.y * (1 - fade.value)), child: child),
              ),
              child: MenuList(entries: entries, header: header, onPicked: _pick),
            ),
          ),
        ),
      ],
    ),
    );
  }
}

/// 바탕을 칠하되 hole(둥근 알약 사각)만 비운다
class _HolePainter extends CustomPainter {
  _HolePainter({required this.color, this.hole});
  final Color color;
  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()..addRect(Offset.zero & size);
    final h = hole;
    if (h != null) {
      p
        ..addRRect(RRect.fromRectAndRadius(h, const Radius.circular(T.rPill)))
        ..fillType = PathFillType.evenOdd;
    }
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.color != color || old.hole != hole;
}
