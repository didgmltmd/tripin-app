// 오프라인 띠(명세 §6.1 OfflineBand): 36, warningSoft 바탕, offline 아이콘 16 warning + caption '인터넷 연결이 끊겼어요', IgnorePointer.
// 자리 = 지금 화면의 위 바 바로 아래(LargeTitleScaffold·TopBar가 스스로 붙인다). 바 밑에서 내려옴(250ms Springs.enter, 바 아랫변에서 잘림),
// 다시 연결되면 접힌다('다시 연결됐어요' 토스트는 앱이 — F-c). 띠가 있는 동안 스크롤 화면은 OfflineBand.inset(36)을 맨 위 여백에 더한다.
// 오프라인 신호: 가까운 OfflineScope(앱 builder가 둠) → 없으면 Riverpod offlineProvider(바뀜 구독 없이 한 번 읽음) → 그것도 없으면 온라인.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/copy.dart' show kErrorInlineOfflineTitle;
import '../../data/providers.dart' show offlineProvider;
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

/// 오프라인 상태를 아래로 알린다(앱 builder가 `OfflineScope(offline: ref.read(offlineProvider), child: …)`로 둔다).
class OfflineScope extends InheritedNotifier<ValueListenable<bool>> {
  const OfflineScope({super.key, required ValueListenable<bool> offline, required super.child}) : super(notifier: offline);

  /// 지금 오프라인인지(의존 등록 — 바뀌면 다시 그림)
  static bool of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<OfflineScope>();
    if (s != null) return s.notifier?.value ?? false;
    return _fromRiverpod(context)?.value ?? false;
  }

  /// 오프라인 신호(구독용)
  static ValueListenable<bool>? listenableOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OfflineScope>()?.notifier ?? _fromRiverpod(context);
}

ValueListenable<bool>? _fromRiverpod(BuildContext context) {
  if (context.getElementForInheritedWidgetOfExactType<UncontrolledProviderScope>() == null) return null;
  try {
    return ProviderScope.containerOf(context, listen: false).read(offlineProvider);
  } catch (_) {
    return null;
  }
}

class OfflineBand extends StatefulWidget {
  const OfflineBand({super.key});

  /// 띠 높이
  static const double height = T.offline;

  /// 스크롤 화면 맨 위 여백에 더할 값(0 또는 36)
  static double inset(BuildContext context) => OfflineScope.of(context) ? height : 0;

  @override
  State<OfflineBand> createState() => _OfflineBandState();
}

class _OfflineBandState extends State<OfflineBand> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Dur.base);
  bool? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final off = OfflineScope.of(context);
    if (_shown == off) return;
    final first = _shown == null;
    _shown = off;
    final reduce = reduceMotion(context);
    if (first || reduce) {
      _c.value = off ? 1 : 0;
    } else if (off) {
      _c.springTo(1, Springs.enter);
    } else {
      _c.animateTo(0, duration: Dur.base, curve: Ease.out);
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
    final t = TripinText.of(context);
    final band = Container(
      height: OfflineBand.height,
      color: c.warningSoft,
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TripinIcon(TI.offline, size: 16, color: c.warning),
          const SizedBox(width: T.s2),
          Flexible(child: Text(kErrorInlineOfflineTitle, style: t.caption.copyWith(color: c.warning), maxLines: 1)),
        ],
      ),
    );
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          if (_c.value <= 0) return const SizedBox(height: 0, width: double.infinity);
          return ClipRect(
            child: SizedBox(
              height: OfflineBand.height,
              child: Transform.translate(offset: Offset(0, -OfflineBand.height * (1 - _c.value.clamp(0.0, 1.0))), child: child),
            ),
          );
        },
        child: Semantics(liveRegion: true, child: band),
      ),
    );
  }
}
