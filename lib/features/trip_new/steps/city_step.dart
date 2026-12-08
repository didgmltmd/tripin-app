// F1 1단계 도시(명세 §7 F1, 웹 steps.tsx StepCity): 도시 타일 3열 110×136(사이 10) × 2줄 + '다른 도시' 입력.
// 타일 = CityArt square를 110×82로 잘라(바닥 맞춤) + 이름 body1 600 + 'TYO · 東京' caption.
// 고르면 타일이 3 떠오르고(Springs.pop) 테두리 ink 2 + 오른쪽 위 체크 원이 튀어나옴 + selection(값을 고름).
// 입력칸에 쓰면 타일 선택이 풀리고, 타일을 고르면 입력칸을 비운다. 첫 진입이면 타일이 60ms 간격으로 올라온다.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../platform/haptics.dart';
import '../../../ui/graphics/city/city_art.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/field.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../util/format.dart';
import '../draft.dart';

/// 타일 크기(390 기준)
const Size kCityTile = Size(110, 136);
const double kCityArtH = 82;

class CityStep extends StatelessWidget {
  const CityStep({
    super.key,
    required this.draft,
    required this.cityCtl,
    required this.onPick,
    required this.onText,
    required this.onSubmit,
    this.enter = false,
  });

  final Draft draft;
  final TextEditingController cityCtl;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onText;
  final VoidCallback onSubmit;

  /// 마법사 첫 진입(타일 차례 등장)
  final bool enter;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - 20) / 3;
            return Semantics(
              container: true,
              label: '도시',
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < kCities.length; i++)
                    SizedBox(
                      width: w,
                      child: _Enter(
                        play: enter,
                        delay: Stagger.of(i),
                        child: CityTile(
                          city: kCities[i],
                          selected: draft.cityTile == kCities[i],
                          onTap: () => onPick(kCities[i]),
                          index: i,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: T.s6),
        TField(
          label: '다른 도시',
          placeholder: '직접 입력',
          max: 20,
          controller: cityCtl,
          action: TextInputAction.next,
          onChanged: onText,
          onSubmitted: (_) => onSubmit(),
        ),
      ],
    );
  }
}

class CityTile extends StatelessWidget {
  const CityTile({super.key, required this.city, required this.selected, required this.onTap, this.index = 0});
  final String city;
  final bool selected;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final code = cityCode(city);
    final hanja = cityHanja(city);
    final reduce = reduceMotion(context);
    final card = AnimatedContainer(
      duration: reduce ? Duration.zero : Dur.fast,
      curve: Ease.out,
      decoration: BoxDecoration(
        color: c.raised,
        borderRadius: BorderRadius.circular(T.rLg),
        border: Border.all(color: selected ? c.ink : c.line, width: selected ? 2 : 1),
        boxShadow: c.shadow1,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(T.rLg - 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: kCityArtH, width: double.infinity, child: CityArt(city: city, variant: CityVariant.badge)),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(city, style: t.body1.copyWith(fontWeight: FontWeight.w600, color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: code, style: TripinText.tabular(t.caption.copyWith(color: c.text2, fontWeight: FontWeight.w700))),
                      if (hanja != null) ...[
                        const TextSpan(text: ' · '),
                        TextSpan(text: hanja, style: TripinText.ja(t.caption.copyWith(color: c.text2))),
                      ],
                    ]),
                    style: t.caption.copyWith(color: c.text2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: '$city, $code',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        tapHaptic: selected ? null : Haptic.selection,
        button: false,
        child: AnimatedSlide(
          offset: Offset(0, selected ? -3 / kCityTile.height : 0),
          duration: reduce ? Duration.zero : const Duration(milliseconds: 250),
          curve: Ease.springy,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ConstrainedBox(constraints: BoxConstraints(minHeight: kCityTile.height), child: card),
              Positioned(
                top: 6,
                right: 6,
                child: _Check(on: selected),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 고른 타일의 체크 원 22(튀어나옴 Springs.pop)
class _Check extends StatefulWidget {
  const _Check({required this.on});
  final bool on;

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, value: widget.on ? 1 : 0);
  }

  @override
  void didUpdateWidget(_Check old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on) return;
    final reduce = reduceMotion(context);
    if (widget.on) {
      _c.value = 0;
      _c.springTo(1, Springs.pop, reduce: reduce);
    } else {
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = _c.value;
        if (v <= 0) return const SizedBox(width: 22, height: 22);
        return Transform.scale(scale: 0.4 + 0.6 * v, child: child);
      },
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle, border: Border.all(color: c.raised, width: 2)),
        child: Center(child: TripinIcon(TI.check, size: 12, color: c.onInk, stroke: 3)),
      ),
    );
  }
}

/// 첫 진입: 아래 24에서 올라옴(Springs.enter, 차례)
class _Enter extends StatefulWidget {
  const _Enter({required this.play, required this.delay, required this.child});
  final bool play;
  final Duration delay;
  final Widget child;

  @override
  State<_Enter> createState() => _EnterState();
}

class _EnterState extends State<_Enter> with SingleTickerProviderStateMixin {
  static final _curve = SpringCurve(Springs.enter);
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || !widget.play || reduceMotion(context)) return;
    _c = AnimationController(vsync: this, duration: widget.delay + _curve.duration)..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    final total = c.duration!.inMicroseconds;
    final d = widget.delay.inMicroseconds / total;
    final fade = CurvedAnimation(parent: c, curve: Interval(d, (d + 200000 / total).clamp(0.0, 1.0)));
    return AnimatedBuilder(
      animation: c,
      builder: (context, child) {
        final now = c.value * total - widget.delay.inMicroseconds;
        final p = now <= 0 ? 0.0 : _curve.transform((now / _curve.duration.inMicroseconds).clamp(0.0, 1.0));
        return Transform.translate(offset: Offset(0, Move.rise * (1 - p)), child: child);
      },
      child: FadeTransition(opacity: fade, child: widget.child),
    );
  }
}
