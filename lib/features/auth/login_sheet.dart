// A2 로그인 시트(명세 §7 A2, 웹 features/auth/login-sheet.tsx NicknameBody·NicknameForm).
// - showAppSheet(height: fixed 460): 제목 loginTitle(reason, noSocial: true), 보조 loginSub →
//   TField('닉네임', '예) 여행 가는 곰', max 20, autofocus) → (expired·view·viewTrip이면) 도움 '닉네임으로 시작하면 새 계정이 만들어져요'
//   → '다른 방법' caption + SoonRow(kakao-login) + SoonRow(google-login) → 바닥 [시작하기](요청 동안 loading, 빈 값이면 꺼짐).
// - 키보드와 시트가 한 번에 올라옴. 키보드가 있으면 시트 높이 = min(460, 키보드 위 − 8 − (위 안전 영역 + 12))이고 본문만 스크롤 —
//   입력칸·도움 줄이 위에 남고 '다른 방법' 준비 중 줄은 본문 아래쪽으로 밀린다.
// - 400 → 입력칸 오류(서버 문구가 한글이면 그 글자, 아니면 '닉네임은 1~20자로 입력해 주세요') + 흔들림 + error 햅틱(TField).
//   그 밖 오류는 입력칸 오류로 errorText(웹과 같음). 조용한 오류는 무시. 가입 성공 → 입력 포커스를 먼저 풂(키보드 닫힘) → success 햅틱,
//   시트가 user로 닫힘(닉네임 시트도 같은 NicknameForm).
// - 가입 요청 중([시작하기]·키보드 [이동] 모두): 입력 글자만 잠그고 키보드는 내리지 않는다 — 실패하면 키보드가 그대로 남아 바로 고친다
//   (시트 높이가 키보드를 따르므로 내렸다 올리면 시트가 출렁인다. TField locked · submitKeepsKeyboard).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/login_copy.dart';
import '../../copy/soon.dart';
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/keyboard.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/field.dart';
import '../../ui/widgets/rows.dart';

/// A2 시트 높이(키보드가 없을 때)
const double kLoginSheetHeight = 460;

/// 웹 login-sheet.tsx '다른 방법'
const kOtherWaysText = '다른 방법';

/// 웹 NicknameForm 버튼
const kSignupButton = '시작하기';

/// 닉네임 입력 한 벌의 상태(로그인 시트·닉네임 시트가 함께 씀). 본문(입력칸)과 바닥 버튼이 같은 것을 본다.
class NicknameForm extends ChangeNotifier {
  NicknameForm({required this.reason, required this.noSocial});

  final LoginReason reason;
  final bool noSocial;
  final TextEditingController controller = TextEditingController();
  bool busy = false;
  String? error;

  bool get canSubmit => controller.text.trim().isNotEmpty && !busy;

  /// 글자가 바뀜(오류를 지우고 버튼 켜짐을 다시 계산)
  void edited() {
    error = null;
    notifyListeners();
  }

  /// 가입 → 세션 다시 확인 → user(실패면 null, 오류는 error에)
  Future<User?> submit(WidgetRef ref) async {
    final v = controller.text.trim();
    if (v.isEmpty || busy) return null;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await ref.read(actionsProvider).signup(v);
    } on ApiError catch (e) {
      busy = false;
      if (isQuietError(e)) {
        notifyListeners();
        return null;
      }
      final raw = e.data['error'];
      error = e.code == ApiCode.badRequest ? (raw is String && hasHangul(raw) ? raw : kNickError) : errorText(e);
      notifyListeners();
      return null;
    }
    final user = ref.read(sessionProvider).user;
    if (user == null) {
      busy = false;
      error = errorText(null);
      notifyListeners();
      return null;
    }
    // 성공: 시트를 닫고 다음 화면으로 가기 전에 입력 포커스부터 푼다(키보드가 다음 화면으로 따라가지 않게 —
    // 라우트 바뀜이 한 번 더 풀어 준다 — platform/keyboard.dart). 요청 중에는 키보드를 내리지 않았다(TField 잠금).
    // 실기기 TestFlight 빌드 2의 '키보드가 따라옴'은 위젯 시험으로 재현되지 않았다 — 원인 미확인, 진단 기록(KeyboardDiag)으로 확인.
    releaseTextFocus();
    busy = false;
    notifyListeners();
    Haptics.success();
    return user;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

/// 닉네임 입력칸(로그인·닉네임 시트 공용)
class NicknameField extends StatelessWidget {
  const NicknameField({super.key, required this.form, required this.onSubmit, this.autofocus = true});

