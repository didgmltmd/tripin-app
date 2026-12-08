// 쓰기 동작을 부르는 화면 쪽 도우미(명세 §4.8): 토스트·햅틱은 actions가 아니라 부른 화면이 낸다.
//   final ok = await runAction(context, () => ref.read(actionsProvider).toggleCheck(id, item), success: '…', busy: _busy);
// - 성공: success 글자가 있으면 토스트(success 톤) + successHaptic(기본 Haptic.success, null이면 울리지 않음).
// - 실패(ApiError): 조용한 오류(화면을 떠남·로그인 시트를 닫음)면 아무것도 안 하고, 아니면 토스트(errorText, error 톤) + Haptics.error.
//   그 밖의 예외는 다시 던진다(코드 버그를 숨기지 않음).
// - busy를 넘기면 요청 동안 true — 누른 버튼의 기다림 모양(TButton(loading:))을 이것으로 켠다(§7.0 쓰기 기다림).
// - 값이 필요하면 바깥 변수에 담는다: `int? id; await runAction(ctx, () async { id = await actions.createTrip(d); });`
import 'package:flutter/widgets.dart';

import '../../data/api/api_error.dart';
import '../../platform/haptics.dart';
import 'toast.dart';

/// 성공하면 true, 실패(ApiError)면 false.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() fn, {
  String? success,
  ValueNotifier<bool>? busy,
  Haptic? successHaptic = Haptic.success,
}) async {
  if (busy != null) {
    if (busy.value) return false; // 이미 기다리는 중(두 번 누름)
    busy.value = true;
  }
  try {
    await fn();
    if (success != null) toast(success, tone: ToastTone.success);
    if (successHaptic != null) Haptics.fire(successHaptic);
    return true;
  } on ApiError catch (e) {
    if (!isQuietError(e)) {
      toast(errorText(e), tone: ToastTone.error);
      Haptics.error();
    }
    return false;
  } finally {
    busy?.value = false;
  }
}

/// 실패를 화면에 알린다(토스트 + error 햅틱). 조용한 오류는 무시.
void reportActionError(Object e) {
  if (isQuietError(e)) return;
  toast(errorText(e), tone: ToastTone.error);
  Haptics.error();
}
