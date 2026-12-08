// F1 3단계 속도·숙소(명세 §7 F1, 웹 steps.tsx StepPace): '일정 속도' + 속도 카드 3(라디오 — 각 카드 안 작은 루트에 정류장 3·4·6,
// 고른 카드는 주홍 루트) + '숙소(선택)' 입력(도움 '하루 동선이 숙소에서 출발해요'). 고름 = selection(값을 고름).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../platform/haptics.dart';
import '../../../ui/graphics/route_line.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/field.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../util/format.dart';
import '../draft.dart';

class PaceStep extends StatelessWidget {
  const PaceStep({super.key, required this.pace, required this.onPace, required this.lodgingCtl, required this.onLodging, required this.onSubmit});

  final String pace;
  final ValueChanged<String> onPace;
  final TextEditingController lodgingCtl;
  final ValueChanged<String> onLodging;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(header: true, child: Text('일정 속도', style: t.body2Strong.copyWith(color: c.text1))),
          ),
        ),
        Semantics(
          container: true,
          label: '일정 속도',
          child: Column(
            children: [
              for (var i = 0; i < kPaces.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                PaceCard(pace: kPaces[i], selected: pace == kPaces[i], onTap: () => onPace(kPaces[i])),
              ],
            ],
          ),
        ),
        const SizedBox(height: T.s6),
        TField(
          label: '숙소(선택)',
          placeholder: '숙소 이름이나 동네',
          help: '하루 동선이 숙소에서 출발해요',
          max: 80,
          controller: lodgingCtl,
          action: TextInputAction.next,
          onChanged: onLodging,
          onSubmitted: (_) => onSubmit(),
        ),
      ],
    );
  }
}

class PaceCard extends StatelessWidget {
  const PaceCard({super.key, required this.pace, required this.selected, required this.onTap});
  final String pace;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final info = paceInfo(pace);
    final reduce = reduceMotion(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: '${info.label}, 하루 ${info.perDay}곳쯤 다녀요',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        tapHaptic: selected ? null : Haptic.selection,
        scale: 0.98,
        button: false,
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : Dur.fast,
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s3),
          decoration: BoxDecoration(
            color: c.raised,
            borderRadius: BorderRadius.circular(T.rLg),
            border: Border.all(color: selected ? c.ink : c.line, width: selected ? 2 : 1),
            boxShadow: c.shadow1,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                height: 22,
                child: CustomPaint(painter: _PaceRoutePainter(n: info.perDay, color: selected ? c.accent : c.lineStrong, stop: selected ? c.accent : c.text3)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.label, style: t.body1.copyWith(fontWeight: FontWeight.w600, color: c.text1)),
                    Text('하루 ${info.perDay}곳쯤 다녀요', style: t.caption.copyWith(color: c.text2)),
                  ],
                ),
              ),
              _Radio(on: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return AnimatedContainer(
      duration: reduceMotion(context) ? Duration.zero : Dur.fast,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: on ? c.ink : c.lineStrong, width: on ? 7 : 2),
        color: c.raised,
      ),
    );
  }
}

/// 하루 동선 그림: n곳 정류장이 찍힌 작은 루트(웹 PaceRoute — 64×22, 지그재그 y 15·7)
class _PaceRoutePainter extends CustomPainter {
  _PaceRoutePainter({required this.n, required this.color, required this.stop});
  final int n;
  final Color color, stop;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 64.0, pad = 5.0;
    final pts = [
      for (var i = 0; i < n; i++) Offset(((pad + ((w - 2 * pad) * i) / (n - 1)) * 10).round() / 10, i.isOdd ? 7 : 15),
    ];
    RoutePainter(points: pts, color: color, curve: 0, width: 2, dash: RouteDash.solid).paint(canvas, size);
    final p = Paint()..color = stop;
    for (final o in pts) {
      canvas.drawCircle(o, 2.6, p);
    }
  }

  @override
  bool shouldRepaint(_PaceRoutePainter old) => old.n != n || old.color != color || old.stop != stop;
}
