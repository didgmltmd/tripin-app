// 로그인이 필요한 곳(명세 §5.8, 웹 login-sheet.tsx requireLogin).
//   Future<User?> requireLogin(BuildContext context, LoginReason reason, {Rect? from})  — from: 시트가 자라날 버튼 사각
// - 로그인돼 있으면 바로 user(단 expired는 서버 세션이 끊긴 것이라 언제나 시트를 연다).
// - 아니면 A2 시트 → 가입되면 user, 닫으면 null. 같은 때 두 곳이 부르면 시트 하나를 함께 기다린다(처음 이유의 제목 유지).
// - 제목·보조는 웹 loginTitle(reason, noSocial: true)·loginSub 그대로(앱은 소셜이 없음).
// - LoginReason은 lib/copy/login_copy.dart에 정의(ApiClient가 401 다시 로그인에 씀) — 여기서 다시 내보낸다.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/login_copy.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'login_sheet.dart';

export '../../copy/login_copy.dart' show LoginReason;

Future<User?>? _pending;
NavigatorState? _pendingNav;

/// 로그인 시트가 지금 열려 있는지(시험·딥링크용)
bool get loginSheetOpen => _pending != null && (_pendingNav?.mounted ?? false);

Future<User?> requireLogin(BuildContext context, LoginReason reason, {Rect? from}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final user = container.read(sessionProvider).user;
  if (reason != LoginReason.expired && user != null) return Future.value(user);
  final running = _pending;
  // 시트를 띄운 Navigator가 사라졌으면(앱을 새로 띄움) 그 기다림은 버린다
  if (running != null && (_pendingNav?.mounted ?? false)) return running;
  _pendingNav = Navigator.of(context, rootNavigator: true);
  final f = showLoginSheet(context, reason, from: from);
  late final Future<User?> tracked;
  tracked = f.whenComplete(() {
    if (identical(_pending, tracked)) {
      _pending = null;
      _pendingNav = null;
    }
  });
  _pending = tracked;
  return tracked;
}
