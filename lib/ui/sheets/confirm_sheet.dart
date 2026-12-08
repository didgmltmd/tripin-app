// ConfirmSheet(명세 §5.4): AppSheet와 같은 떠 있는 한 장, 높이 = 내용(제목·보조·버튼 두 개 가로) — 고정 구성이라 출렁이지 않음.
// - onConfirm을 주면 확인 버튼이 loading으로 바뀌어 그 일이 끝난 뒤 닫힌다(§7.0 쓰기 기다림 — 시트를 먼저 닫지 않음).
//   onConfirm이 던지면 시트는 열린 채 버튼이 돌아오고, 오류 토스트 + error 햅틱(조용한 오류는 없음)을 여기서 낸다.
//   성공 햅틱·토스트는 onConfirm 안에서(실행한 쪽이) 낸다.
// - 열릴 때 햅틱 없음(§8.4). 닫기: 바깥 누름·끌기·[취소] → false. 기다리는 동안은 바깥 누름·끌기로 닫히지 않는다.
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/buttons.dart';
import '../widgets/run_action.dart';
import 'app_sheet.dart';

Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  String? sub,
  required String confirm,
  String cancel = '취소',
  bool danger = false,
  Future<void> Function()? onConfirm,
}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  final r = await nav.push<bool>(
    FloatingSheetRoute<bool>(
      height: const SheetHeight.content(),
      backdrop: c.backdrop,
      semanticsLabel: title,
      builder: (context) => ConfirmSheetBody(
        title: title,
        sub: sub,
        confirm: confirm,
        cancel: cancel,
        danger: danger,
        onConfirm: onConfirm,
      ),
    ),
  );
  return r ?? false;
}

/// 확인 시트 안(갤러리·시험이 그대로 그려 볼 수 있게 공개)
class ConfirmSheetBody extends StatefulWidget {
  const ConfirmSheetBody({
    super.key,
    required this.title,
    this.sub,
    required this.confirm,
    this.cancel = '취소',
    this.danger = false,
    this.onConfirm,
  });

  final String title;
  final String? sub;
  final String confirm;
  final String cancel;
  final bool danger;
  final Future<void> Function()? onConfirm;

  @override
  State<ConfirmSheetBody> createState() => _ConfirmSheetBodyState();
}

class _ConfirmSheetBodyState extends State<ConfirmSheetBody> {
  bool _busy = false;

  Future<void> _ok() async {
    final fn = widget.onConfirm;
    if (fn == null) {
      SheetScope.close<bool>(context, true);
      return;
    }
    setState(() => _busy = true);
    try {
      await fn();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      reportActionError(e);
      return;
    }
    if (!mounted) return;
    // 로그아웃처럼 onConfirm이 시트를 이미 모두 닫았으면 아무것도 안 함
    SheetScope.close<bool>(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return PopScope(
      canPop: !_busy,
      child: SheetDragArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(T.s5, T.s6 + T.s1, T.s5, T.s3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(widget.title, style: t.title2.copyWith(color: c.text1))),
              if (widget.sub != null) ...[
                const SizedBox(height: T.s2),
                Text(widget.sub!, style: t.body2.copyWith(color: c.text2)),
              ],
              const SizedBox(height: T.s6),
              Row(
                children: [
                  Expanded(
                    child: TButton(
                      widget.cancel,
                      full: true,
                      tone: TButtonTone.secondary,
                      onPressed: _busy ? null : () => SheetScope.close<bool>(context, false),
                    ),
                  ),
                  const SizedBox(width: T.s2),
                  Expanded(
                    child: TButton(
                      widget.confirm,
                      full: true,
                      tone: widget.danger ? TButtonTone.danger : TButtonTone.primary,
                      loading: _busy,
                      onPressed: _ok,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
