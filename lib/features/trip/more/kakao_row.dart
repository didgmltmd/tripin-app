// '카카오톡으로 보내기' 줄(함께하는 사람 시트의 초대 링크, 동선 공유 시트의 공유 링크).
// 카카오 앱 키가 든 빌드면 누를 수 있는 줄(노란 원 + 말풍선), 아니면 예전처럼 '준비 중' 줄(SoonRow(SoonId.kakaoShare)).
// 누르면 카카오톡(없으면 카카오 웹 공유 화면)에 카드 한 장 — 제목·설명·[버튼] → 링크(서버 페이지가 앱을 연다).
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../copy/soon.dart';
import '../../../platform/kakao.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/toast.dart';

const kKakaoShareLabel = '카카오톡으로 보내기';
const kKakaoFailText = '카카오톡을 열지 못했어요';

class KakaoShareRow extends StatefulWidget {
  const KakaoShareRow({super.key, required this.card});

  /// 보낼 카드(아직 링크가 없으면 null — 줄은 보이지만 누를 수 없음)
  final KakaoCard? card;

  @override
  State<KakaoShareRow> createState() => _KakaoShareRowState();
}

class _KakaoShareRowState extends State<KakaoShareRow> {
  bool _sending = false;

  Future<void> _send(KakaoCard card) async {
    if (_sending) return;
    _sending = true;
    try {
      if (!await shareKakao(card)) toast(kKakaoFailText, tone: ToastTone.error);
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kakaoShareReady) return const SoonRow(SoonId.kakaoShare);
    final c = TripinColors.of(context);
    final card = widget.card;
    return ListRow(
      key: const ValueKey('kakao-share'),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: c.kakao, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: TripinIcon(TI.message, size: 20, color: c.onKakao),
      ),
      title: kKakaoShareLabel,
      minHeight: 56,
      onTap: card == null ? null : () => unawaited(_send(card)),
    );
  }
}

/// 같은 일을 버튼 모양으로(동선 공유 시트 — 다른 버튼과 같은 줄 폭). 키가 없으면 그리지 않는다.
class KakaoShareButton extends StatefulWidget {
  const KakaoShareButton({super.key, required this.card});
  final KakaoCard card;

  @override
  State<KakaoShareButton> createState() => _KakaoShareButtonState();
}

class _KakaoShareButtonState extends State<KakaoShareButton> {
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      if (!await shareKakao(widget.card)) toast(kKakaoFailText, tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kakaoShareReady) return const SizedBox.shrink();
    return TButton(
      kKakaoShareLabel,
      key: const ValueKey('kakao-share'),
      tone: TButtonTone.secondary,
      icon: TI.message,
      full: true,
      loading: _sending,
      onPressed: _sending ? null : () => unawaited(_send()),
    );
  }
}
