// 설정 화면 부품: 묶음 카드 · 줄 · 켬/끔 스위치 · 묶음 아래 안내 글.
// - 카드: 옆 20(화면 여백) · raised · 반경 20 · 라이트 shadow1 / 다크 1pt 테(앱 메뉴 판 MenuList와 같은 재질, 떠 있지 않아 그림자만 얕게).
// - 줄: 최소 52(글자 배율 1에서는 늘 52 — 출렁이지 않음), 옆 20, 아이콘 22, 사이 12, 이름 body2 text1, 오른쪽 값 body2 text2 + 꺾쇠·바깥 링크 20 text3.
//   준비 중 줄(SoonRow)·메뉴 줄(MenuRow)과 같은 높이·여백이라 한 카드에 섞여도 줄이 맞는다. 누름 0.98(Pressable).
// - 스위치: 51×31, 켬 accent · 끔 lineStrong, 흰 손잡이 27. 줄 어디를 눌러도 바뀌고 selection 햅틱 1번(값을 고름). 움직임 줄이기면 즉시.
import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/pressable.dart';

/// 설정 줄 최소 높이(SoonRow·MenuRow와 같음)
const double kSettingsRowH = 52;

/// 줄 오른쪽 표시: 없음(값만·시트가 뜨는 동작) · 꺾쇠(화면 안 이동) · 바깥 링크(앱 밖·브라우저로 나감)
enum SettingsTrailing { none, chevron, external }

/// 묶음 카드(옆 20)
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: DecoratedBox(
        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rXl), boxShadow: c.shadow1, border: c.outline),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(T.rXl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}

/// 묶음 아래 안내 글(caption text2, 줄 글자와 같은 x)
class SettingsNote extends StatelessWidget {
  const SettingsNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(T.gutter * 2, T.s2, T.gutter * 2, 0),
      child: Text(TripinText.keepAll(text), style: t.caption.copyWith(color: c.text2)),
    );
  }
}

/// 설정 줄 하나
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.leading,
    required this.label,
    this.value,
    this.trailing = SettingsTrailing.none,
    this.trailingWidget,
    this.onTap,
    this.danger = false,
    this.semanticsLabel,
  });

  /// 아이콘 22(TripinIcon 또는 공급자 마크)
  final Widget leading;
  final String label;

  /// 오른쪽 값(버전·켜짐/꺼짐·연결됨·@계정)
  final String? value;
  final SettingsTrailing trailing;

  /// 오른쪽 끝 부품(스위치 — 있으면 trailing 아이콘 대신)
  final Widget? trailingWidget;
  final VoidCallback? onTap;
  final bool danger;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final v = value;
    final icon = switch (trailing) {
      SettingsTrailing.none => null,
      SettingsTrailing.chevron => TI.chevronRight,
      SettingsTrailing.external => TI.externalIcon,
    };
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kSettingsRowH),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s1),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              IconTheme(data: IconThemeData(color: danger ? c.danger : c.text1, size: 22), child: leading),
              const SizedBox(width: T.s3),
              Expanded(
                child: Text(label, style: t.body2.copyWith(color: danger ? c.danger : c.text1), maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              if (v != null) ...[
                const SizedBox(width: T.s2),
                ConstrainedBox(
                  // 값은 줄 폭의 절반까지(이름이 밀려 사라지지 않게)
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
                  child: Text(v, style: TripinText.tabular(t.body2.copyWith(color: c.text2)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
              if (trailingWidget != null) ...[const SizedBox(width: T.s3), trailingWidget!]
              else if (icon != null) ...[const SizedBox(width: T.s1), TripinIcon(icon, size: 20, color: c.text3)],
            ],
          ),
        ),
      ),
    );
    final label2 = semanticsLabel ?? [label, ?v].join(', ');
    if (onTap == null) {
      return Semantics(container: true, label: label2, excludeSemantics: true, child: row);
    }
    return Pressable(onTap: onTap, scale: 0.98, semanticsLabel: label2, child: ExcludeSemantics(child: row));
  }
}

/// 설정 줄 아이콘(22). 위험 줄이면 IconTheme 색(danger)을 따른다.
class RowIcon extends StatelessWidget {
  const RowIcon(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => TripinIcon(name, size: 22, color: IconTheme.of(context).color);
}

/// 켬/끔 줄: 줄 어디를 눌러도 바뀜(selection 햅틱 1번). 접근성: 켬/끔 상태를 가진 스위치.
class SettingsToggleRow extends StatelessWidget {
  const SettingsToggleRow({super.key, required this.leading, required this.label, required this.value, required this.onChanged});
  final Widget leading;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    void flip() {
      Haptics.selection();
      onChanged(!value);
    }

    return Semantics(
      container: true,
      toggled: value,
      label: label,
      onTap: flip,
      excludeSemantics: true,
      child: Pressable(
        onTap: flip,
        scale: 0.98,
        button: false,
        child: SettingsRow(leading: leading, label: label, trailingWidget: SettingsSwitch(value: value)),
      ),
    );
  }
}

/// 스위치 그림(누름은 줄이 받음): 51×31, 손잡이 27, 켬 accent · 끔 lineStrong. 150ms Ease.out(움직임 줄이기면 즉시).
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({super.key, required this.value});
  final bool value;

  static const Size size = Size(51, 31);
  static const double _knob = 27;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final d = reduceMotion(context) ? Duration.zero : Dur.fast;
    return SizedBox.fromSize(
      size: size,
      child: AnimatedContainer(
        duration: d,
        curve: Ease.out,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: value ? c.accent : c.lineStrong, borderRadius: BorderRadius.circular(T.rFull)),
        child: AnimatedAlign(
          duration: d,
          curve: Ease.out,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: _knob,
            height: _knob,
            decoration: BoxDecoration(color: c.onScrim, shape: BoxShape.circle, boxShadow: c.shadow1),
          ),
        ),
      ),
    );
  }
}
