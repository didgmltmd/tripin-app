// V2 장소 면 바닥 고정 줄(명세 §7 V2 '바닥 줄', 웹 place-body.tsx SaveFoot 그대로).
// 저장 맥락은 언제나 두 줄(caption 18 + 8 + L 56) — 상태가 바뀌어도 높이가 같다.
//  - 장소 없음: '장소를 찾으면 여행에 담을 수 있어요' + [여행에 담기] 흐림(누르면 warning만)
//  - 안 담김: '아직 여행에 안 담았어요' + [여행에 담기](L primary → P5, SM3 핀은 버튼 가운데에서)
//  - 담김: '{여행 이름}에 담겨 있어요 ›'(여러 개면 '{이름} 외 n개 여행에 담겨 있어요', → 장소 탭 가지에 여행 상세 push)
//    + [다른 여행에도 담기](L secondary) / 모든 여행에 담김이면 [새 여행 만들어 담기](→ openNewTrip(addSaveId, from: 버튼 사각))
// 읽기 전용: '옮기고 나면 여행에 담을 수 있어요' 한 줄.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/pressable.dart';
import '../trip/trip_screen.dart' show openTripScreen;
import '../trip_new/open_new_trip.dart';
import 'place_sheets.dart';

/// 바닥 줄 몸통 높이(위 12 + caption 18 + 8 + L 56 + 아래 12, 아래 안전 영역 별도)
const double kFaceBottomBody = 12 + 18 + 8 + 56 + 12;

Rect? _rectOf(GlobalKey k) {
  final box = k.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// 바닥 줄 틀(위 1pt 선, 불투명 bg, 아래 안전 영역)
class FaceBottomFrame extends StatelessWidget {
  const FaceBottomFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.line))),
      child: Padding(
        padding: EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s3 + MediaQuery.paddingOf(context).bottom),
        child: child,
      ),
    );
  }
}

class SaveBottomBar extends ConsumerStatefulWidget {
  const SaveBottomBar({super.key, required this.save});
  final Save save;

  @override
  ConsumerState<SaveBottomBar> createState() => _SaveBottomBarState();
}

class _SaveBottomBarState extends ConsumerState<SaveBottomBar> {
  final GlobalKey _btn = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final save = widget.save;
    final trips = ref.watch(tripsProvider).data;
    final ids = save.tripIds ?? const <int>[];
    Widget note;
    Widget button;
    final noteStyle = t.caption.copyWith(color: c.text2);
    if (save.place.status == PlaceStatus.notPlace) {
      note = Text('장소를 찾으면 여행에 담을 수 있어요', style: noteStyle, maxLines: 1, overflow: TextOverflow.ellipsis);
      button = Opacity(
        opacity: 0.4,
        child: TButton('여행에 담기', full: true, onPressed: () => Haptics.warning()),
      );
    } else if (ids.isEmpty) {
      note = Text('아직 여행에 안 담았어요', style: noteStyle, maxLines: 1, overflow: TextOverflow.ellipsis);
      button = TButton('여행에 담기', full: true, onPressed: () => startAddToTrip(context, save, fromKey: _btn));
    } else {
      final first = trips?.where((x) => x.id == ids.first).firstOrNull;
      if (first == null) {
        note = Text('여행 ${ids.length}개에 담겨 있어요', style: noteStyle, maxLines: 1, overflow: TextOverflow.ellipsis);
      } else {
        final rest = ids.length > 1 ? ' 외 ${ids.length - 1}개 여행에 담겨 있어요' : '에 담겨 있어요';
        note = Pressable(
          onTap: () => openTripScreen(context, first.id, seed: first),
          scale: 1,
          semanticsLabel: '${first.title}$rest',
          child: ExcludeSemantics(
            child: Row(
              children: [
                Flexible(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: first.title, style: t.captionStrong.copyWith(color: c.text1)),
                      TextSpan(text: rest),
                    ]),
                    style: noteStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TripinIcon(TI.chevronRight, size: 16, color: c.text2),
              ],
            ),
          ),
        );
      }
      final all = trips != null && trips.isNotEmpty && trips.every((x) => ids.contains(x.id));
      button = all
          ? TButton(
              '새 여행 만들어 담기',
              full: true,
              tone: TButtonTone.secondary,
              onPressed: () => openNewTrip(context, addSaveId: save.id, from: _rectOf(_btn)),
            )
          : TButton('다른 여행에도 담기', full: true, tone: TButtonTone.secondary, onPressed: () => startAddToTrip(context, save, fromKey: _btn));
    }
    return FaceBottomFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(constraints: const BoxConstraints(minHeight: 18), child: Align(alignment: Alignment.centerLeft, child: note)),
          const SizedBox(height: T.s2),
          KeyedSubtree(key: _btn, child: button),
        ],
      ),
    );
  }
}

class ReadonlyBottomBar extends StatelessWidget {
  const ReadonlyBottomBar({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return FaceBottomFrame(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 18 + T.s2 + 56),
        child: Center(child: Text('옮기고 나면 여행에 담을 수 있어요', style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center)),
      ),
    );
  }
}
