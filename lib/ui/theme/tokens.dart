// 간격·반경·크기 상수(명세 §3.4, 웹 styles/tokens.css). 색은 tripin_colors.dart, 글자는 tripin_text.dart.
// 이름 `T`는 공용 토큰이다 — 제네릭 타입 매개변수 이름에 `T`를 쓰지 않는다(§2.4).
import 'package:flutter/widgets.dart';

/// 왼쪽 가장자리 뒤로 가기 띠 폭(Flutter Cupertino `_kBackGestureWidth`와 같음). 가로로 끄는 상자는 모두 시작 x ≥ 이 값.
const double kBackEdge = 20;

abstract final class T {
  // ---------- 간격 ----------
  static const double s1 = 4, s2 = 8, s3 = 12, s4 = 16, s5 = 20, s6 = 24, s8 = 32, s10 = 40, s12 = 48, s16 = 64;

  /// 화면 옆 여백
  static const double gutter = 20;

  // ---------- 반경 ----------
  static const double rSm = 8, rMd = 12, rLg = 16, rXl = 20, rSheet = 24, rReel = 18, rFull = 999;

  /// 앱 추가: 알약 32 · 떠 있는 시트 위 모서리 28 · 바닥 CTA 28
  static const double rPill = 32, rSheetTop = 28, rCta = 28;

  // ---------- 누름 상자 ----------
  /// 최소 누름 상자(아이콘 버튼·칩·행)
  static const double tap = 44;

  /// 몰입 보기 레일 버튼
  static const double rail = 48;

  /// 투표 맥락 큰 버튼
  static const double big = 56;

  // ---------- 버튼 높이 ----------
  static const double hL = 56, hM = 44, hS = 40;

  // ---------- 바 ----------
  static const double topBar = 56, offline = 36, tabBar = 64, pillGap = 8;

  // ---------- 릴스 크기 ----------
  static const Size reelM = Size(169, 300), reelS = Size(104, 185);
  static const Size reelFaceHead = Size(140, 249), reelPreview = Size(240, 427);
  static const Size thumbL = Size(64, 114), thumbM = Size(48, 85), thumbS = Size(32, 57);
  static const double pinHead = 40;

  // ---------- 티켓 높이(테두리 포함) ----------
  static const double ticketList = 222, ticketHeader = 110, ticketInvite = 274, ticketPreview = 222;
  static const double ticketMini = 80, ticketSlot = 112;

  // ---------- 기기에 따라 바뀌는 자리 ----------

  /// 알약 아래 끝(= 떠 있는 시트 아래 끝): 화면 높이 − 아래 안전 영역 − 8(844 → 802)
  static double pillBottom(BuildContext context) {
    final mq = MediaQuery.of(context);
    return mq.size.height - mq.padding.bottom - pillGap;
  }

  /// 알약 사각(x 16, 폭 화면 − 32, 높이 64)
  static Rect pillRect(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final b = pillBottom(context);
    return Rect.fromLTWH(16, b - tabBar, w - 32, tabBar);
  }

  /// 탭 루트 스크롤 끝 패딩: 64 + 8 + 아래 안전 영역 + 16(844 → 122)
  static double contentBottom(BuildContext context) => tabBar + pillGap + MediaQuery.paddingOf(context).bottom + s4;
}
