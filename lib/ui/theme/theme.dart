// ThemeData 두 벌(명세 §3.7). 머티리얼 잉크 번짐·물결은 쓰지 않는다(누름 반응은 Pressable 하나).
// 상태 표시줄 글자색은 AnnotatedRegion으로(라이트 화면 dark, 다크·몰입 보기 light) — [overlayStyleOf]·[StatusBarRegion].
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tripin_colors.dart';
import 'tripin_text.dart';

ThemeData _build(TripinColors c, Brightness b) {
  final scheme = ColorScheme(
    brightness: b,
    primary: c.ink,
    onPrimary: c.onInk,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.danger,
    onError: c.onInk,
    surface: c.bg,
    onSurface: c.text1,
  );
  final text = TripinText.base;
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    fontFamilyFallback: kFontFallback,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.accent, selectionHandleColor: c.accent),
    textTheme: TextTheme(
      bodyMedium: text.body2.copyWith(color: c.text1),
      bodyLarge: text.body1.copyWith(color: c.text1),
      bodySmall: text.caption.copyWith(color: c.text2),
      titleLarge: text.title2.copyWith(color: c.text1),
      labelLarge: text.body1.copyWith(color: c.text1),
    ),
    extensions: [c, text],
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

/// 라이트 테마
final ThemeData tripinLight = _build(TripinColors.light, Brightness.light);

/// 다크 테마(같은 꼴, 토큰만 바뀜)
final ThemeData tripinDark = _build(TripinColors.dark, Brightness.dark);

/// 이 화면 바탕에 맞는 상태 표시줄 글자색(몰입 보기는 [viewer] = true → 언제나 밝은 글자)
SystemUiOverlayStyle overlayStyleOf(BuildContext context, {bool viewer = false}) {
  final dark = viewer || TripinColors.of(context).isDark;
  return dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
}

/// 상태 표시줄 글자색 영역(§3.7). Flutter는 화면 맨 위에 그려진 AnnotatedRegion만 보고 iOS 글자색을 바꾸며,
/// 영역이 하나도 없으면 아무것도 되돌리지 않는다(마지막 값이 남음). 그래서 두 겹으로 쓴다:
/// - [StatusBarRegion.base]: 라우트 틀(모든 화면을 감싸는 자리 — CoveredScope)이 한 번 둔다. 테마 바탕에 맞춤(라이트 dark · 다크 light).
/// - [StatusBarRegion.viewer]: 바탕이 언제나 검정인 화면(몰입 보기)이 안쪽에 둔다. 언제나 밝은 글자.
///   base가 바깥에 없으면 아무것도 하지 않는다 — 나간 뒤 되돌릴 영역이 없으면 밝은 글자가 다른 화면에 남기 때문.
class StatusBarRegion extends StatelessWidget {
  const StatusBarRegion.base({super.key, required this.child}) : viewer = false;
  const StatusBarRegion.viewer({super.key, required this.child}) : viewer = true;

  final bool viewer;
  final Widget child;

  /// 바깥에 base 영역이 있는지
  static bool hasBase(BuildContext context) => context.getInheritedWidgetOfExactType<_StatusBarBase>() != null;

  @override
  Widget build(BuildContext context) {
    if (viewer && !hasBase(context)) return child;
    final region = AnnotatedRegion<SystemUiOverlayStyle>(value: overlayStyleOf(context, viewer: viewer), child: child);
    return viewer ? region : _StatusBarBase(child: region);
  }
}

class _StatusBarBase extends InheritedWidget {
  const _StatusBarBase({required super.child});

  @override
  bool updateShouldNotify(_StatusBarBase oldWidget) => false;
}
