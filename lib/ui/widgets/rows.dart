// 행(명세 §6.1 ListRow·InfoRow·MenuRow·SoonRow·SectionHeader)과 일본어 글자(§3.3 JaText).
// RowGroup = 소제목 + 줄 묶음 — 안의 준비 중 줄이 모두 숨으면 소제목까지 빠진다(MaybeShown).
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart' show AppleLogoPainter;

import '../../copy/soon.dart';
import '../icons/tripin_icon.dart';
import '../theme/brand_colors.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pressable.dart';

/// 일본어가 섞일 수 있는 글자(현지 이름·도시 한자·캡션 원문) — Hiragino/Noto CJK JP로 그린다(§3.3).
class JaText extends StatelessWidget {
  const JaText(this.text, {super.key, this.style, this.maxLines, this.overflow = TextOverflow.ellipsis, this.textAlign});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    return Text(text, style: TripinText.ja(base), maxLines: maxLines, overflow: overflow, textAlign: textAlign);
  }
}

/// 목록 행: 옆 20, leading 뒤 12, 제목 body1(2줄), 메타 caption text2(1줄). 누름 0.98.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    this.leading,
    required this.title,
    this.meta,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.minHeight = 64,
    this.ugcTitle = false,
    this.semanticsLabel,
  });

  final Widget? leading;
  final String title;
  final String? meta;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double minHeight;

  /// 사용자 원문 제목(일본어 글자 모양)
  final bool ugcTitle;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final titleStyle = t.body1.copyWith(color: c.text1);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s2),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: T.s3)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ugcTitle
                      ? JaText(title, style: titleStyle, maxLines: 2)
                      : Text(title, style: titleStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (meta != null)
                    Text(meta!, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: T.s3), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null && onLongPress == null) return row;
    return Pressable(onTap: onTap, onLongPress: onLongPress, scale: 0.98, semanticsLabel: semanticsLabel, child: row);
  }
}

/// 정보 행: 최소 44, 아이콘 20 text3, 사이 12
class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.text, {super.key});
  final String icon;
  final Widget text;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: T.tap),
      child: Row(
        children: [
          TripinIcon(icon, size: 20, color: c.text3),
          const SizedBox(width: T.s3),
          Expanded(child: DefaultTextStyle.merge(style: t.body2.copyWith(color: c.text1), child: text)),
        ],
      ),
    );
  }
}

/// 메뉴 행: 52, 아이콘 22, 글자 body2. danger면 글자·아이콘 danger.
class MenuRow extends StatelessWidget {
  const MenuRow(this.icon, this.label, {super.key, this.onTap, this.danger = false});
  final String icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fg = danger ? c.danger : c.text1;
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      semanticsLabel: label,
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: Row(
            children: [
              TripinIcon(icon, size: 22, color: danger ? c.danger : c.text1),
              const SizedBox(width: T.s3),
              Expanded(child: ExcludeSemantics(child: Text(label, style: t.body2.copyWith(color: fg), maxLines: 1))),
            ],
          ),
        ),
      ),
    );
  }
}

/// 스스로 숨을 수 있는 줄(준비 중 줄). 묶음(RowGroup·설정 묶음·메뉴 머리)이 이것으로 '안의 줄이 모두 숨음'을 안다.
abstract interface class MaybeShown {
  /// 지금 그려지는지
  bool get shown;
}

/// 줄 목록 중 하나라도 그려지는지(숨을 수 없는 줄은 늘 그려짐)
bool anyShown(Iterable<Object> rows) => rows.any((r) => r is! MaybeShown || r.shown);

/// 소제목 + 줄 묶음. 안의 줄이 모두 숨으면(준비 중 숨김 빌드) 소제목·묶음 여백까지 자리째 빠진다.
/// 줄 하나만 숨으면 그 줄만 빠진다(SoonRow가 스스로).
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, this.header, required this.children, this.padding = EdgeInsets.zero});

  /// 소제목(묶음이 보일 때만)
  final Widget? header;
  final List<Widget> children;

  /// 묶음 바깥 여백(묶음이 보일 때만)
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (children.isNotEmpty && !anyShown(children)) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [?header, ...children],
      ),
    );
  }
}

