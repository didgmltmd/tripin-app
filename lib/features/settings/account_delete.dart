// 계정 삭제 2단 확인(명세 §7 A1 계정 삭제 · 로드맵 주인 결정 '닉네임 다시 입력 2단 확인').
// 백엔드 계정 삭제 API(이슈 #4, DELETE /me {confirmNickname})가 생기기 전까지 설정의 '계정 삭제'는 준비 중 줄이다.
// 이 흐름은 그 자리만 마련해 둔 것 — API가 생기면 settings_spec.dart의 계정 삭제 줄을 위험 동작 줄로 바꾸고 delete에 삭제 호출을 넣는다.
// ① ConfirmSheet '계정을 지울까요?' / '저장한 장소와 여행 기록이 모두 사라지고 되돌릴 수 없어요.' [계속](danger) [취소]
// ② PromptSheet '닉네임을 한 번 더 입력해 주세요' [계정 삭제] — 지금 닉네임과 다르면 입력칸 오류 '닉네임이 맞지 않아요'(+ 흔들림·error 햅틱, TField)
//    같으면 delete(닉네임) 기다림(버튼 loading, 시트를 먼저 닫지 않음). 서버가 400으로 거절해도 같은 입력칸 오류.
//    성공 뒤 정리(키체인 sid·디스크 캐시 → 온보딩 + 토스트)는 delete 쪽(로그아웃과 같은 길)이 한다.
import 'package:flutter/widgets.dart';

import '../../data/api/api_error.dart';
import '../../ui/sheets/confirm_sheet.dart';
import '../../ui/sheets/prompt_sheet.dart';
import 'settings_copy.dart';

/// 2단 확인 뒤 delete(입력한 닉네임). 지웠으면 true, 어느 단계에서든 그만두면 false.
Future<bool> confirmAccountDelete(
  BuildContext context, {
  required String nickname,
  required Future<void> Function(String confirmNickname) delete,
}) async {
  final go = await showConfirmSheet(context, title: kDeleteTitle, sub: kDeleteSub, confirm: kDeleteContinue, danger: true);
  if (!go || !context.mounted) return false;
  final typed = await showPromptSheet(
    context,
    title: kDeleteNickTitle,
    sub: deleteNickSub(nickname),
    label: kDeleteNickLabel,
    max: 20,
    confirm: kDeleteConfirm,
    onSubmit: (v) async {
      // 서버(DELETE /me)도 같은 검사를 하지만, 틀린 입력은 요청 없이 같은 모양(입력칸 오류)으로 돌려준다
      if (v != nickname.trim()) {
        throw const ApiError(400, ApiCode.badRequest, kDeleteNickMismatch, {'error': kDeleteNickMismatch});
      }
      await delete(v);
    },
  );
  return typed != null;
}
