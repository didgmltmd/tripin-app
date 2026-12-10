// A2 로그인 시트(명세 §7 A2 · 2026-12-10 주인 결정: Apple·Google 로그인을 열고 닉네임 시작은 남김, 카카오는 준비 중).
// 높이 고정(kLoginSheetHeight) 한 장 안에서 단계만 바뀐다(시트가 겹치지 않고, 바뀌어도 높이가 출렁이지 않음):
//  ① 고르기: 제목 loginTitle(reason, noSocial: false) · 보조 kLoginChoiceSub
//     → [Apple로 계속하기](검정 — 다크는 흰) · [Google로 계속하기](흰 + 테두리) → '또는' → [닉네임으로 시작하기](보조)
//     → '다른 방법' + SoonRow(kakao-login)(숨김 빌드면 소제목째 빠짐) → (start만) 글자 버튼 '예전에 쓰던 계정이 있나요? 인스타로 찾기'.
//     소셜: features/auth/social_login.dart(SDK 토큰 → 서버 → 세션·캐시 반영, 실패 토스트·햅틱) — 성공하면 시트가 user로 닫힘.
//     요청 동안 누른 버튼만 기다림 모양, 나머지는 꺼짐.
//  ② 닉네임: 제목 '어떻게 불러 드릴까요?' · 보조 · TField(자동 포커스 — 키보드와 함께) · 도움 '닉네임으로 시작하면 새 계정이 만들어져요'
//     · 바닥 [시작하기] + 아래 글자 '다른 방법으로 시작하기'(①로, 포커스 풀기).
//  ③ 인스타로 찾기(start만): ②와 같은 입력 + 제목·보조·도움이 찾기 글 · 바닥 [코드 받기] → 가입 성공이면 찾기 요청을 남기고 닫힘
//     → 온보딩이 /connect?from=recover로 보낸다(takeRecoverAsked). 서버 되찾기는 막 만든 빈 계정이 받은 코드를 글로 보내야 열린다(copy/login_copy.dart).
// - 키보드(②·③): 시트 높이 = min(고정, 키보드 위 − 8 − (위 안전 영역 + 12))이고 본문만 스크롤.
// - 400 → 입력칸 오류(서버 문구가 한글이면 그 글자, 아니면 '닉네임은 1~20자로 입력해 주세요') + 흔들림 + error 햅틱(TField).
//   그 밖 오류는 입력칸 오류로 errorText(웹과 같음). 조용한 오류는 무시. 가입 성공 → 입력 포커스를 먼저 풂(키보드 닫힘) → success 햅틱,
//   시트가 user로 닫힘(닉네임 시트도 같은 NicknameForm).
// - 가입 요청 중([시작하기]·키보드 [이동] 모두): 입력 글자만 잠그고 키보드는 내리지 않는다 — 실패하면 키보드가 그대로 남아 바로 고친다
//   (시트 높이가 키보드를 따르므로 내렸다 올리면 시트가 출렁인다. TField locked · submitKeepsKeyboard).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/login_copy.dart';
import '../../copy/social_copy.dart';
import '../../copy/soon.dart';
import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/keyboard.dart';
import '../../ui/motion/motion.dart' show reduceMotion;
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/field.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/social_button.dart';
import 'social_login.dart';

/// A2 시트 높이(키보드가 없을 때) — 고르기 단계가 스크롤 없이 다 들어가는 높이(단계가 바뀌어도 같음)
const double kLoginSheetHeight = 480;

/// 웹 login-sheet.tsx '다른 방법'
const kOtherWaysText = '다른 방법';

/// 웹 NicknameForm 버튼
const kSignupButton = '시작하기';

/// 닉네임 입력 한 벌의 상태(로그인 시트·닉네임 시트가 함께 씀). 본문(입력칸)과 바닥 버튼이 같은 것을 본다.
class NicknameForm extends ChangeNotifier {
  NicknameForm({required this.reason, required this.noSocial, this.note});