/// 준비 중 줄: 52, 아이콘 22 text3, 글자 body2 text2, 오른쪽 micro '준비 중'. 누를 수 없음(반응·햅틱 0).
/// soonShown(id)가 false(준비 중 숨김 빌드)면 자리째 그리지 않는다 — 부른 쪽이 감싸지 않는다.
class SoonRow extends StatelessWidget implements MaybeShown {
  const SoonRow(this.id, {super.key});
  final SoonId id;

  @override
  bool get shown => soonShown(id);

  @override
  Widget build(BuildContext context) {
    if (!shown) return const SizedBox.shrink();
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final item = kSoon[id]!;
    final icon = item.icon;
    return Semantics(
      label: '${item.label}, $kSoonTag',
      excludeSemantics: true,
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: Row(
            children: [
              if (icon == 'kakao' || icon == 'google')
                ProviderMark(icon, size: 22, color: c.text3.withValues(alpha: 0.6))
              else
                TripinIcon(icon, size: 22, color: c.text3),
              const SizedBox(width: T.s3),
              Expanded(child: Text(item.label, style: t.body2.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(kSoonTag, style: t.micro.copyWith(color: c.text2)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 묶음 머리: 44, 제목 body2Strong text1, note caption text2 오른쪽
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.note, this.trailing});
  final String title;
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: t.body2Strong.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (note != null) Text(note!, style: t.caption.copyWith(color: c.text2)),
            if (trailing != null) ...[const SizedBox(width: T.s2), trailing!],
          ],
        ),
      ),
    );
  }
}

// ---------- 공급자 마크(웹 ui/provider-marks.tsx — 준비 중 줄에서는 회색 한 색) ----------

const _kakaoD =
    'M12 3.2C6.6 3.2 2.2 6.66 2.2 10.93c0 2.76 1.83 5.18 4.6 6.55-.2.7-.73 2.6-.84 3-.13.5.18.5.39.36.16-.1 '
    '2.56-1.74 3.6-2.45.66.1 1.34.15 2.05.15 5.4 0 9.8-3.46 9.8-7.71S17.4 3.2 12 3.2Z';
const _googleD = [
  'M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z',
  'M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z',
  'M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z',
  'M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z',
];

class ProviderMark extends StatelessWidget {
  const ProviderMark(this.name, {super.key, this.size = 20, required this.color, this.brand = false});

  /// 'kakao' · 'google' · 'apple'
  final String name;
  final double size;
  final Color color;

  /// Google 'G'를 네 색 그대로(로그인 버튼·설정 연결 줄). false면 한 색(준비 중 줄).
  final bool brand;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(dimension: size, child: CustomPaint(painter: _MarkPainter(name, color, brand))),
      );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.name, this.color, this.brand);
  final String name;
  final Color color;
  final bool brand;

  static final _kakao = parseSvgPathData(_kakaoD);
  static final _google = [for (final d in _googleD) parseSvgPathData(d)];

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    if (name == 'kakao') {
      canvas.scale(size.width / 24);
      canvas.drawPath(_kakao, p);
    } else if (name == 'apple') {
      // Apple 로고(SDK 패키지의 그리기 — 상자 안 폭을 조금 줄여 글자 높이와 맞춤)
      final w = size.width * 0.82;
      canvas.translate((size.width - w) / 2, 0);
      AppleLogoPainter(color: color).paint(canvas, Size(w, size.height));
    } else {
      canvas.scale(size.width / 48);
      for (final (i, g) in _google.indexed) {
        canvas.drawPath(g, brand ? (Paint()..color = BrandColors.googleMark[i]) : p);
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.name != name || old.color != color || old.brand != brand;
}
