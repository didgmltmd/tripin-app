// 의미 색·그래픽 팔레트·종류 색(명세 §3.1·§3.2, 웹 styles/tokens.css 값 그대로). 색 리터럴은 lib/ui/theme/ 안에만 둔다.
// 쓰는 법: final c = TripinColors.of(context); c.text1 · c.g.sky · c.cat(PlaceCategory.cafe).bg
import 'package:flutter/material.dart';

import '../../data/models/save.dart' show PlaceCategory;

/// 모드와 무관한 기본 색(투명·흰·검정) — 색 리터럴은 theme 폴더에만 둔다
const kClear = Color(0x00000000);
const kWhite = Color(0xFFFFFFFF);
const kBlack = Color(0xFF000000);

/// 그래픽 팔레트(일러스트·커버·종류 색에만 — 글자·버튼에는 쓰지 않음). 다크는 같은 그림의 밤 버전(sun → 달).
@immutable
class TripinGraphic {
  const TripinGraphic({
    required this.sky,
    required this.skySoft,
    required this.sea,
    required this.seaSoft,
    required this.sakura,
    required this.sakuraSoft,
    required this.matcha,
    required this.matchaSoft,
    required this.sun,
    required this.sunSoft,
    required this.sand,
    required this.sandSoft,
    required this.ink,
    required this.inkSoft,
    required this.cloud,
  });

  final Color sky, skySoft, sea, seaSoft, sakura, sakuraSoft, matcha, matchaSoft, sun, sunSoft, sand, sandSoft, ink, inkSoft;
  final Color cloud;

  /// 도시 그림 하늘 계열 이름('sky'·'sea'·'sakura'·'sun') → (진한, 옅은)
  (Color, Color) family(String name) => switch (name) {
        'sea' => (sea, seaSoft),
        'sakura' => (sakura, sakuraSoft),
        'sun' => (sun, sunSoft),
        'matcha' => (matcha, matchaSoft),
        'sand' => (sand, sandSoft),
        _ => (sky, skySoft),
      };

  static const light = TripinGraphic(
    sky: Color(0xFF6CB4E4),
    skySoft: Color(0xFFDCEFFA),
    sea: Color(0xFF2BA39B),
    seaSoft: Color(0xFFD3F0EC),
    sakura: Color(0xFFF29BB2),
    sakuraSoft: Color(0xFFFDE6EC),
    matcha: Color(0xFF7FAE5F),
    matchaSoft: Color(0xFFE5F1DA),
    sun: Color(0xFFF6B941),
    sunSoft: Color(0xFFFDF1D2),
    sand: Color(0xFFDCC6A2),
    sandSoft: Color(0xFFF4ECDF),
    ink: Color(0xFF2B3A55),
    inkSoft: Color(0xFF8A97AE),
    cloud: Color(0xFFFFFFFF),
  );

  static const dark = TripinGraphic(
    sky: Color(0xFF3D6E99),
    skySoft: Color(0xFF1B2A3B),
    sea: Color(0xFF1F7F7A),
    seaSoft: Color(0xFF13302E),
    sakura: Color(0xFFC8738A),
    sakuraSoft: Color(0xFF3A2229),
    matcha: Color(0xFF5E8C47),
    matchaSoft: Color(0xFF1F2E1A),
    sun: Color(0xFFF2D27A),
    sunSoft: Color(0xFF3A3220),
    sand: Color(0xFF8E7B5E),
    sandSoft: Color(0xFF2C261D),
    ink: Color(0xFF0F1520),
    inkSoft: Color(0xFF2A3448),
    cloud: Color(0xFF33405A),
  );
}

/// 종류 색 한 벌: 커버 바탕 · 번갈이 톤 · 위 그림·글자(4.5 이상)
@immutable
class CatColors {
  const CatColors(this.bg, this.bgAlt, [this.fg = const Color(0xFFFFFFFF)]);
  final Color bg, bgAlt, fg;

  /// 번갈이 톤이면 bgAlt
  Color face({bool alt = false}) => alt ? bgAlt : bg;
}

