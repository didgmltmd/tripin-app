// 카카오톡 공유(초대 링크·공유 동선). 카카오 SDK(kakao_flutter_sdk_share)의 기본 피드 템플릿으로 보낸다.
// - 앱 키(Env.kakaoNativeKey)가 없으면 kakaoShareReady가 false → 부른 쪽은 '준비 중' 줄을 그린다.
// - 카카오톡이 있으면 카카오톡으로, 없으면 카카오 웹 공유 화면(브라우저)으로.
// - 카드 버튼은 웹 주소(서버의 초대·공유 페이지)로만 연다: 그 페이지가 tripin:// 로 앱을 연다(카카오 앱 스킴을 따로 등록하지 않음).
import 'package:flutter/foundation.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';

import '../config/env.dart';

/// 카카오톡으로 보낼 카드 한 장
typedef KakaoCard = ({String title, String description, String url, String button});

/// 보내기 길(시험이 바꿔 끼움). 보냈으면(카카오톡·웹 공유 화면을 열었으면) true.
typedef KakaoSharer = Future<bool> Function(KakaoCard card);

bool _inited = false;

/// 앱 시작 때 한 번(main). 키가 없으면 아무것도 안 한다.
Future<void> initKakao() async {
  if (Env.kakaoNativeKey.isEmpty || _inited) return;
  try {
    await KakaoSdk.init(nativeAppKey: Env.kakaoNativeKey);
    _inited = true;
  } on Object {
    _inited = false;
  }
}

/// 카카오톡 공유를 쓸 수 있는지(키가 있고 SDK가 준비됨)
bool get kakaoShareReady => debugKakaoReady ?? (Env.kakaoNativeKey.isNotEmpty && _inited);

/// 시험용: 준비 여부를 바꿔 끼움
@visibleForTesting
bool? debugKakaoReady;

Future<bool> _systemKakao(KakaoCard card) async {
  try {
    final link = Link(webUrl: Uri.parse(card.url), mobileWebUrl: Uri.parse(card.url));
    final template = FeedTemplate(
      content: Content(title: card.title, description: card.description, link: link),
      buttons: [Button(title: card.button, link: link)],
    );
    if (await ShareClient.instance.isKakaoTalkSharingAvailable()) {
      await ShareClient.instance.shareDefault(template: template);
    } else {
      await launchBrowser(await WebSharerClient.instance.makeDefaultUrl(template: template));
    }
    return true;
  } on Object {
    return false;
  }
}

/// 시험용으로 바꿀 수 있는 보내기 길
@visibleForTesting
KakaoSharer debugKakaoSharer = _systemKakao;

/// 카카오톡으로 카드를 보낸다. 못 보내면 false(부른 쪽이 토스트).
Future<bool> shareKakao(KakaoCard card) => debugKakaoSharer(card);
