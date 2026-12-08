// 빈 티켓 자리(명세 §6.2-6 TicketSlot, 웹 ui/ticket.tsx TicketSlot) 높이 112: lineStrong 점선 테두리(반경 20, dash 6·6, 같은 홈)
// + plus 24 원 + 글자 body1(+ 보조 caption) + 그루터기의 옅은 바코드. 버튼 하나(누르면 부른 쪽이 새 여행 만들기로).
import 'package:flutter/widgets.dart';

import '../../icons/tripin_icon.dart';
import '../../theme/tripin_colors.dart';
import '../../theme/tripin_text.dart';
import '../../widgets/pressable.dart';
import '../pattern.dart';
import 'ticket_shape.dart';

class TicketSlot extends StatelessWidget {
  const TicketSlot({super.key, this.label = '새 여행 만들기', this.sub, this.onTap});

  final String label;
  final String? sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    const stubW = 96.0;
    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 112),
      child: DecoratedBox(
        decoration: ShapeDecoration(shape: TicketShape(stubWidth: stubW, side: BorderSide(color: c.lineStrong, width: 1.5), dashed: true)),
        child: IntrinsicHeight(
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                            alignment: Alignment.center,
                            child: TripinIcon(TI.plus, size: 24, color: c.text1),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label, style: t.body1.copyWith(color: c.text1)),
                                if (sub != null) Text(sub!, style: t.caption.copyWith(color: c.text2)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: stubW,
                    child: Center(child: Barcode(seedText: label, width: 56, height: 18, color: c.lineStrong)),
                  ),
                ],
              ),
              Positioned.fill(
                child: IgnorePointer(child: CustomPaint(painter: TicketPerforation(stubWidth: stubW, color: c.lineStrong))),
              ),
            ],
          ),
        ),
      ),
    );
    return Pressable(onTap: onTap, scale: 0.98, semanticsLabel: sub == null ? label : '$label, $sub', child: ExcludeSemantics(child: body));
  }
}
