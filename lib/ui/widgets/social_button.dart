// 소셜 로그인 버튼(로그인 시트·로그아웃 막아 세우기). 높이 = TButton L(56), 모양 = 알약 — 앱 버튼과 같은 줄에 서도 어긋나지 않게.
// - Apple(휴먼 인터페이스 지침): 라이트 = 검정 바탕·흰 로고·흰 글자, 다크 = 흰 바탕·검정 로고·검정 글자. 글자는 '…로 계속하기'(허용된 제목 꼴).
// - Google(브랜드 지침): 라이트 = 흰 바탕·#747775 1px 테두리·#1F1F1F 글자, 다크 = #131314 바탕·#8E918F 테두리·#E3E3E3 글자, 'G'는 네 색.
// - 누를 때 햅틱 없음(결과 — 성공 success·실패 error — 에서만, §8.4). 기다림(loading): 글자 자리를 지킨 채 점 세 개(폭·높이가 바뀌지 않음). 꺼짐: 바탕·글자 투명도 .4(TButton과 같은 규칙).
import 'package:flutter/widgets.dart';

import '../theme/brand_colors.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'pressable.dart';
import 'rows.dart' show ProviderMark;
import 'skeleton.dart' show WaitDots;

class SocialButton extends StatelessWidget {
  const SocialButton(this.provider, {super.key, required this.label, this.onPressed, this.loading = false});

  /// 'apple' | 'google'
  final String provider;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final apple = provider == 'apple';
    final (Color bg, Color fg, Color? stroke) = apple
        ? (c.isDark ? (BrandColors.appleWhite, BrandColors.appleBlack, null) : (BrandColors.appleBlack, BrandColors.appleWhite, null))
        : (c.isDark
            ? (BrandColors.googleDarkFill, BrandColors.googleDarkText, BrandColors.googleDarkStroke)
            : (BrandColors.googleLightFill, BrandColors.googleLightText, BrandColors.googleLightStroke));
    final enabled = onPressed != null && !loading;
    final off = onPressed == null && !loading;
    double a(Color x) => off ? x.a * 0.4 : x.a;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ProviderMark(provider, size: apple ? 20 : 18, color: fg.withValues(alpha: a(fg)), brand: !apple && !off),
        const SizedBox(width: T.s2),
        Flexible(
          child: Text(
            label,
            style: t.body1.copyWith(color: fg.withValues(alpha: a(fg))),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Semantics(
      label: label,
      excludeSemantics: true,
      button: true,
      enabled: enabled,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        enabled: enabled,
        button: false,
        child: Container(
          height: T.hL,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: T.s5),
          decoration: BoxDecoration(
            color: bg.withValues(alpha: a(bg)),
            borderRadius: BorderRadius.circular(T.hL / 2),
            border: stroke == null ? null : Border.all(color: stroke.withValues(alpha: a(stroke))),
          ),
          child: Center(
            child: loading
                ? Stack(
                    alignment: Alignment.center,
                    children: [Visibility.maintain(visible: false, child: content), WaitDots(color: fg)],
                  )
                : content,
          ),
        ),
      ),
    );
  }
}
