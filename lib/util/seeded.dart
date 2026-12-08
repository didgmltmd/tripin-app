// 결정적 난수(웹 ui/graphics/pattern.tsx `seeded`·`hashSeed`와 비트 단위로 같게, 명세 §6.2-0).

/// 낮은 32비트만 남기는 곱(64비트 넘침이 나도 낮은 32비트는 같음).
int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;

/// mulberry32. seed가 같으면 같은 수열(0 이상 1 미만).
double Function() seeded(num seed) {
  // JS: (Math.floor(seed) * 2654435761) >>> 0 — 곱은 double로 계산된 뒤 ToUint32(큰 시드에서 반올림까지 똑같이)
  var a = ((seed.floor() * 2654435761.0) % 4294967296.0).toInt();
  if (a == 0) a = 0x9e3779b9;
  return () {
    a = (a + 0x6d2b79f5) & 0xFFFFFFFF;
    var t = a;
    t = _imul(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296.0;
  };
}

/// 글자 → 수(FNV-1a, UTF-16 코드 단위). 웹 `hashSeed(string)`.
int hashSeed(String s) {
  var h = 2166136261;
  for (final c in s.codeUnits) {
    h = _imul(h ^ c, 16777619);
  }
  return h;
}
