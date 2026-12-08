// 입력칸(명세 §6.1 TField, 웹 ui/field.tsx).
// 라벨 captionStrong(아래 8) → 입력 56(반경 16, surface, 옆 16, 글자 body1) → 아래 줄(위 6): 도움·오류 caption + 오른쪽 '12/20' micro.
// 값이 있으면 오른쪽 [지우기]. 오류가 새로 오면 입력이 좌우 ±6 세 번 300ms 흔들림(선형 왕복) + Haptics.error, 테두리 danger 1.5.
// 앱의 글 입력은 모두 AppEditableText(이 파일)를 거친다(EditableText를 직접 만들지 않음 — no_raw_style_test가 막음):
// 커서·선택 색, '바깥을 누르면 키보드 닫기', 요청 중 잠금, 제출 키의 포커스(platform/keyboard.dart)가 한 곳에서 정해진다.
// TField 전체(라벨·[지우기]·도움 줄)는 입력 안.
// - 잠금(locked — 가입·저장 요청 중): readOnly를 쓰지 않는다. readOnly는 iOS·안드로이드에서 입력 연결을 닫아 키보드를 내리고, 풀리면
//   다시 올려서 키보드 높이를 따르는 시트가 아래로 갔다 위로 출렁인다. 잠긴 동안은 입력 연결·키보드를 그대로 두고 글자 바뀜만 거절한다
//   ([지우기] 숨김 · 제출 키 무시). 제출 막기는 부른 쪽의 busy가 한다.
// - 제출 키(submitKeepsKeyboard — 시트를 제출하는 입력): 키보드의 [이동]·[완료]도 [시작하기]·[저장]처럼 포커스를 지킨다(Flutter 기본은
//   포커스를 풀어 키보드를 내림). 성공하면 라우트가 바뀌며 풀리고, 실패하면 키보드가 남아 바로 고친다.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../platform/haptics.dart';
import '../../platform/keyboard.dart';
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'icon_btn.dart';

class TField extends StatefulWidget {
  const TField({
    super.key,
    required this.label,
    this.placeholder,
    this.controller,
    this.focusNode,
    this.max,
    this.error,
    this.help,
    this.autofocus = false,
    this.action = TextInputAction.done,
    this.onSubmitted,
    this.onChanged,
    this.locked = false,
    this.submitKeepsKeyboard = false,
    this.keyboardType,
  });

  final String label;
  final String? placeholder;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final int? max;
  final String? error;
  final String? help;
  final bool autofocus;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  /// 요청 중 잠금: 키보드·입력 연결은 그대로, 글자 바뀜만 거절([지우기] 숨김 · 제출 키 무시)
  final bool locked;

  /// 키보드의 제출 키([이동]·[완료])가 포커스를 지킴(시트를 제출하는 입력 — 실패하면 키보드가 남음)
  final bool submitKeepsKeyboard;
  final TextInputType? keyboardType;

  @override
  State<TField> createState() => _TFieldState();
}