  final LoginReason reason;
  final bool noSocial;

  /// 입력칸 도움 글(주면 이유별 규칙 newAccountHelp 대신 늘 이 글). 단계가 바뀌면 부른 쪽이 바꾼다.
  String? note;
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
          help: form.note ?? (newAccountHelp(form.reason, noSocial: form.noSocial) ? kNewAccountNote : null),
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

/// 바닥 [시작하기](label로 바꿀 수 있음 — 찾기 단계 [코드 받기]) + (after) 아래 글자 버튼
class NicknameSubmit extends StatelessWidget {
  const NicknameSubmit({super.key, required this.form, required this.onSubmit, this.label = kSignupButton, this.after});
  final NicknameForm form;
  final VoidCallback onSubmit;
  final String label;
  final Widget? after;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: form,
        builder: (context, _) => CtaBar(
          topLine: false,
          after: after,
          children: [
            TButton(label, full: true, loading: form.busy, onPressed: form.canSubmit ? onSubmit : null),
          ],
        ),
      );
}

// ---------- 인스타로 찾기 요청(시트 → 온보딩) ----------

bool _recoverAsked = false;

/// 마지막 로그인 시트에서 '인스타로 찾기'로 가입했는지 읽고 지운다(온보딩이 /connect?from=recover로 보낼 때).
bool takeRecoverAsked() {
  final v = _recoverAsked;
  _recoverAsked = false;
  return v;
}

/// A2 로그인 시트를 연다. 로그인·가입되면 user, 닫으면 null. 보통은 requireLogin을 쓴다.
/// from: 누른 버튼의 화면 사각 — 시트가 그 버튼에서 자라난다(O1 [시작하기]·F2 [참여하기], I 통합).
Future<User?> showLoginSheet(BuildContext context, LoginReason reason, {Rect? from, double fromRadius = T.rPill}) {
  _recoverAsked = false;
  return showSheet<User>(
    context,
    height: const SheetHeight.fixed(kLoginSheetHeight),
    from: from,
    fromRadius: fromRadius,
    semanticsLabel: loginTitle(reason, noSocial: false),
    builder: (context) => _LoginSheet(reason: reason),
  );
}

/// 시트 단계
enum LoginStep { choose, nickname, recover }

/// 입력 상태(NicknameForm)와 단계를 가진 시트 한 장 — 시트가 사라질 때 정리한다
class _LoginSheet extends ConsumerStatefulWidget {
  const _LoginSheet({required this.reason});
  final LoginReason reason;

  @override
  ConsumerState<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends ConsumerState<_LoginSheet> {
  late final NicknameForm _form = NicknameForm(reason: widget.reason, noSocial: true);
  LoginStep _step = LoginStep.choose;

  /// 기다리는 소셜(없으면 null)
  SocialProvider? _social;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  void _to(LoginStep step) {
    if (_form.busy || _social != null) return;
    if (step == LoginStep.choose) releaseTextFocus();
    _form.note = step == LoginStep.recover ? kRecoverNote : kNewAccountNote;
    _form.error = null;
    setState(() => _step = step);
  }

  Future<void> _go() async {
    final recover = _step == LoginStep.recover;
    final user = await _form.submit(ref);
    if (user == null || !mounted) return;
    _recoverAsked = recover;
    SheetScope.close<User>(context, user);
  }

  Future<void> _socialLogin(SocialProvider p) async {
    if (_social != null || _form.busy) return;
    setState(() => _social = p);
    NativeLoginResult? r;
    try {
      r = await runSocialLogin(context, p);
    } finally {
      if (mounted) setState(() => _social = null);
    }
    if (r == null || !mounted) return;
    SheetScope.close<User>(context, ref.read(sessionProvider).user ?? r.user);
  }

  @override
  Widget build(BuildContext context) {
    final step = _step;
    return AnimatedSwitcher(
      duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 200),
      child: KeyedSubtree(
        key: ValueKey(step),
        child: switch (step) {
          LoginStep.choose => AppSheetBody(
              title: loginTitle(widget.reason, noSocial: false),
              body: (context) => _ChooseBody(
                reason: widget.reason,
                social: availableSocial(ref.watch(sessionProvider)),
                busy: _social,
                onSocial: _socialLogin,
                onNickname: () => _to(LoginStep.nickname),
                onRecover: () => _to(LoginStep.recover),
              ),
            ),
          LoginStep.nickname || LoginStep.recover => AppSheetBody(
              title: step == LoginStep.recover ? kRecoverTitle : kNicknameTitle,
              body: (context) => _NicknameBody(form: _form, sub: step == LoginStep.recover ? kRecoverSub : kNicknameSub, onSubmit: _go),
              footer: NicknameSubmit(
                form: _form,
                onSubmit: _go,
                label: step == LoginStep.recover ? kRecoverSubmit : kSignupButton,
                after: TTextButton(kLoginBack, strong: false, onPressed: () => _to(LoginStep.choose)),
              ),
            ),
        },
      ),
    );
  }
}