@immutable
class TripinColors extends ThemeExtension<TripinColors> {
  const TripinColors({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfacePress,
    required this.raised,
    required this.line,
    required this.lineStrong,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.ink,
    required this.onInk,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.accentSoft,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.backdrop,
    required this.scrim,
    required this.g,
    required Map<PlaceCategory, CatColors> cats,
  }) : _cats = cats;

  /// 다크 테마인지(그림자 대신 선, 해 대신 달)
  final bool isDark;

  /// 화면 바탕·고정 바(불투명) — 종이색
  final Color bg;

  /// 입력·칩·트랙·스켈레톤·티켓 그루터기
  final Color surface;
  final Color surfacePress;

  /// 시트·카드·알약·메뉴
  final Color raised;
  final Color line;

  /// 절취선·체크 원 테두리·점선
  final Color lineStrong;
  final Color text1;
  final Color text2;

  /// 아이콘만(글자 금지)
  final Color text3;

  /// 주 버튼·선택(탭 알약·세그먼트·칩·투표·체크)·토스트
  final Color ink;
  final Color onInk;

  /// 로고·핀·루트·진행·도장·행동 버튼. 작은 글자 금지
  final Color accent;
  final Color onAccent;

  /// D-day 글자·accent 배지
  final Color accentText;

  /// 번쩍임·accent 배지 바탕
  final Color accentSoft;
  final Color success, successSoft, warning, warningSoft, danger, dangerSoft;

  /// 시트·메뉴 뒤
  final Color backdrop;

  /// 사진 위 덮개 줄
  final Color scrim;

  /// 그래픽 팔레트
  final TripinGraphic g;
  final Map<PlaceCategory, CatColors> _cats;

  /// 사진 위 글자(모드 공통 흰색)
  Color get onScrim => const Color(0xFFFFFFFF);

  /// 몰입 보기 바탕(O15, 모드 공통)
  Color get viewerBg => const Color(0xFF000000);

  /// 몰입 보기 보조 글자(검정 위 12.6:1)
  Color get onViewer2 => const Color(0xCCFFFFFF);

  /// 아바타 6색(흰 글자, 모드 공통) — 1~6
  Color avatar(int n) => _avatars[(n - 1).clamp(0, 5)];
  static const _avatars = [
    Color(0xFF2F6FD6),
    Color(0xFF0B7A53),
    Color(0xFF7A4CC2),
    Color(0xFF0E7490),
    Color(0xFFB42363),
    Color(0xFF4B5563),
  ];

  /// 아바타 위 글자
  Color get onAvatar => const Color(0xFFFFFFFF);

  /// 포스터(종류 색 면) 위 장소 칩 바탕: 흰 18%
  Color get posterChip => const Color(0x2EFFFFFF);

  /// 공급자 마크(준비 중 줄에서 회색 처리해 씀)
  Color get kakao => const Color(0xFFFEE500);
  Color get onKakao => const Color(0xFF191919);

  /// 장소 종류 색(모르는 값은 other)
  CatColors cat(PlaceCategory c) => _cats[c] ?? _cats[PlaceCategory.other]!;

  /// 움직이지 않는 카드·칩(라이트 그림자 두 겹, 다크는 빈 목록 — 대신 [outline])
  List<BoxShadow> get shadow1 => isDark
      ? const []
      : const [
          BoxShadow(color: Color(0x0F281E0A), offset: Offset(0, 1), blurRadius: 2),
          BoxShadow(color: Color(0x0F281E0A), offset: Offset(0, 4), blurRadius: 12),
        ];

  /// 알약·시트·떠 있는 카드
  List<BoxShadow> get shadow2 =>
      isDark ? const [] : const [BoxShadow(color: Color(0x2E14141E), offset: Offset(0, 12), blurRadius: 40)];

  /// 다크에서 그림자 대신 쓰는 1pt 테(라이트는 null)
  BoxBorder? get outline => isDark ? Border.all(color: line, width: 1) : null;

  static TripinColors of(BuildContext context) => Theme.of(context).extension<TripinColors>()!;