class _TFieldState extends State<TField> with SingleTickerProviderStateMixin {
  TextEditingController? _own;
  TextEditingController get _ctl => widget.controller ?? (_own ??= TextEditingController());
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_onText);
  }

  void _onText() => setState(() {});

  @override
  void didUpdateWidget(TField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_onText);
      _ctl.addListener(_onText);
    }
    if (widget.error != null && widget.error != old.error) {
      Haptics.error();
      if (!reduceMotion(context)) _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctl.removeListener(_onText);
    _own?.dispose();
    _ownFocus?.dispose();
    _shake.dispose();
    super.dispose();
  }

  // ±6 세 번(선형 왕복): 0 → -6 → 6 → -6 → 6 → -6 → 0
  double _dx(double t) {
    const pts = [0.0, -6.0, 6.0, -6.0, 6.0, -6.0, 0.0];
    final f = t * (pts.length - 1);
    final i = f.floor().clamp(0, pts.length - 2);
    final r = f - i;
    return pts[i] + (pts[i + 1] - pts[i]) * r;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final err = widget.error;
    final msg = err ?? widget.help;
    final hasText = _ctl.text.isNotEmpty;
    final box = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.only(left: T.s4, right: T.s1),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(T.rLg),
        border: Border.all(color: err != null ? c.danger : kClear, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: AppEditableText(
              controller: _ctl,
              focusNode: _focus,
              autofocus: widget.autofocus,
              locked: widget.locked,
              keepFocusOnSubmit: widget.submitKeepsKeyboard,
              textInputAction: widget.action,
              keyboardType: widget.keyboardType,
              max: widget.max,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
            ),
          ),
          if (hasText && !widget.locked)
            TIconButton(
              TI.close,
              label: '지우기',
              iconSize: 20,
              color: c.text3,
              onPressed: () {
                _ctl.clear();
                widget.onChanged?.call('');
                _focus.requestFocus();
              },
            )
          else
            const SizedBox(width: T.tap),
        ],
      ),
    );
    final placeholder = widget.placeholder;
    final input = Stack(
      alignment: Alignment.centerLeft,
      children: [
        box,
        if (!hasText && placeholder != null)
          IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.only(left: T.s4, right: T.tap),
              child: ExcludeSemantics(
                child: Text(placeholder, style: t.body1.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
      ],
    );
    // 칸 전체(라벨·[지우기]·도움 줄)를 입력 안으로 — [지우기]를 눌러도 키보드가 내려갔다 올라오지 않게
    return TextFieldTapRegion(
      child: Semantics(
        label: widget.label,
        textField: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Text(widget.label, style: t.captionStrong.copyWith(color: c.text1))),
            const SizedBox(height: T.s2),
            AnimatedBuilder(
              animation: _shake,
              builder: (context, child) => Transform.translate(offset: Offset(_dx(_shake.value), 0), child: child),
              child: input,
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: (t.caption.fontSize ?? 13) * (t.caption.height ?? 1.4)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: msg == null
                        ? const SizedBox.shrink()
                        : Semantics(
                            liveRegion: err != null,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (err != null) ...[
                                  Padding(padding: const EdgeInsets.only(top: 1), child: TripinIcon(TI.error, size: 16, color: c.danger)),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(child: Text(msg, style: t.caption.copyWith(color: err != null ? c.danger : c.text2))),
                              ],
                            ),
                          ),
                  ),
                  if (widget.max != null) ...[
                    const SizedBox(width: T.s3),
                    ExcludeSemantics(
                      child: Text('${_ctl.text.length}/${widget.max}', style: TripinText.tabular(t.micro.copyWith(color: c.text2))),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 앱의 모든 글 입력이 쓰는 EditableText(TField·준비물 칸). 글자 body1 text1, 커서 accent, 선택 accent 25%, 한 줄.
/// 바깥을 누르면(손가락 포함 — 끌기는 누름이 아님, platform/keyboard.dart OutsideTap) onTapOutside(기본: 포커스를 풀어 키보드를 닫음).
/// '바깥'은 모든 입력칸과 TextFieldTapRegion(TField 전체·CtaBar) 밖이다.
class AppEditableText extends StatefulWidget {
  const AppEditableText({
    super.key,
    required this.controller,
    required this.focusNode,
    this.autofocus = false,
    this.locked = false,
    this.keepFocusOnSubmit = false,
    this.textInputAction = TextInputAction.done,
    this.keyboardType,
    this.max,
    this.onChanged,
    this.onSubmitted,
    this.onTapOutside,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;

  /// 잠금: 입력 연결(키보드)은 그대로 두고 글자 바뀜만 거절한다. 제출 키도 무시(포커스 유지).
  final bool locked;

  /// 제출 키([완료]·[이동])가 포커스를 풀지 않음(Flutter 기본은 풂)
  final bool keepFocusOnSubmit;
  final TextInputAction textInputAction;
  final TextInputType? keyboardType;

  /// 글자 수 상한(넘는 입력은 받지 않음)
  final int? max;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// 바깥 누름(끌기 제외). 없으면 포커스를 푼다. 준비물 칸은 '저장하고 닫음'.
  final VoidCallback? onTapOutside;

  @override
  State<AppEditableText> createState() => _AppEditableTextState();
}

class _AppEditableTextState extends State<AppEditableText> {
  final OutsideTap _outside = OutsideTap();

  void _tappedOutside() {
    final fn = widget.onTapOutside;
    if (fn != null) {
      fn();
    } else {
      unfocusOnTapOutside(widget.focusNode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final locked = widget.locked;
    return EditableText(
      controller: widget.controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      style: t.body1.copyWith(color: c.text1),
      cursorColor: c.accent,
      backgroundCursorColor: c.text3,
      selectionColor: c.accent.withValues(alpha: 0.25),
      textInputAction: widget.textInputAction,
      keyboardType: widget.keyboardType,
      inputFormatters: [
        if (locked) const _RejectEdits(),
        if (widget.max != null) LengthLimitingTextInputFormatter(widget.max),
      ],
      onChanged: widget.onChanged,
      // 잠김·포커스 지킴: 제출 키가 포커스를 풀지 않게(조합 중 글자만 확정). 잠긴 동안은 제출도 하지 않는다.
      onEditingComplete: locked || widget.keepFocusOnSubmit ? widget.controller.clearComposing : null,
      onSubmitted: locked ? null : widget.onSubmitted,
      onTapOutside: _outside.down,
      onTapUpOutside: (e) {
        if (_outside.up(e)) _tappedOutside();
      },
      maxLines: 1,
    );
  }
}

/// 잠긴 동안 글자 바뀜을 거절한다(선택·커서 이동은 그대로). 입력 연결은 열린 채라 키보드가 내려가지 않는다.
class _RejectEdits extends TextInputFormatter {
  const _RejectEdits();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.text == oldValue.text ? newValue : oldValue;
}
