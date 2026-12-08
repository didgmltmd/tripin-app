// 아바타(명세 §6.1, 웹 ui/avatar.tsx). 색은 닉네임으로(어디서나 같은 사람 = 같은 색): FNV-1a + murmur3 끝 섞기 → 6색.
// Avatar: 원, 첫 글자(firstGrapheme), 글자 = size × 0.42 700 흰색.
// AvatarStack: 겹침 8, 각 2pt 바탕색 테, 최대 4 + '+n'(surface + text2). play면 60ms 간격 0.4 → 1(Springs.pop).
import 'package:flutter/widgets.dart';

import '../../util/format.dart' show firstGrapheme;
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;

/// 아바타 6색 중 하나(1~6) — 웹 avatarColor와 비트 단위로 같다(단위 시험 avatar_vectors).
int avatarColor(String name) {
  final t = name.trim();
  var h = 2166136261;
  for (final c in t.codeUnits) {
    h = _imul(h ^ c, 16777619);
  }
  h ^= h >>> 16;
  h = _imul(h, 0x85ebca6b);
  h ^= h >>> 13;
  h = _imul(h, 0xc2b2ae35);
  h ^= h >>> 16;
  return (h % 6) + 1;
}

/// 아바타 글자(앞뒤 공백 뺀 첫 글자, 없으면 '?')
String avatarLetter(String name) {
  final g = firstGrapheme(name.trim());
  return g.isEmpty ? '?' : g;
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 36, this.ring = false, this.semanticsLabel});

  final String name;
  final double size;

  /// 바탕색 2pt 테(겹칠 때)
  final bool ring;

  /// 주면 그림(이름 읽음), 없으면 장식
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fs = size * 0.42;
    final body = SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.avatar(avatarColor(name)),
          shape: BoxShape.circle,
          border: ring ? Border.all(color: c.bg, width: 2, strokeAlign: BorderSide.strokeAlignOutside) : null,
        ),
        child: Center(
          child: MediaQuery.withNoTextScaling(
            child: Text(
              avatarLetter(name),
              style: TripinText.resize(t.micro, fs, fs * 1.2, weight: FontWeight.w700).copyWith(color: c.onAvatar),
              maxLines: 1,
            ),
          ),
        ),
      ),
    );
    if (semanticsLabel == null) return ExcludeSemantics(child: body);
    return Semantics(label: semanticsLabel, image: true, excludeSemantics: true, child: body);
  }
}

class AvatarStack extends StatefulWidget {
  const AvatarStack(this.names, {super.key, this.size = 28, this.max = 4, this.play = false, this.delay = Duration.zero});

  final List<String> names;
  final double size;
  final int max;
  final bool play;
  final Duration delay;

  /// 그려지는 폭(겹침 8)
  static double widthOf(int count, {double size = 28, int max = 4}) {
    final shown = count.clamp(0, max < 1 ? 1 : max);
    final n = shown + (count > shown ? 1 : 0);
    return n == 0 ? 0 : size + (n - 1) * (size - 8);
  }

  @override
  State<AvatarStack> createState() => _AvatarStackState();
}

class _AvatarStackState extends State<AvatarStack> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c == null && widget.play && !reduceMotion(context)) {
      final n = widget.names.length.clamp(0, widget.max) + 1;
      final total = widget.delay + Stagger.of(n, step: const Duration(milliseconds: 60)) + const Duration(milliseconds: 500);
      _c = AnimationController(vsync: this, duration: total)..forward();
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  // i번째 아바타의 0.4 → 1 튐(60ms 간격, Springs.pop 모양)
  static final _pop = SpringCurve(Springs.pop);

  double _scaleOf(int i) {
    final c = _c;
    if (c == null) return 1;
    final total = c.duration!.inMicroseconds;
    final start = (widget.delay + Duration(milliseconds: 60 * i)).inMicroseconds;
    final len = _pop.duration.inMicroseconds;
    final now = c.value * total;
    if (now <= start) return 0.4;
    final p = ((now - start) / len).clamp(0.0, 1.0);
    return 0.4 + 0.6 * _pop.transform(p);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mx = widget.max < 1 ? 1 : widget.max;
    final shown = widget.names.take(mx).toList();
    final more = widget.names.length - shown.length;
    final s = widget.size;
    final n = shown.length + (more > 0 ? 1 : 0);
    Widget item(int i, Widget child) {
      final a = _c;
      if (a == null) return child;
      return AnimatedBuilder(
        animation: a,
        builder: (context, ch) {
          final k = _scaleOf(i);
          return Opacity(opacity: ((k - 0.4) / 0.3).clamp(0.0, 1.0), child: Transform.scale(scale: k, child: ch));
        },
        child: child,
      );
    }

    return Semantics(
      label: widget.names.join(', '),
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: AvatarStack.widthOf(widget.names.length, size: s, max: mx) + 4,
        height: s + 4,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < n; i++)
              Positioned(
                left: 2 + i * (s - 8),
                top: 2,
                child: item(
                  i,
                  i < shown.length
                      ? Avatar(shown[i], size: s, ring: true)
                      : SizedBox.square(
                          dimension: s,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.bg, width: 2, strokeAlign: BorderSide.strokeAlignOutside),
                            ),
                            child: Center(
                              child: MediaQuery.withNoTextScaling(
                                child: Text('+$more', style: TripinText.tabular(t.micro.copyWith(color: c.text2))),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 인스타 프로필 원 48(웹 IgAvatar — /link 프로필 줄·연결 완료): surface + line 테, 아이디 첫 글자(대문자), 없으면 릴스 아이콘 24. 장식.
class IgAvatar extends StatelessWidget {
  const IgAvatar({super.key, this.username, this.size = 48});

  final String? username;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final u = (username ?? '').trim().replaceFirst(RegExp('^@+'), '');
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle, border: Border.all(color: c.line)),
        alignment: Alignment.center,
        child: u.isEmpty
            ? TripinIcon(TI.reel, size: 24, color: c.text2)
            : Text(firstGrapheme(u).toUpperCase(), style: t.title2.copyWith(color: c.text1)),
      ),
    );
  }
}
