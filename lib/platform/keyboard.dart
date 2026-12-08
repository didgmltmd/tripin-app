// 키보드·글 입력 포커스 규칙(앱 전체에서 한 곳). 키보드가 언제 닫히는지와 '지금 글을 쓰는 중'인지를 여기서만 정한다.
// - 라우트가 바뀌면 닫는다: RouteWatch(루트·가지 Navigator 관찰자 — push·pop·remove·replace, go_router의 페이지 바뀜 포함)가
//   releaseTextFocus()를 부른다. 시트·메뉴·확인 시트도 루트 Navigator의 라우트라 닫힐 때 같은 길로 풀린다.
//   (탭 가지 바뀜은 Flutter가 숨는 가지의 포커스를 스스로 옮긴다 — keyboard_focus_test ②가 지킴.)
// - 빈 곳을 누르면 닫는다: Flutter EditableText의 기본 바깥 누름(_EditableTextTapOutsideAction)은 iOS·안드로이드 손가락 누름에서
//   아무것도 하지 않는다(데스크톱·웹·마우스만 포커스를 푼다 — Flutter 3.41). 그래서 앱 공용 입력(field.dart AppEditableText)이
//   onTapOutside에서 포커스를 푼다. 입력에 딸린 버튼(입력칸의 [지우기] · 바닥 행동 줄 CtaBar)은 TextFieldTapRegion으로 '입력 안'이 된다
//   — [시작하기]를 눌러도 키보드가 먼저 내려가 시트가 출렁이지 않고, 실패하면 키보드가 그대로 남는다.
// - 목록을 끌면 닫는다: 앱 ScrollBehavior(TripinScrollBehavior)가 모든 ScrollView·SingleChildScrollView의 기본을 onDrag로 둔다
//   (손으로 끌 때만 — 코드가 하는 스크롤은 그대로. 지도·핀·시트 끌기는 스크롤이 아니라 영향 없음).
// - 폴러의 '입력 중'(userIsTyping): 주 포커스가 글 입력칸이고, 그 칸이 지금 보이는 현재 라우트 안(ModalRoute.isCurrent · TickerMode 켜짐)이며,
//   키보드가 실제로 올라와 있을 때(뷰 viewInsets.bottom > 0)만 true. 다른 라우트·숨은 탭에 포커스가 남았거나 키보드가 내려가 있으면 false.
import 'package:flutter/material.dart' show MaterialScrollBehavior;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// 주 포커스가 글 입력칸(EditableText) 안이면 그 context. 아니면 null.
BuildContext? focusedTextContext() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null || !ctx.mounted) return null;
  try {
    if (ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null) return ctx;
  } on Object {
    // 비활성 요소(옮겨 다는 중)는 조상을 볼 수 없다 — 입력 중이 아닌 것으로
  }
  return null;
}

/// 주 포커스가 글 입력칸인지
bool get textFocused => focusedTextContext() != null;

/// 글 입력 포커스를 풀어 키보드를 닫는다. 주 포커스가 글 입력칸이 아니면(버튼 포커스 등) 건드리지 않는다.
/// 빌드 중이 아니면 바로 적용한다 — Flutter는 포커스 바뀜을 마이크로태스크로 미루는데, async 함수의 return은 기다리던 쪽을
/// 같은 흐름에서 이어 돌리므로(가입 성공 → 시트 닫기 → 다음 화면) 미루면 화면이 먼저 바뀐다(unfocus 후 이동이 깨짐).
/// 빌드 중(Navigator가 페이지 목록을 반영하며 관찰자를 부를 때)에는 적용할 수 없어 Flutter의 마이크로태스크에 맡긴다.
void releaseTextFocus() {
  final node = FocusManager.instance.primaryFocus;
  if (node == null || focusedTextContext() == null) return;
  node.unfocus();
  if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
    FocusManager.instance.applyFocusChangesIfNeeded();
  }
}

/// 공용 입력의 바깥 누름(앱 입력 모두 이것 — 손가락 누름에서도 포커스를 푼다)
void unfocusOnTapOutside(FocusNode node) {
  if (node.hasFocus) node.unfocus();
}

/// 키보드가 실제로 올라와 있는지(뷰 값 — 시트 안은 MediaQuery의 viewInsets를 지우므로 MediaQuery로 보지 않는다)
bool keyboardUp(BuildContext context) {
  final view = context.findAncestorWidgetOfExactType<View>()?.view ?? WidgetsBinding.instance.platformDispatcher.implicitView;
  return (view?.viewInsets.bottom ?? 0) > 0;
}

/// 사용자가 지금 글을 쓰는 중인지(폴러가 이 회차를 건너뛸지). 위 규칙 그대로.
bool userIsTyping() {
  final ctx = focusedTextContext();
  if (ctx == null) return false;
  try {
    final route = ModalRoute.of(ctx);
    if (route != null && !route.isCurrent) return false; // 덮였거나 닫히는 중인 라우트에 남은 포커스
    if (!TickerMode.valuesOf(ctx).enabled) return false; // 숨은 탭 가지 등
    return keyboardUp(ctx);
  } on Object {
    return false;
  }
}

/// 앱 스크롤 동작: 손으로 목록을 끌면 키보드를 닫는다(MaterialApp 기본 동작은 그대로).
class TripinScrollBehavior extends MaterialScrollBehavior {
  const TripinScrollBehavior();

  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(BuildContext context) => ScrollViewKeyboardDismissBehavior.onDrag;
}
