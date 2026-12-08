// 지도 아래 조작 요소 줄의 자리(map_chrome.dart) — 피할 것 옆 남는 폭에 맞춰 글자만 줄이고(12pt까지), 안 되면 그 위로.
// 재료 값은 Pretendard로 잰 실제 폭(caption 13 '© OpenStreetMap' 106.6 · captionStrong 13 '전체 보기' 48.0).
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/ui/map/map_chrome.dart';

ChromePiece _osm({double k = 1, double text = 106.6}) => ChromePiece(fixed: 8, text: text * k, fontSize: 13 * k, height: 18 * k + 2);
ChromePiece _fit({double k = 1}) => ChromePiece(fixed: 46, text: 48.0 * k, fontSize: 13 * k, height: 36);

/// R3 [닫기] 알약(120×48, 아래 끝 = 상자 아래 − 안전 영역 − 16)
Rect _close(Size box, double safe) => Rect.fromLTWH((box.width - 120) / 2, box.height - safe - 16 - 48, 120, 48);

void main() {
  const insetsR3Se = EdgeInsets.fromLTRB(8, 0, 8, 14);

  test('피할 것이 없으면 그대로(T2): 왼쪽·아래 8 안쪽, 글자 그대로', () {
    const box = Size(390, 600);
    final l = layoutMapChrome(box: box, insets: const EdgeInsets.fromLTRB(12, 0, 12, 40), attribution: _osm(), fitAll: _fit());
    expect(l.attribution.rectIn(box), const Rect.fromLTWH(20, 600 - 48 - 20, 114.6, 20));
    expect(l.attribution.textScale, 1);
    expect(l.attribution.lifted, isFalse);
    expect(l.fitAll!.rectIn(box).right, 390 - 20);
    expect(l.fitAll!.textScale, 1);
  });

  test('390 폭 R3: 저작권 표기는 [닫기] 왼쪽 8까지 — 글자만 조금 줄임(12pt 이상), 높이 그대로', () {
    const box = Size(390, 763);
    final close = _close(box, 34);
    final l = layoutMapChrome(box: box, insets: const EdgeInsets.fromLTRB(8, 0, 8, 48), attribution: _osm(), fitAll: _fit(), avoid: [close]);
    final a = l.attribution.rectIn(box);
    expect(a.right, closeTo(close.left - kChromeGap, 1e-9));
    expect(a.height, 20, reason: '높이는 그대로');
    expect(13 * l.attribution.textScale, greaterThanOrEqualTo(kChromeMinFont));
    expect(l.attribution.lifted, isFalse);
    expect(l.fitAll!.rectIn(box).left, greaterThanOrEqualTo(close.right + kChromeGap));
    expect(l.fitAll!.textScale, 1, reason: '[전체 보기]는 들어감');
  });

  test('SE 375 R3: 저작권 표기가 12pt로도 [닫기] 옆에 들어가지 않으면 [닫기] 위 8로 올라가 글자 그대로', () {
    const box = Size(375, 591);
    final close = _close(box, 0);
    final l = layoutMapChrome(box: box, insets: insetsR3Se, attribution: _osm(), fitAll: _fit(), avoid: [close]);
    final a = l.attribution.rectIn(box);
    expect(l.attribution.lifted, isTrue);
    expect(a.bottom, closeTo(close.top - kChromeGap, 1e-9));
    expect(a.left, 16);
    expect(l.attribution.textScale, 1, reason: '올라간 줄은 넉넉함');
    expect(chromeExtent([l.attribution, l.fitAll]), closeTo(box.height - a.top, 1e-9), reason: '카드는 그 위에');
  });

  test('SE 375 R3 · 글자 1.3: [전체 보기]는 [닫기] 오른쪽 8부터 — 글자만 줄여(12pt 이상) 같은 줄에 남음', () {
    const box = Size(375, 591);
    final close = _close(box, 0);
    final l = layoutMapChrome(box: box, insets: insetsR3Se, attribution: _osm(k: 1.15), fitAll: _fit(k: 1.3), avoid: [close]);
    final f = l.fitAll!.rectIn(box);
    expect(l.fitAll!.lifted, isFalse);
    expect(f.left, closeTo(close.right + kChromeGap, 1e-9));
    expect(f.right, 375 - 16);
    expect(l.fitAll!.textScale, lessThan(1));
    expect(13 * 1.3 * l.fitAll!.textScale, greaterThanOrEqualTo(kChromeMinFont));
    expect(f.center.dy, closeTo(close.center.dy, 1e-9), reason: '[닫기] 가운데 줄');
  });

  test('좁은 상자: 저작권 표기는 [전체 보기]도 피한다(줄이거나 그 위로)', () {
    const box = Size(220, 400);
    final l = layoutMapChrome(box: box, insets: EdgeInsets.zero, attribution: _osm(), fitAll: _fit());
    final a = l.attribution.rectIn(box), f = l.fitAll!.rectIn(box);
    final sameRow = a.bottom > f.top && a.top < f.bottom;
    if (sameRow) {
      expect(a.right, lessThanOrEqualTo(f.left - kChromeGap + 1e-9));
    } else {
      expect(a.bottom, lessThanOrEqualTo(f.top - kChromeGap + 1e-9));
    }
    expect(l.attribution.lifted, isTrue, reason: '220 폭은 12pt로도 둘이 한 줄에 못 들어감');
  });

  test('다른 줄의 것·붙는 쪽 바깥의 것은 피하지 않음', () {
    const box = Size(390, 600);
    final l = layoutMapChrome(
      box: box,
      insets: EdgeInsets.zero,
      attribution: _osm(),
      avoid: [const Rect.fromLTWH(100, 100, 50, 50), const Rect.fromLTWH(0, 560, 4, 40)],
    );
    expect(l.attribution.textScale, 1);
    expect(l.attribution.lifted, isFalse);
  });
}
