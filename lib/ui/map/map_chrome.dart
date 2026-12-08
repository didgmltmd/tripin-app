// 지도 아래 조작 요소 줄의 자리 계산(명세 §6.3 PaperMap 조작 요소 — T2·R3 공통): 왼쪽 아래 '© OpenStreetMap' · 오른쪽 아래 [전체 보기].
// 화면이 같은 줄에 띄운 것(R3 바닥 [닫기] 알약)은 PaperMap.chromeAvoid(지도 상자 좌표)로 받는다. 규칙:
// - 요소는 chromeInsets 안쪽 8(kChromeEdge)에서 아래 모서리에 붙는다(보이는 사각 아래 끝 = 상자 아래 − inset.bottom − 8).
// - 같은 줄(세로로 겹침)에 피할 것이 있으면 그 앞 8(kChromeGap)까지만 쓴다. 높이는 그대로 두고 글자만 줄여 그 폭에 맞추되,
//   줄인 글자도 12pt 이상(§3.3 12pt 미만 금지). 그래도 안 들어가면 피할 것 위 8로 올라가 그 줄에서 다시 잰다.
// - [전체 보기]를 먼저 놓고(보이지 않을 때도 자리는 그대로), 저작권 표기는 [전체 보기]도 피한다.
// - 자리는 상자 크기·피할 것·글자 배율·굵은 글씨로만 정해진다 — 지도를 움직이거나 [전체 보기]가 나타나도 출렁이지 않는다.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// chromeInsets 안쪽에서 조작 요소의 보이는 사각까지
const double kChromeEdge = 8;

/// 피할 것(다른 버튼)과 조작 요소 사이 틈
const double kChromeGap = 8;

/// 줄인 글자도 이 크기 이상(§3.3)
const double kChromeMinFont = 12;

/// 조작 요소 하나의 크기 재료(지금 글자 배율로 잰 값)
@immutable
class ChromePiece {
  const ChromePiece({required this.fixed, required this.text, required this.fontSize, required this.height});

  /// 줄지 않는 폭(안쪽 여백·아이콘·테두리)
  final double fixed;

  /// 글자 폭
  final double text;

  /// 글자 크기 — 줄인 뒤에도 kChromeMinFont 이상이어야 함
  final double fontSize;

  /// 보이는 높이(글자를 줄여도 그대로)
  final double height;
}

/// 놓인 자리. side·bottom은 붙는 쪽 가장자리·상자 아래 끝에서 보이는 사각까지의 거리.
@immutable
class ChromeSlot {
  const ChromeSlot({
    required this.fromLeft,
    required this.side,
    required this.bottom,
    required this.width,
    required this.height,
    required this.textScale,
    required this.lifted,
  });

  /// 왼쪽에 붙음(저작권 표기) / 오른쪽에 붙음([전체 보기])
  final bool fromLeft;
  final double side;
  final double bottom;

  /// 보이는 폭·높이
  final double width;
  final double height;

  /// 글자에 거는 배율(1 = 그대로)
  final double textScale;

  /// 피할 것 위로 올라감
  final bool lifted;

  /// 보이는 사각(지도 상자 좌표)
  Rect rectIn(Size box) =>
      Rect.fromLTWH(fromLeft ? side : box.width - side - width, box.height - bottom - height, width, height);

  @override
  String toString() => 'ChromeSlot(${fromLeft ? 'L' : 'R'} side $side, bottom $bottom, ${width.toStringAsFixed(1)}×$height, '
      'scale ${textScale.toStringAsFixed(3)}${lifted ? ', lifted' : ''})';
}

/// 조작 요소 하나를 놓는다: 붙는 쪽에서 자라며, 같은 줄의 피할 것 앞에서 멈춘다(글자 줄임 → 그래도 안 되면 올라감)
ChromeSlot placeChromePiece({
  required Size box,
  required ChromePiece piece,
  required bool fromLeft,
  required double side,
  required double bottom,
  List<Rect> avoid = const [],
}) {
  final minScale = math.min(1.0, kChromeMinFont / piece.fontSize);
  final start = fromLeft ? side : box.width - side;
  var b = bottom;
  var lifted = false;
  for (var round = 0;; round++) {
    final yBottom = box.height - b;
    final yTop = yBottom - piece.height;
    // 막는 것이 없으면 반대쪽 같은 여백까지
    var end = fromLeft ? box.width - side : side;
    double? blockTop;
    for (final r in avoid) {
      if (r.top >= yBottom || r.bottom <= yTop) continue; // 다른 줄
      if (fromLeft ? r.right <= start : r.left >= start) continue; // 붙는 쪽 바깥
      end = fromLeft ? math.min(end, r.left - kChromeGap) : math.max(end, r.right + kChromeGap);
      blockTop = math.min(blockTop ?? r.top, r.top);
    }
    final room = fromLeft ? end - start : start - end;
    final scale = piece.text <= 0 ? 1.0 : ((room - piece.fixed) / piece.text).clamp(0.0, 1.0);
    if (scale >= minScale || blockTop == null || round >= avoid.length) {
      return ChromeSlot(
        fromLeft: fromLeft,
        side: side,
        bottom: b,
        width: piece.fixed + piece.text * scale,
        height: piece.height,
        textScale: scale,
        lifted: lifted,
      );
    }
    b = box.height - blockTop + kChromeGap;
    lifted = true;
  }
}

/// 아래 조작 요소 줄 전체: [전체 보기](있을 때)를 먼저 놓고, 저작권 표기는 피할 것과 [전체 보기]를 함께 피한다
({ChromeSlot attribution, ChromeSlot? fitAll}) layoutMapChrome({
  required Size box,
  required EdgeInsets insets,
  required ChromePiece attribution,
  ChromePiece? fitAll,
  List<Rect> avoid = const [],
}) {
  final bottom = insets.bottom + kChromeEdge;
  final fit = fitAll == null
      ? null
      : placeChromePiece(box: box, piece: fitAll, fromLeft: false, side: insets.right + kChromeEdge, bottom: bottom, avoid: avoid);
  final attr = placeChromePiece(
    box: box,
    piece: attribution,
    fromLeft: true,
    side: insets.left + kChromeEdge,
    bottom: bottom,
    avoid: [...avoid, if (fit != null) fit.rectIn(box)],
  );
  return (attribution: attr, fitAll: fit);
}

/// 아래 조작 요소가 지도 아래 끝에서 차지하는 높이(맨 위 보이는 사각까지) — 화면이 그 위에 카드를 띄울 때
double chromeExtent(Iterable<ChromeSlot?> slots) =>
    slots.fold(0, (m, s) => s == null ? m : math.max(m, s.bottom + s.height));
