// 저장 맥락 끝 카드(명세 §7 V1 맥락 표): '릴스 {n}개를 다 봤어요' + [릴스 더 보내기](→ showHowtoSheet(from: 버튼 사각), P6).
// 검정 바탕 위 가운데. 장식은 모티프(브랜드 핀 + 점선 루트)만.
import 'package:flutter/widgets.dart';

import '../../ui/graphics/pins.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../places/howto_sheet.dart';

class SaveEndCard extends StatefulWidget {
  const SaveEndCard({super.key, required this.count});
  final int count;

  @override
  State<SaveEndCard> createState() => _SaveEndCardState();
}

class _SaveEndCardState extends State<SaveEndCard> {
  final GlobalKey _btn = GlobalKey();

  void _more() {
    final box = _btn.currentContext?.findRenderObject();
    final rect = box is RenderBox && box.attached ? box.localToGlobal(Offset.zero) & box.size : null;
    showHowtoSheet(context, from: rect);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return ColoredBox(
      color: c.viewerBg,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.s10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: SizedBox(
                    width: 160,
                    height: 72,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: RouteLine(
                            points: const [Offset(16, 60), Offset(80, 30), Offset(144, 52)],
                            dash: RouteDash.dot,
                            width: 3,
                            color: c.onViewer2,
                            ends: true,
                          ),
                        ),
                        const Positioned(left: 64, top: -8, child: PinGlyph(kind: PinKind.brand, size: 32)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: T.s6),
                Semantics(
                  header: true,
                  child: Text(
                    '릴스 ${widget.count}개를 다 봤어요',
                    style: t.title2.copyWith(color: c.onScrim),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: T.s6),
                KeyedSubtree(
                  key: _btn,
                  child: TButton('릴스 더 보내기', icon: TI.send, tone: TButtonTone.secondary, onPressed: _more),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
