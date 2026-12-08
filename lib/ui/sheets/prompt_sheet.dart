// PromptSheet(명세 §5.4): 떠 있는 한 장, 키보드와 함께 한 번에 올라옴(시트 아래 끝 = 키보드 위 − 8), 입력 자동 포커스.
// - 높이 = 내용(제목·보조·입력·경고·바닥 버튼 — 고정 구성), 상한은 키보드 규칙(§5.4 — 넘치면 본문만 스크롤, 바닥 버튼은 시트 아래 끝).
// - onSubmit을 주면 [저장]이 loading → 끝난 뒤 닫힘(§7.0). 저장 중에는 입력 글자만 잠그고 키보드는 내리지 않는다(TField locked —
//   키보드 [완료]로 제출해도 같음, submitKeepsKeyboard). onSubmit이 던지면 열린 채로(키보드도 그대로):
//   badRequest(400)는 입력칸 오류(서버 문구가 한글이면 그 글자, 아니면 errorText) + 흔들림 + error 햅틱(TField가 냄),
//   그 밖은 토스트 + error 햅틱. 조용한 오류는 아무것도 안 함.
// - [저장]은 앞뒤 공백을 뺀 값이 비었거나 처음 값과 같으면 꺼짐. 돌려주는 값은 앞뒤 공백을 뺀 글자.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/api/api_error.dart';
import '../icons/tripin_icon.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/buttons.dart';
import '../widgets/cta_bar.dart';
import '../widgets/field.dart';
import '../widgets/run_action.dart';
import 'app_sheet.dart';

Future<String?> showPromptSheet(
  BuildContext context, {
  required String title,
  String? sub,
  required String label,
  String? placeholder,
  String? initial,
  int? max,
  String confirm = '저장',
  String? warning,
  Future<void> Function(String value)? onSubmit,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final c = TripinColors.of(context);
  return nav.push<String>(
    FloatingSheetRoute<String>(
      height: const SheetHeight.content(),
      backdrop: c.backdrop,
      semanticsLabel: title,
      builder: (context) => PromptSheetBody(
        title: title,
        sub: sub,
        label: label,
        placeholder: placeholder,
        initial: initial,
        max: max,
        confirm: confirm,
        warning: warning,
        onSubmit: onSubmit,
      ),
    ),
  );
}

class PromptSheetBody extends StatefulWidget {
  const PromptSheetBody({
    super.key,
    required this.title,
    this.sub,
    required this.label,
    this.placeholder,
    this.initial,
    this.max,
    this.confirm = '저장',
    this.warning,
    this.onSubmit,
    this.autofocus = true,
  });

  final String title;
  final String? sub;
  final String label;
  final String? placeholder;
  final String? initial;
  final int? max;
  final String confirm;
  final String? warning;
  final Future<void> Function(String value)? onSubmit;
  final bool autofocus;

  @override
  State<PromptSheetBody> createState() => _PromptSheetBodyState();
}

class _PromptSheetBodyState extends State<PromptSheetBody> {
  late final TextEditingController _ctl = TextEditingController(text: widget.initial ?? '');
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onText);
  }

  void _onText() {
    if (_error != null) _error = null;
    setState(() {});
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool get _canSave {
    final v = _ctl.text.trim();
    return v.isNotEmpty && v != (widget.initial ?? '').trim() && !_busy;
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final v = _ctl.text.trim();
    final fn = widget.onSubmit;
    if (fn == null) {
      SheetScope.close<String>(context, v);
      return;
    }
    setState(() => _busy = true);
    try {
      await fn(v);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (isApiError(e, ApiCode.badRequest)) {
        final raw = (e as ApiError).data['error'];
        setState(() => _error = raw is String && hasHangul(raw) ? raw : errorText(e));
      } else {
        reportActionError(e);
      }
      return;
    }
    if (!mounted) return;
    SheetScope.close<String>(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: widget.title),
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(T.s5, 0, T.s5, T.s3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.sub != null) ...[
                    Text(widget.sub!, style: t.body2.copyWith(color: c.text2)),
                    const SizedBox(height: T.s4),
                  ],
                  TField(
                    label: widget.label,
                    placeholder: widget.placeholder,
                    controller: _ctl,
                    max: widget.max,
                    error: _error,
                    autofocus: widget.autofocus,
                    // 저장 중: 글자만 잠그고 키보드는 그대로, 키보드 [완료]도 포커스를 지킴(실패하면 키보드가 남음 — field.dart)
                    locked: _busy,
                    submitKeepsKeyboard: true,
                    action: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                  ),
                  if (widget.warning != null) ...[
                    const SizedBox(height: T.s3),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TripinIcon(TI.warning, size: 16, color: c.warning),
                        const SizedBox(width: T.s2),
                        Expanded(child: Text(widget.warning!, style: t.caption.copyWith(color: c.text2))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          CtaBar(
            topLine: false,
            children: [TButton(widget.confirm, full: true, loading: _busy, onPressed: _canSave ? _save : null)],
          ),
        ],
      ),
    );
  }
}
