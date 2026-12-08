// ThemeData 두 벌(명세 §3.7). 머티리얼 잉크 번짐·물결은 쓰지 않는다(누름 반응은 Pressable 하나).
// 상태 표시줄 글자색은 화면마다 AnnotatedRegion으로(라이트 화면 dark, 다크·몰입 보기 light) — [overlayStyleOf].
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
