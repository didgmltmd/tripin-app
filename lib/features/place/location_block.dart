// V2 위치 블록 350×160(명세 §7 V2 '위치 블록', 웹 place-body.tsx LocationBlock 상태 7가지·문구 그대로).
// 상태가 바뀌어도 높이 160(최소 높이 — 글자가 커지면 아래로만 늘어남).
//  찾음 = StaticMap(점 하나, 확대 15 — 누르면 ctx.openMap) / 찾는 중 / 다시 찾는 중 / 맞나요?(canEdit) / 못 찾음(canEdit)
//  / 남의 저장(fixerText) / 장소 없음(canEdit면 '장소가 있다면 이름 적기').
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/map/map_point.dart';
import '../../ui/map/static_map.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart' show WaitDots;
import '../../ui/widgets/toast.dart';
import '../../util/format.dart' show fixerText;
import '../places/filters.dart' show hasCoords;
import 'place_sheets.dart';

/// 위치 블록 높이
const double kLocationBlockH = 160;

class LocationBlock extends ConsumerWidget {
  const LocationBlock({
    super.key,
    required this.save,
    required this.canEdit,
    required this.relocating,
    required this.addedBy,
    required this.mine,
    required this.readonly,
    this.onMap,
  });

  final Save save;
  final bool canEdit;
  final bool relocating;
  final String? addedBy;
  final MySave mine;
  final bool readonly;

  /// 지도 누름(찾음일 때) — 사각을 넘김
  final ValueChanged<Rect>? onMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final p = save.place;
    String state;
    Widget content;
    if (relocating) {
      state = 'relocating';
      content = const _Waiting('위치를 다시 찾는 중이에요');
    } else if (p.status == PlaceStatus.analyzing) {
      state = 'analyzing';
      content = const _Waiting('장소를 찾고 있어요');
    } else if (p.status == PlaceStatus.notPlace) {
      state = 'not-place';
      content = _Box(
        children: [
          TripinIcon(TI.reel, size: 28, color: c.text3),
          const SizedBox(height: T.s2),
          Text('장소가 없는 릴스예요', style: t.body2.copyWith(color: c.text2), textAlign: TextAlign.center),
          if (canEdit) ...[
            const SizedBox(height: T.s2),
            TButton('장소가 있다면 이름 적기', size: TButtonSize.s, tone: TButtonTone.tertiary, onPressed: () => renamePlace(context, save)),
          ],
        ],
      );
    } else if (p.status == PlaceStatus.found && hasCoords(save)) {
      state = 'map';
      content = Builder(
        builder: (bctx) => StaticMap(
          points: [MapPoint(id: save.id, lat: p.lat!, lng: p.lng!, category: p.category, photo: save.frames.isEmpty ? null : save.frames.first, title: save.title)],
          height: kLocationBlockH,
          zoom: 15,
          radius: T.rXl,
          semanticsLabel: '${save.title} 위치',
          onTap: onMap == null
              ? null
              : () {
                  final box = bctx.findRenderObject();
                  if (box is RenderBox && box.attached) onMap!(box.localToGlobal(Offset.zero) & box.size);
                },
        ),
      );
    } else {
      state = 'no-location';
      final guess = save.placeGuess?.trim();
      if (canEdit && guess != null && guess.isNotEmpty && (save.placeConfirmed ?? '').isEmpty) {
        content = _Box(
          children: [
            Text('‘$guess’ 맞나요?', style: t.body2Strong.copyWith(color: c.text1), textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text('맞으면 이 이름으로 다시 찾아볼게요', style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center),
            const SizedBox(height: T.s3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _GuessButton(save: save, guess: guess),
                const SizedBox(width: T.s2),
                TButton('이름 고치기', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => renamePlace(context, save)),
              ],
            ),
          ],
        );
      } else {
        content = _Box(
          children: [
            TripinIcon(TI.warning, size: 24, color: c.warning),
            const SizedBox(height: T.s2),
            Text('위치를 못 찾았어요', style: t.body2Strong.copyWith(color: c.text1), textAlign: TextAlign.center),
            if (canEdit) ...[
              const SizedBox(height: 2),
              Text('이름을 고치면 다시 찾아볼게요', style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center),
              const SizedBox(height: T.s3),
              TButton('이름 고치기', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => renamePlace(context, save)),
            ] else if (!readonly && mine != MySave.unknown) ...[
              const SizedBox(height: 2),
              Text(fixerText(addedBy), style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center),
            ],
          ],
        );
      }
    }
    return Semantics(
      container: true,
      child: ConstrainedBox(
        key: ValueKey('loc:$state'),
        constraints: const BoxConstraints(minHeight: kLocationBlockH),
        child: content,
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return _Box(
      children: [
        WaitDots(color: c.text3),
        const SizedBox(height: T.s3),
        Text(text, style: t.body2.copyWith(color: c.text2), textAlign: TextAlign.center),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: kLocationBlockH),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s4),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rXl)),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _GuessButton extends StatefulWidget {
  const _GuessButton({required this.save, required this.guess});
  final Save save;
  final String guess;

  @override
  State<_GuessButton> createState() => _GuessButtonState();
}

class _GuessButtonState extends State<_GuessButton> {
  final ValueNotifier<bool> _busy = ValueNotifier(false);

  @override
  void dispose() {
    _busy.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await runAction(
      context,
      () => container.read(actionsProvider).confirmPlace(widget.save.id, widget.guess),
      busy: _busy,
      successHaptic: Haptic.light,
    );
    if (ok) toast('‘${widget.guess}’ 이름으로 다시 찾아볼게요');
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: _busy,
        builder: (context, busy, _) => TButton('맞아요', size: TButtonSize.s, loading: busy, onPressed: _go),
      );
}