  static const light = TripinColors(
    isDark: false,
    bg: Color(0xFFFAF8F4),
    surface: Color(0xFFF2EFE9),
    surfacePress: Color(0xFFE9E5DD),
    raised: Color(0xFFFFFFFF),
    line: Color(0xFFE6E1D8),
    lineStrong: Color(0xFFD3CCBF),
    text1: Color(0xFF191F28),
    text2: Color(0xFF57616E),
    text3: Color(0xFF727C88),
    ink: Color(0xFF191F28),
    onInk: Color(0xFFFFFFFF),
    accent: Color(0xFFD2401E),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFFB53413),
    accentSoft: Color(0xFFFFF1EB),
    success: Color(0xFF0B7A53),
    successSoft: Color(0xFFE7F6EF),
    warning: Color(0xFF9A5000),
    warningSoft: Color(0xFFFFF3E0),
    danger: Color(0xFFC42834),
    dangerSoft: Color(0xFFFDECEE),
    backdrop: Color(0x66000C1E),
    scrim: Color(0xB80C1018),
    g: TripinGraphic.light,
    cats: {
      PlaceCategory.restaurant: CatColors(Color(0xFFA63A28), Color(0xFF8D3122)),
      PlaceCategory.cafe: CatColors(Color(0xFF8C5A34), Color(0xFF764C2C)),
      PlaceCategory.bar: CatColors(Color(0xFF7A3D78), Color(0xFF663364)),
      PlaceCategory.sight: CatColors(Color(0xFF2E6DAD), Color(0xFF285E95)),
      PlaceCategory.shopping: CatColors(Color(0xFFB8406E), Color(0xFFA13860)),
      PlaceCategory.stay: CatColors(Color(0xFF3D7A4C), Color(0xFF33663F)),
      PlaceCategory.other: CatColors(Color(0xFF56677A), Color(0xFF495868)),
    },
  );

  static const dark = TripinColors(
    isDark: true,
    bg: Color(0xFF17171C),
    surface: Color(0xFF212128),
    surfacePress: Color(0xFF2C2C35),
    raised: Color(0xFF26262E),
    line: Color(0xFF2E2E36),
    lineStrong: Color(0xFF3A3A44),
    text1: Color(0xFFF2F4F6),
    text2: Color(0xFFA7AFB9),
    text3: Color(0xFF7E8792),
    ink: Color(0xFFF2F4F6),
    onInk: Color(0xFF17171C),
    accent: Color(0xFFFF7A50),
    onAccent: Color(0xFF17171C),
    accentText: Color(0xFFFF8F6B),
    accentSoft: Color(0xFF3A2119),
    success: Color(0xFF4CD39B),
    successSoft: Color(0xFF12302A),
    warning: Color(0xFFFFB347),
    warningSoft: Color(0xFF33260F),
    danger: Color(0xFFFF6B75),
    dangerSoft: Color(0xFF3A1A1E),
    backdrop: Color(0x99000000),
    scrim: Color(0xBD08080C),
    g: TripinGraphic.dark,
    cats: {
      PlaceCategory.restaurant: CatColors(Color(0xFF8E3322), Color(0xFFA73C28)),
      PlaceCategory.cafe: CatColors(Color(0xFF7A4F2E), Color(0xFF905D36)),
      PlaceCategory.bar: CatColors(Color(0xFF6A3468), Color(0xFF7F3E7C)),
      PlaceCategory.sight: CatColors(Color(0xFF285F97), Color(0xFF2E6EAF)),
      PlaceCategory.shopping: CatColors(Color(0xFFA1385F), Color(0xFFB8406C)),
      PlaceCategory.stay: CatColors(Color(0xFF356A42), Color(0xFF3F7E4F)),
      PlaceCategory.other: CatColors(Color(0xFF4B5A6B), Color(0xFF58697D)),
    },
  );

  @override
  TripinColors copyWith() => this;

  /// 테마 전환은 끊어서 바꾼다(색 보간이 필요한 곳이 없음 — 라이트·다크 전환은 시스템이 한 번에).
  @override
  TripinColors lerp(ThemeExtension<TripinColors>? other, double t) {
    if (other is! TripinColors) return this;
    return t < 0.5 ? this : other;
  }
}
