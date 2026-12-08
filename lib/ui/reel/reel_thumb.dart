// 작은 세로 썸네일(명세 §6.2-3 ReelThumb, 웹 ReelThumb): s 32×57 · m 48×85 · l 64×114, 반경 = 폭 × 0.18.
// 첫 프레임 사진 또는 종류 색 + 무늬(글자 없음) + 가운데 재생 삼각형 12(scrim 원 22, s는 10·18). 장식(이름은 행이 말함).
import 'package:flutter/widgets.dart';

import '../../data/models/save.dart';
import '../icons/tripin_icon.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import 'reel_card.dart' show PosterFace;
import 'reel_state.dart';
import 'session_image.dart';

enum ThumbSize { s, m, l }

Size thumbSizeOf(ThumbSize s) => switch (s) {
      ThumbSize.s => T.thumbS,
      ThumbSize.m => T.thumbM,
      ThumbSize.l => T.thumbL,
    };

class ReelThumb extends StatefulWidget {
  const ReelThumb({super.key, required this.save, this.size = ThumbSize.m, this.heroTag, this.alt});

  final Save save;
  final ThumbSize size;
  final String? heroTag;

  /// 번갈이 톤(없으면 캐시 규칙)
  final bool? alt;

  @override
  State<ReelThumb> createState() => _ReelThumbState();
}

class _ReelThumbState extends State<ReelThumb> {
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final sz = thumbSizeOf(widget.size);
    final frame = widget.save.frames.isEmpty ? null : widget.save.frames.first;
    final showPhoto = frame != null && !_failed && !SessionImage.recentlyFailed(frame);
    final alt = widget.alt ?? posterAlt(widget.save.id, peekMySaves(context));
    final play = widget.size == ThumbSize.s ? 18.0 : 22.0;
    Widget body = ClipRRect(
      borderRadius: BorderRadius.circular(sz.width * 0.18),
      child: SizedBox.fromSize(
        size: sz,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PosterFace(save: widget.save, alt: alt),
            if (showPhoto)
              DecoratedBox(
                decoration: BoxDecoration(
                  image: DecorationImage(
                    image: SessionImage(frame, width: sz.width, dpr: MediaQuery.devicePixelRatioOf(context)),
                    fit: BoxFit.cover,
                    // 캐시에 실패가 이미 있으면 그리는 중에 동기로 불린다 → 다음 프레임에 바꾼다('Build scheduled during frame' 방지, I 통합)
                    onError: (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && !_failed) setState(() => _failed = true);
                    }),
                  ),
                ),
              ),
            Center(
              child: Container(
                width: play,
                height: play,
                padding: const EdgeInsets.only(left: 1),
                decoration: BoxDecoration(color: c.scrim, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: TripinIcon(TI.play, size: widget.size == ThumbSize.s ? 10 : 12, color: c.onScrim, filled: true),
              ),
            ),
          ],
        ),
      ),
    );
    final tag = widget.heroTag;
    if (tag != null) body = Hero(tag: tag, transitionOnUserGestures: true, child: body);
    return ExcludeSemantics(child: RepaintBoundary(child: body));
  }
}
