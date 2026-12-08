// 바깥 앱·웹 페이지 열기(명세 §1.5·§2.3 `platform/launcher.dart`, 웹 lib/share.ts openExternal).
// - 바깥 앱: 인스타 DM·인스타에서 열기·길찾기·지도 앱 — externalApplication(유니버설 링크라 앱이 있으면 앱, 없으면 Safari).
// - 웹 페이지: 개인정보처리방침·OSM 저작권 안내 — inAppBrowserView(iOS SFSafariViewController, 앱을 떠나지 않음).
// 못 열면 토스트(문구는 copy/copy.dart): 인스타 '인스타를 열지 못했어요' / 지도 '지도를 열지 못했어요' / 웹 페이지 '페이지를 열지 못했어요'.
// I 통합: 화면마다 url_launcher를 직접 부르던 곳(F4·V2·T4b·V1 여행 맥락·설정·지도 저작권 표기)을 여기로 모았다. 시험 가로채기도 하나(debugOpenExternal).
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../copy/copy.dart' show kInstaOpenFailText, kMapOpenFailText, kPageOpenFailText;
import '../ui/widgets/toast.dart';

/// 시험에서 열기를 가로챈다(null이면 진짜로 연다). mode = 바깥 앱(externalApplication)·앱 안 브라우저(inAppBrowserView).
/// true/false = 열림 여부.
@visibleForTesting
Future<bool> Function(Uri uri, LaunchMode mode)? debugOpenExternal;

Future<bool> _launch(String url, LaunchMode mode) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  try {
    final hook = debugOpenExternal;
    return hook != null ? await hook(uri, mode) : await launchUrl(uri, mode: mode);
  } on Object {
    return false;
  }
}

/// 바깥 앱으로 연다. 실패하면 토스트(map이면 지도 문구, 아니면 인스타 문구).
Future<bool> openExternal(String url, {bool map = false}) async {
  final ok = await _launch(url, LaunchMode.externalApplication);
  if (!ok) toast(map ? kMapOpenFailText : kInstaOpenFailText, tone: ToastTone.error);
  return ok;
}

/// 웹 페이지를 앱 안 브라우저(iOS SFSafariViewController)로 연다. 못 열면 토스트 '페이지를 열지 못했어요'.
Future<bool> openWebPage(String url) async {
  final ok = await _launch(url, LaunchMode.inAppBrowserView);
  if (!ok) toast(kPageOpenFailText, tone: ToastTone.error);
  return ok;
}

/// 인스타(ig.me DM·릴스 주소)
Future<bool> openInstagram(String url) => openExternal(url);

/// 길찾기·구글 지도·지도 앱에서 열기
Future<bool> openDirections(String url) => openExternal(url, map: true);