/// ① 고르기
class _ChooseBody extends StatelessWidget {
  const _ChooseBody({
    required this.reason,
    required this.social,
    required this.busy,
    required this.onSocial,
    required this.onNickname,
    required this.onRecover,
  });
  final LoginReason reason;

  /// 서버가 켜 둔 소셜 로그인(없으면 소셜 버튼·'또는'을 그리지 않음)
  final List<SocialProvider> social;
  final SocialProvider? busy;
  final ValueChanged<SocialProvider> onSocial;
  final VoidCallback onNickname;
  final VoidCallback onRecover;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final idle = busy == null;
    Widget social(SocialProvider p) => SocialButton(
          p.wire,
          label: socialContinue(p.wire),
          loading: busy == p,
          onPressed: idle ? () => onSocial(p) : null,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.s5),
          child: Text(TripinText.keepAll(kLoginChoiceSub), style: t.body2.copyWith(color: c.text2)),
        ),
        const SizedBox(height: T.s5),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, p) in this.social.indexed) ...[
                if (i > 0) const SizedBox(height: T.s2),
                social(p),
              ],
              if (this.social.isNotEmpty) ...[
                const SizedBox(height: T.s4),
                _OrLine(color: c.line, style: t.caption.copyWith(color: c.text2)),
                const SizedBox(height: T.s4),
              ],
              TButton(kNicknameStart, tone: TButtonTone.secondary, full: true, onPressed: idle ? onNickname : null),
            ],
          ),
        ),
        // '다른 방법' 묶음: 안의 준비 중 줄이 모두 숨으면(숨김 빌드) 소제목·위 여백까지 빠진다
        RowGroup(
          padding: const EdgeInsets.only(top: T.s4),
          header: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.s5),
            child: Text(kOtherWaysText, style: t.caption.copyWith(color: c.text2)),
          ),
          children: const [SoonRow(SoonId.kakaoLogin)],
        ),
        if (reason == LoginReason.start)
          Center(child: TTextButton(kRecoverEntry, strong: false, onPressed: idle ? onRecover : null)),
      ],
    );
  }
}

/// '— 또는 —'
class _OrLine extends StatelessWidget {
  const _OrLine({required this.color, required this.style});
  final Color color;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Container(height: 1, color: color)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: T.s3), child: Text(kLoginOr, style: style)),
          Expanded(child: Container(height: 1, color: color)),
        ],
      );
}

/// ②·③ 닉네임 입력(찾기 단계도 같은 입력)
class _NicknameBody extends StatelessWidget {
  const _NicknameBody({required this.form, required this.sub, required this.onSubmit});
  final NicknameForm form;
  final String sub;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: T.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(TripinText.keepAll(sub), style: t.body2.copyWith(color: c.text2)),
          const SizedBox(height: T.s4),
          NicknameField(form: form, onSubmit: onSubmit),
        ],
      ),
    );
  }
}
