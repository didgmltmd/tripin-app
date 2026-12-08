// 바닥 고정 행동 줄(명세 §6.1 CtaBar). 위 1pt line, 안쪽 위 12 · 옆 20 · 아래 12 + 아래 안전 영역(떠 있는 시트 안에서는 더하지 않음),
// 바탕 bg(불투명). 버튼 둘이면 가로 같은 폭(사이 8). after = 버튼 아래 글자 버튼 한 줄(높이 44 — 예 F4 '나중에 할게요').
// 키보드가 오면 키보드 위로(부른 쪽 Scaffold가 resizeToAvoidBottomInset이면 자연히, 아니면 viewInsets를 더함).
// 입력 화면·시트의 제출 줄이라 TextFieldTapRegion — 눌러도 '바깥 누름'으로 키보드가 닫히지 않는다(platform/keyboard.dart).
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';

/// 떠 있는 시트 안인지 알리는 표시(시트가 감싼다 — CtaBar가 아래 안전 영역을 더하지 않게)
class InFloatingSheet extends InheritedWidget {
  const InFloatingSheet({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InFloatingSheet>() != null;

  @override
  bool updateShouldNotify(InFloatingSheet oldWidget) => false;
}

class CtaBar extends StatelessWidget {
  const CtaBar({super.key, required this.children, this.topLine = true, this.after, this.avoidKeyboard = false});

  final List<Widget> children;
  final bool topLine;
  final Widget? after;

  /// 바깥이 키보드를 피해 주지 않을 때 직접 viewInsets.bottom만큼 올림
  final bool avoidKeyboard;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final mq = MediaQuery.of(context);
    final inSheet = InFloatingSheet.of(context);
    final kb = avoidKeyboard ? mq.viewInsets.bottom : 0.0;
    final safe = inSheet || kb > 0 ? 0.0 : mq.padding.bottom;
    final row = children.length == 1
        ? children.first
        : Row(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(width: T.s2),
                Expanded(child: children[i]),
              ],
            ],
          );
    // 바닥 행동 줄은 입력의 일부(TextFieldTapRegion): [시작하기]·[저장]을 눌러도 키보드가 먼저 내려가지 않는다(platform/keyboard.dart).
    // 성공하면 라우트가 바뀌며 닫히고, 실패하면 키보드가 그대로 남아 바로 고칠 수 있다.
    return TextFieldTapRegion(
      child: Container(
        decoration: BoxDecoration(
          // 떠 있는 시트 안에서는 시트 면과 같은 색(raised) — 바닥 줄만 다른 색 띠로 보이지 않게
          color: inSheet ? c.raised : c.bg,
          border: topLine ? Border(top: BorderSide(color: c.line)) : null,
        ),
        padding: EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s3 + safe + kb),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row,
            if (after != null) SizedBox(height: T.tap, child: Center(child: after)),
          ],
        ),
      ),
    );
  }
}
