// 설정 '로그인 수단'의 Apple·Google 줄(표 settings_spec.dart SettingsSocialItem). 높이 52 고정(값이 바뀌어도 출렁이지 않음).
// - 붙어 있음(/api/session methods에 그 provider): 값 '연결됨', 누름 없음.
// - 안 붙어 있음: 값 '연결하기' + 꺾쇠 → SDK 로그인 → POST /auth/:provider/native(로그인 상태라 지금 계정에 붙음 — linked)
//   → 세션 다시 확인(줄이 '연결됨'으로, 닉네임 계정 경고가 사라짐) → 토스트 'Apple 계정을 연결했어요' + success.
//   실패: 409 '이 ○○ 계정은 이미 다른 트리핀 계정에 연결돼 있어요' · 503(서버 설정 없음)·401·502는 서버 문구 · SDK 닫음은 조용히
//   (features/auth/social_login.dart). 기다리는 동안 값 자리에 점 세 개(폭 고정), 두 번 누름은 무시.
import 'package:flutter/widgets.dart';

import '../../copy/social_copy.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/rows.dart' show ProviderMark;
import '../../ui/widgets/skeleton.dart' show WaitDots;
import '../../ui/widgets/toast.dart';
import '../auth/social_login.dart';
import 'settings_rows.dart';

class SocialLinkRow extends StatefulWidget {
  const SocialLinkRow({super.key, required this.provider, required this.connected});
  final SocialProvider provider;
  final bool connected;

  @override
  State<SocialLinkRow> createState() => _SocialLinkRowState();
}

class _SocialLinkRowState extends State<SocialLinkRow> {
  bool _busy = false;

  Future<void> _connect() async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = await runSocialLogin(context, widget.provider);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null && r.linked) toast(socialLinkedText(widget.provider.wire), tone: ToastTone.success);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final p = widget.provider.wire;
    final on = widget.connected;
    return SettingsRow(
      leading: ProviderMark(p, size: 22, color: c.text1, brand: true),
      label: socialLinkLabel(p),
      value: on ? kSocialConnected : (_busy ? null : kSocialConnect),
      trailing: on ? SettingsTrailing.none : SettingsTrailing.chevron,
      trailingWidget: _busy ? SizedBox(width: 44, child: Center(child: WaitDots(color: c.text2))) : null,
      semanticsLabel: socialLinkSemantics(p, connected: on),
      onTap: on || _busy ? null : _connect,
    );
  }
}
