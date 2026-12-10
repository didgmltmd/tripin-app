// A3 닉네임 시트(명세 §7 A3, 웹 features/auth/nickname-sheet.tsx): 소셜이 켜질 때만 쓰인다.
// 지금은 A2와 같은 입력을 가진 껍데기(같은 NicknameForm). 제목·보조는 웹 글자 그대로.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/login_copy.dart';
import '../../data/models/models.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import 'login_sheet.dart';

// 제목·보조(kNicknameTitle·kNicknameSub)는 copy/login_copy.dart — 로그인 시트의 닉네임 단계와 같은 글자.

/// A3를 연다(소셜이 생기면 로그인 시트의 [닉네임으로 시작하기]가 부른다). 가입되면 user, 닫으면 null.
Future<User?> showNicknameSheet(BuildContext context, {LoginReason reason = LoginReason.start}) => showSheet<User>(
      context,
      height: const SheetHeight.fixed(kLoginSheetHeight),
      semanticsLabel: kNicknameTitle,
      builder: (context) => _NicknameSheet(reason: reason),
    );

class _NicknameSheet extends ConsumerStatefulWidget {
  const _NicknameSheet({required this.reason});
  final LoginReason reason;

  @override
  ConsumerState<_NicknameSheet> createState() => _NicknameSheetState();
}

class _NicknameSheetState extends ConsumerState<_NicknameSheet> {
  late final NicknameForm _form = NicknameForm(reason: widget.reason, noSocial: false);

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
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return AppSheetBody(
      title: kNicknameTitle,
      body: (context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(kNicknameSub, style: t.body2.copyWith(color: c.text2)),
            const SizedBox(height: T.s4),
            NicknameField(form: _form, onSubmit: _go),
          ],
        ),
      ),
      footer: NicknameSubmit(form: _form, onSubmit: _go),
    );
  }
}