  final NicknameForm form;
  final VoidCallback onSubmit;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: form,
        builder: (context, _) => TField(
          label: kNickLabel,
          placeholder: kNickPlaceholder,
          controller: form.controller,
          max: kNickMax,
          error: form.error,
          help: newAccountHelp(form.reason, noSocial: form.noSocial) ? kNewAccountNote : null,
          autofocus: autofocus,
          // 요청 중: 글자만 잠그고 키보드는 그대로(시트가 출렁이지 않게), 키보드 [이동]도 포커스를 지킴 — field.dart
          locked: form.busy,
          submitKeepsKeyboard: true,
          action: TextInputAction.go,
          onChanged: (_) => form.edited(),
          onSubmitted: (_) => onSubmit(),
        ),
      );
}

/// 바닥 [시작하기]
class NicknameSubmit extends StatelessWidget {
  const NicknameSubmit({super.key, required this.form, required this.onSubmit});
  final NicknameForm form;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: form,
        builder: (context, _) => CtaBar(
          topLine: false,
          children: [
            TButton(kSignupButton, full: true, loading: form.busy, onPressed: form.canSubmit ? onSubmit : null),
          ],
        ),
      );
}

/// A2 로그인 시트를 연다. 가입되면 user, 닫으면 null. 보통은 requireLogin을 쓴다.
/// from: 누른 버튼의 화면 사각 — 시트가 그 버튼에서 자라난다(O1 [시작하기]·F2 [참여하기], I 통합).
Future<User?> showLoginSheet(BuildContext context, LoginReason reason, {Rect? from, double fromRadius = T.rPill}) => showSheet<User>(
      context,
      height: const SheetHeight.fixed(kLoginSheetHeight),
      from: from,
      fromRadius: fromRadius,
      semanticsLabel: loginTitle(reason, noSocial: true),
      builder: (context) => _LoginSheet(reason: reason),
    );

/// 입력 상태(NicknameForm)를 가진 시트 한 장 — 시트가 사라질 때 정리한다
class _LoginSheet extends ConsumerStatefulWidget {
  const _LoginSheet({required this.reason});
  final LoginReason reason;

  @override
  ConsumerState<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends ConsumerState<_LoginSheet> {
  late final NicknameForm _form = NicknameForm(reason: widget.reason, noSocial: true);

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final user = await _form.submit(ref);
    if (user == null || !mounted) return;
    SheetScope.close<User>(context, user);
  }

  @override
  Widget build(BuildContext context) => AppSheetBody(
        title: loginTitle(widget.reason, noSocial: true),
        body: (context) => _LoginBody(form: _form, onSubmit: _go),
        footer: NicknameSubmit(form: _form, onSubmit: _go),
      );
}

class _LoginBody extends StatelessWidget {
  const _LoginBody({required this.form, required this.onSubmit});
  final NicknameForm form;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.s5),
          child: Text(loginSub(form.reason, noSocial: true), style: t.body2.copyWith(color: c.text2)),
        ),
        const SizedBox(height: T.s4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.s5),
          child: NicknameField(form: form, onSubmit: onSubmit),
        ),
        // '다른 방법' 묶음: 안의 준비 중 줄이 모두 숨으면(숨김 빌드) 소제목·위 여백까지 빠진다
        RowGroup(
          padding: const EdgeInsets.only(top: T.s6),
          header: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.s5),
            child: Text(kOtherWaysText, style: t.caption.copyWith(color: c.text2)),
          ),
          children: const [
            SoonRow(SoonId.kakaoLogin),
            SoonRow(SoonId.googleLogin),
          ],
        ),
      ],
    );
  }
}
