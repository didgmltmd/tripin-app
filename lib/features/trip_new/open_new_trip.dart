// F1 새 여행 열기(명세 §5.2·§5.7·§7 F1). 서명은 바꾸지 않는다.
// 루트 Navigator에 PillGrowRoute(from: 누른 사각 — 알약 + 에서 열면 T.pillRect, 반경 32 / 그 밖 버튼·슬롯은 반경 28).
// 로그아웃이면 requireLogin(create) 뒤 1단계부터(닫으면 열지 않음).
// 만들기가 끝나면 showDone(context, DoneState.created(...), base: '/trips/<id>') — showDone이 /done 첫 프레임 뒤 F1을 뺀다(§5.2).
import 'package:flutter/widgets.dart';

import '../../ui/routes/pill_grow_route.dart';
import '../../ui/theme/tokens.dart';
import '../auth/require_login.dart';
import 'new_trip_screen.dart';

Future<void> openNewTrip(BuildContext context, {int? addSaveId, Rect? from, VoidCallback? onCancelAtFirst}) async {
  final user = await requireLogin(context, LoginReason.create);
  if (user == null || !context.mounted) return;
  final nav = Navigator.of(context, rootNavigator: true);
  final pill = T.pillRect(context);
  final rect = from ?? pill;
  final fromPill = (rect.top - pill.top).abs() < 1 && (rect.height - pill.height).abs() < 1;
  return nav.push<void>(
    PillGrowRoute<void>(
      from: rect,
      fromRadius: fromPill ? T.rPill : T.rCta,
      builder: (_) => NewTripScreen(addSaveId: addSaveId, onCancelAtFirst: onCancelAtFirst),
    ),
  );
}
