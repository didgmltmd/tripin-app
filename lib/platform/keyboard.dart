// 키보드·글 입력 포커스 규칙(앱 전체에서 한 곳). 키보드가 언제 닫히는지와 '지금 글을 쓰는 중'인지를 여기서만 정한다.
// - 라우트가 바뀌면 닫는다: RouteWatch(루트·가지 Navigator 관찰자 — push·pop·remove·replace, go_router의 페이지 바뀜 포함)가
//   releaseTextFocus()를 부른다. 시트·메뉴·확인 시트도 루트 Navigator의 라우트라 닫힐 때 같은 길로 풀린다.
//   (탭 가지 바뀜은 Flutter가 숨는 가지의 포커스를 스스로 옮긴다 — keyboard_focus_test ②가 지킴.)
// - 빈 곳을 '누르면' 닫는다: Flutter EditableText의 기본 바깥 누름(_EditableTextTapOutsideAction)은 iOS·안드로이드 손가락 누름에서
//   아무것도 하지 않는다(데스크톱·웹·마우스만 포커스를 푼다 — Flutter 3.41). 그래서 앱 공용 입력(field.dart AppEditableText)이 푼다.
//   누름 = 바깥에 손가락을 대고 거의 움직이지 않은 채(kTouchSlop 안) 뗌(OutsideTap). 바깥에서 시작한 끌기(목록 스크롤·시트 끌기)는
//   누름이 아니라 키보드를 그대로 둔다. 입력에 딸린 버튼(입력칸의 [지우기] · 바닥 행동 줄 CtaBar)은 TextFieldTapRegion으로 '입력 안'.
// - 목록을 끌어도 닫지 않는다(스크롤의 키보드 닫기는 Flutter 기본 manual 그대로): 입력이 있는 스크롤은 모두 '키보드를 띄운 채 스크롤'로
//   설계돼 있다 — F1 새 여행(키보드가 올라와 있는 동안 진행·티켓·제목이 본문과 한 스크롤), 로그인·닉네임 시트와 PromptSheet(키보드가
//   있으면 본문만 스크롤), 준비물 칸(이어 적기 중 목록 보기). 끌 때 닫으면 시트 높이·F1 머리 고정이 손가락 아래에서 튄다.
// - 제출 중에도 키보드를 내리지 않는다: 요청 중 입력 잠금은 readOnly가 아니라 글자 바뀜만 거절한다(field.dart — readOnly는 iOS·안드로이드에서
//   입력 연결을 닫아 키보드를 내렸다가, 풀리면 다시 올린다). 시트를 제출하는 입력은 키보드의 [이동]·[완료]도 포커스를 지킨다.
// - 폴러의 '입력 중'(userIsTyping): 주 포커스가 글 입력칸이고, 그 칸이 지금 보이는 현재 라우트 안(ModalRoute.isCurrent · TickerMode 켜짐)이며,
//   키보드가 실제로 올라와 있을 때(뷰 viewInsets.bottom > 0)만 true. 다른 라우트·숨은 탭에 포커스가 남았거나 키보드가 내려가 있으면 false.
//   (판정의 정의일 뿐이다 — 실기기 TestFlight 빌드 2의 '장소 목록이 실시간으로 안 바뀜'의 원인으로 확인된 것은 아니다. 진단: util/diag_log.dart)
import 'package:flutter/gestures.dart' show kTouchSlop;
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

/// 공용 입력의 바깥 누름 기본 동작(앱 입력 모두 — 손가락 누름에서도 포커스를 푼다)
void unfocusOnTapOutside(FocusNode node) {
  if (node.hasFocus) node.unfocus();
}

/// 입력칸 바깥의 '누름'만 골라낸다: 바깥에 댄 손가락을 kTouchSlop 안에서 뗐을 때만 누름.
/// 바깥에서 시작한 끌기(목록 스크롤·시트 끌기)는 누름이 아니다 — 끄는 동안 키보드가 내려가 화면이 튀지 않고,
/// 준비물 칸처럼 바깥 누름에 저장이 걸린 입력이 덜 쓴 글을 저장하지 않는다.
class OutsideTap {
  int? _pointer;
  Offset? _down;

  /// 바깥에 손가락을 댐(EditableText.onTapOutside)
  void down(PointerDownEvent e) {
    _pointer = e.pointer;
    _down = e.position;
  }

  /// 바깥에서 손가락을 뗌(EditableText.onTapUpOutside) — 누름이었는지
  bool up(PointerUpEvent e) {
    final pointer = _pointer;
    final from = _down;
    _pointer = null;
    _down = null;
    if (pointer == null || from == null || pointer != e.pointer) return false;
    return (e.position - from).distance <= kTouchSlop;
  }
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
