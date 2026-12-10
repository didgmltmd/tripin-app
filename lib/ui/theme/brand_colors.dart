// 남의 상표 색(로그인 버튼) — 그 회사 지침 값 그대로. 앱 의미 색(tripin_colors.dart)과 섞지 않는다.
// - Apple(휴먼 인터페이스 지침 'Sign in with Apple'): 밝은 바탕엔 검정 버튼·흰 글자, 어두운 바탕엔 흰 버튼·검정 글자.
// - Google(Sign in with Google 브랜드 지침): 라이트 = 흰 바탕 #FFFFFF · 테두리 #747775 · 글자 #1F1F1F,
//   다크 = 바탕 #131314 · 테두리 #8E918F · 글자 #E3E3E3. 'G' 마크는 네 색 그대로.
import 'package:flutter/widgets.dart';

abstract final class BrandColors {
  static const appleBlack = Color(0xFF000000);
  static const appleWhite = Color(0xFFFFFFFF);

  static const googleLightFill = Color(0xFFFFFFFF);
  static const googleLightStroke = Color(0xFF747775);
  static const googleLightText = Color(0xFF1F1F1F);
  static const googleDarkFill = Color(0xFF131314);
  static const googleDarkStroke = Color(0xFF8E918F);
  static const googleDarkText = Color(0xFFE3E3E3);

  /// 'G' 마크 네 조각(rows.dart _googleD 순서: 위 빨강 · 오른쪽 파랑 · 왼쪽 노랑 · 아래 초록)
  static const googleMark = [Color(0xFFEA4335), Color(0xFF4285F4), Color(0xFFFBBC05), Color(0xFF34A853)];
}
