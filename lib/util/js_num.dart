// 웹과 같은 숫자 글자(명세 §6.2-0). 웹은 f1 = Math.round(n*10)/10과 JS 숫자 글자('1'·'1.5')로 path를 만든다.

/// JS `Math.round`: .5는 +∞ 쪽으로(Dart `round()`는 음수에서 다름).
double jsRound(double x) => (x + 0.5).floorToDouble();

/// 소수 한 자리 반올림(웹 `f1`).
double f1(double n) => jsRound(n * 10) / 10;

/// JS 기본 숫자 글자: 정수면 '3', 아니면 '1.5'.
String jsNum(double v) => v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
