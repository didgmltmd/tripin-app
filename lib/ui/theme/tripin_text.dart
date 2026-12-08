// 글자 단계(명세 §3.3, 웹 tokens.css --fs-*). 글꼴 Pretendard(OFL). height = 줄 높이 ÷ 크기, 자간 = em × 크기.
// 색은 넣지 않는다(DefaultTextStyle = text1을 따름 — 부른 쪽이 copyWith(color:)로 정함).
// 쓰는 법: TripinText.of(context).body1 — '굵은 글씨'(MediaQuery.boldTextOf)면 400 → 600, 600 → 700으로 바꿔 준다(§8.9).

import 'package:flutter/material.dart';

const kFontFamily = 'Pretendard';

/// 앱 전체 글꼴 대체(한국어 한자 모양) — Pretendard에 없는 글자
const kFontFallback = <String>['Apple SD Gothic Neo', 'Noto Sans CJK KR'];

/// 일본어가 섞일 수 있는 글자(현지 이름·도시 한자·캡션 원문) — 한국어 한자 모양으로 그려지지 않게(§3.3)
const kJaFallback = <String>['Hiragino Sans', 'Hiragino Kaku Gothic ProN', 'Noto Sans CJK JP', 'Noto Sans JP'];

const _tab = [FontFeature.tabularFigures()];

TextStyle _s(double size, double line, FontWeight w, {double ls = 0, bool tabular = false}) => TextStyle(
      fontFamily: kFontFamily,
      fontFamilyFallback: kFontFallback,
      fontSize: size,
      height: line / size,
      fontWeight: w,
      letterSpacing: ls,
      fontFeatures: tabular ? _tab : null,
      leadingDistribution: TextLeadingDistribution.even,
    );

@immutable
class TripinText extends ThemeExtension<TripinText> {
  const TripinText({
    required this.hero,
    required this.display,
    required this.code,
    required this.title1,
    required this.title2,
    required this.body1,
    required this.body2,
    required this.body2Strong,
    required this.caption,
    required this.captionStrong,
    required this.micro,
  });

  /// 34/40 800 −0.03em — 장면 제목·탭 루트 큰 제목·포스터 전체 화면 글씨
  final TextStyle hero;

  /// 40/48 700 tabular — 연결 코드 칸만
  final TextStyle display;

  /// 28/32 800 +0.06em tabular — 티켓 도시 코드
  final TextStyle code;

  /// 26/34 700 −0.02em — 흐름 화면 제목
  final TextStyle title1;

  /// 22/30 700 −0.01em — 시트 제목·장소 이름·큰 숫자
  final TextStyle title2;

  /// 17/24 600 — 목록 제목·L·M 버튼·입력값
  final TextStyle body1;

  /// 15/22 400 — 본문·메뉴 행
  final TextStyle body2;

  /// 15/22 600 — 칩·강조 본문
  final TextStyle body2Strong;

  /// 13/18 400 — 메타·날짜
  final TextStyle caption;

  /// 13/18 600
  final TextStyle captionStrong;

  /// 12/16 600 — 탭 이름·배지·'준비 중'
  final TextStyle micro;

  static final base = TripinText(
    hero: _s(34, 40, FontWeight.w800, ls: -1.02),
    display: _s(40, 48, FontWeight.w700, tabular: true),
    code: _s(28, 32, FontWeight.w800, ls: 1.68, tabular: true),
    title1: _s(26, 34, FontWeight.w700, ls: -0.52),
    title2: _s(22, 30, FontWeight.w700, ls: -0.22),
    body1: _s(17, 24, FontWeight.w600),
    body2: _s(15, 22, FontWeight.w400),
    body2Strong: _s(15, 22, FontWeight.w600),
    caption: _s(13, 18, FontWeight.w400),
    captionStrong: _s(13, 18, FontWeight.w600),
    micro: _s(12, 16, FontWeight.w600),
  );

  static TripinText of(BuildContext context) {
    final t = Theme.of(context).extension<TripinText>() ?? base;
    return MediaQuery.boldTextOf(context) ? t._bolded() : t;
  }

  /// 숫자가 바뀌는 자리(D-day·개수·시간·코드)
  static TextStyle tabular(TextStyle s) => s.copyWith(fontFeatures: _tab);

  /// 그래픽 글자처럼 단계 밖 크기가 필요한 곳(포스터 글씨 22/24·17/22, 핀 숫자 등). 크기·줄 높이만 바꾼다.
  /// 12pt 미만은 그래픽 안 글자(도장 둥근 글자·바코드 옆 표시)만 — 화면 글자는 12 이상(§3.3).
  static TextStyle resize(TextStyle s, double size, double line, {FontWeight? weight, double? letterSpacing}) =>
      s.copyWith(fontSize: size, height: line / size, fontWeight: weight, letterSpacing: letterSpacing);

  /// 웹 `word-break: keep-all`: 한국어를 낱말 가운데서 끊지 않게 글자 사이에 단어 이음(U+2060)을 넣는다.
  /// 한 낱말이 줄보다 길면 그때만 글자 단위로 끊긴다(웹 overflow-wrap: anywhere와 같음). 포스터 글씨·캡션·제목에 쓴다.
  static String keepAll(String s) {
    final out = StringBuffer();
    var prevJoin = false;
    for (final ch in s.characters) {
      final join = ch.trim().isNotEmpty && !_breakAfter.contains(ch);
      if (prevJoin && join) out.write('⁠');
      out.write(ch);
      prevJoin = join;
    }
    return out.toString();
  }

  static const _breakAfter = {'-', '/', '·', '–', '—'};

  /// 일본어가 섞일 수 있는 글자(§3.3)
  static TextStyle ja(TextStyle s) =>
      s.copyWith(locale: const Locale('ja', 'JP'), fontFamilyFallback: kJaFallback);

  TripinText _bolded() {
    TextStyle b(TextStyle s) {
      final w = s.fontWeight ?? FontWeight.w400;
      final nw = w == FontWeight.w400 ? FontWeight.w600 : (w == FontWeight.w600 ? FontWeight.w700 : w);
      return s.copyWith(fontWeight: nw);
    }

    return TripinText(
      hero: b(hero),
      display: b(display),
      code: b(code),
      title1: b(title1),
      title2: b(title2),
      body1: b(body1),
      body2: b(body2),
      body2Strong: b(body2Strong),
      caption: b(caption),
      captionStrong: b(captionStrong),
      micro: b(micro),
    );
  }

  @override
  TripinText copyWith() => this;

  @override
  TripinText lerp(ThemeExtension<TripinText>? other, double t) {
    if (other is! TripinText) return this;
    return t < 0.5 ? this : other;
  }
}
