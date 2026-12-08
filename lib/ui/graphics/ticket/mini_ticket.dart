// 작은 티켓(명세 §6.2-6 MiniTicket) 높이 80: 왼쪽 CityArt badge 56(반경 12) → 코드 'ICN ┈ TYO' caption 800 → 제목 body1 1줄
// → 오른쪽 그루터기 72: D-day caption 700 또는 담김 도장 28. P5 여행 고르기·R2 등에서 쓴다.
import 'package:flutter/widgets.dart';

import '../../../data/models/trip.dart' show Trip;
import '../../../util/format.dart';
import '../../theme/tripin_colors.dart';
import '../../theme/tripin_text.dart';
import '../../widgets/pressable.dart';
import '../city/city_art.dart';
import '../passport_stamp.dart';
import '../route_line.dart';
import 'ticket_shape.dart';

class MiniTicket extends StatelessWidget {
  const MiniTicket({super.key, required this.trip, this.added = false, this.onTap, this.today});

  final Trip trip;

  /// 이미 담김(그루터기에 '담김' 도장 28)
  final bool added;
  final VoidCallback? onTap;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    const stubW = 72.0;
    final dd = dday(trip.startDate, trip.endDate, today: today);
    final ddText = switch (dd.kind) {
      DDayKind.before => 'D-${dd.n}',
      DDayKind.during => '여행 중',
      DDayKind.after => '다녀옴',
      DDayKind.none => '날짜 미정',
    };
    final codeStyle = TripinText.tabular(t.caption.copyWith(fontWeight: FontWeight.w800, letterSpacing: 13 * 0.06, color: c.text2));
    final shape = TicketShape(stubWidth: stubW, radius: 16, notch: 7, side: c.isDark ? BorderSide(color: c.line) : BorderSide.none);
    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 80),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: c.raised, shape: shape, shadows: c.shadow1),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: TicketShape(stubWidth: stubW, radius: 16, notch: 7)),
          child: IntrinsicHeight(
            child: Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox.square(dimension: 56, child: CityArt(city: trip.city, variant: CityVariant.badge)),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12, top: 12, bottom: 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(kHomeCode, style: codeStyle),
                                SizedBox(
                                  width: 22,
                                  height: 10,
                                  child: CustomPaint(
                                    painter: RoutePainter(points: const [Offset(5, 5), Offset(17, 5)], color: c.accent, curve: 0, width: 2),
                                  ),
                                ),
                                Text(cityCode(trip.city), style: codeStyle),
                              ],
                            ),
                            Text(trip.title, style: t.body1.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: stubW,
                      color: c.surface,
                      alignment: Alignment.center,
                      child: added
                          ? const PassportStamp(text: '담김', mark: StampMark.check, size: 28, decorative: true)
                          : Text(ddText, style: TripinText.tabular(t.caption.copyWith(fontWeight: FontWeight.w700, color: dd.kind == DDayKind.before ? c.accentText : c.text2))),
                    ),
                  ],
                ),
                Positioned.fill(
                  child: IgnorePointer(child: CustomPaint(painter: TicketPerforation(stubWidth: stubW, color: c.lineStrong, notch: 7))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final label = '${trip.title}, ${added ? '담김' : ddText}';
    if (onTap == null) return Semantics(label: label, excludeSemantics: true, child: body);
    return Pressable(onTap: onTap, scale: 0.98, semanticsLabel: label, child: ExcludeSemantics(child: body));
  }
}
