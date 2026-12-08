// X 상태 화면(명세 §7 X): StatusPreset page 모드 9종(문구·장면 = 웹 ui/status.tsx, 이동 주소 = kWebToAppPath로 바꾼 앱 경로).
// - 루트 흐름(`/status/:kind`, FlowPage)이라 알약 없음. 바가 없는 화면이라 오프라인 띠는 위 안전 영역 바로 아래.
// - 기본 행동: 이동 주소가 있으면 go(앱 경로). offline·server는 [다시 시도] = 진입 분기 다시(go('/')), codeExpired는 /connect.
// - 장면 루프 하나(EmptyScene이 AmbientLoop로 — 화면 밖·덮임·앱 뒤로 가면 멈춤).
// - 웹 맥락 문구 4곳(unknownRoute·linkExpired·linkInvalid)은 O16 확정 전까지 웹 그대로.
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../copy/copy.dart' show kRetryLabel;
import '../../copy/status_copy.dart';
import '../../data/providers.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';

/// 경로 글자(`/status/<kind>`) → 종류(모르면 unknownRoute)
StatusKind statusKindOf(String? wire) {
  for (final k in StatusKind.values) {
    if (k.name == wire) return k;
  }
  return StatusKind.unknownRoute;
}

/// 상태 화면 주소
String statusPath(StatusKind kind) => '/status/${kind.name}';

class StatusScreen extends ConsumerWidget {
  const StatusScreen({super.key, required this.kind, this.onRetry});

  final StatusKind kind;

  /// offline·server의 [다시 시도](없으면 진입 분기 다시 — go('/'))
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final loggedIn = ref.watch(sessionProvider.select((s) => s.signedIn));
    final mq = MediaQuery.of(context);
    StatusAction? action;
    switch (kind) {
      case StatusKind.offline:
      case StatusKind.server:
        action = StatusAction(kRetryLabel, onRetry ?? () => GoRouter.of(context).go('/'));
      case StatusKind.codeExpired:
        action = StatusAction(statusCopy(kind).actionLabel, () => GoRouter.of(context).go('/connect'));
      default:
        action = null; // StatusPreset이 이동 주소(앱 경로)로 go
    }
    return ToastAnchor(
      bottom: mq.padding.bottom + 56 + 24 + 8,
      child: Scaffold(
        backgroundColor: c.bg,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.only(top: mq.padding.top),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: StatusPreset(kind, action: action, loggedIn: loggedIn),
                ),
              ),
            ),
            // 바가 없는 화면: 위 안전 영역 바로 아래
            Positioned(top: mq.padding.top, left: 0, right: 0, child: const OfflineBand()),
          ],
        ),
      ),
    );
  }
}
