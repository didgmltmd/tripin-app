// 바깥 앱 열기(명세 §1.5·§2.3 `platform/launcher.dart`, 웹 lib/share.ts openExternal).
// 인스타 DM·인스타에서 열기·길찾기·지도 앱 — 모두 externalApplication(유니버설 링크라 앱이 있으면 앱, 없으면 Safari).
// 못 열면 토스트: 인스타 '인스타를 열지 못했어요' / 지도 '지도를 열지 못했어요'.
// I 통합: 화면마다 url_launcher를 직접 부르던 네 곳(F4·V2·T4b·V1 여행 맥락)을 여기로 모았다.
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../copy/copy.dart' show kInstaOpenFailText, kMapOpenFailText;
import '../ui/widgets/toast.dart';

/// 시험에서 바깥 열기를 가로챈다(null이면 진짜로 연다). true/false = 열림 여부.
@visibleForTesting
Future<bool> Function(Uri uri)? debugOpenExternal;

Future<bool> _launch(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  try {
    final hook = debugOpenExternal;
    return hook != null ? await hook(uri) : await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}

/// 바깥 앱으로 연다. 실패하면 토스트(map이면 지도 문구, 아니면 인스타 문구).
Future<bool> openExternal(String url, {bool map = false}) async {
  final ok = await _launch(url);
  if (!ok) toast(map ? kMapOpenFailText : kInstaOpenFailText, tone: ToastTone.error);
  return ok;
}

/// 인스타(ig.me DM·릴스 주소)
Future<bool> openInstagram(String url) => openExternal(url);

/// 길찾기·구글 지도·지도 앱에서 열기
Future<bool> openDirections(String url) => openExternal(url, map: true);
