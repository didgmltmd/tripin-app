// 설정 줄의 동작(표 settings_spec.dart가 이름으로 가리킨다). 모두 (context) → Future, 햅틱은 결과가 있는 곳(복사)에만.
// - 인스타 연결 → /connect · 인스타 연결 해제 → 확인 시트(봇에 '연결 해제' DM 안내) → 말 복사(light) + 인스타 DM 열기
//   (앱 안 해제 API는 아직 없음 — 백엔드 bot.ts의 '연결 해제' DM이 지금 동작하는 유일한 길. 돌아오면 앱이 세션을 다시 확인해 카드가 바뀐다)
// - 문의 DM · 개인정보처리방침·OSM 저작권(앱 안 브라우저) · 오픈소스 라이선스(showLicensePage) · 로그아웃(A4) · 그래픽 확인(디버그)
import 'package:flutter/material.dart' show showLicensePage;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/launcher.dart';
import '../../ui/sheets/confirm_sheet.dart';
import '../../ui/widgets/toast.dart';
import '../auth/sign_out.dart';
import '../place/open_link.dart' show cleanAccount, dmUrl;
import 'settings_copy.dart';

/// 설정 줄 하나의 동작
typedef SettingsRun = Future<void> Function(BuildContext context);

/// 봇(서비스) 인스타 계정: 서버가 알려 준 것, 없으면 트리핀 계정
String serviceAccount(BuildContext context) =>
    cleanAccount(ProviderScope.containerOf(context, listen: false).read(sessionProvider).account) ?? kTripinInstagram;

/// 인스타 계정 연결(F4)
Future<void> connectInstagram(BuildContext context) => GoRouter.of(context).push<void>('/connect');

/// 인스타 연결 해제 안내: 확인 시트 → [DM 보내러 가기] = '연결 해제' 복사(light) → 봇 DM 열기.
Future<void> unlinkInstagram(BuildContext context) async {
  final account = serviceAccount(context);
  await showConfirmSheet(
    context,
    title: kUnlinkTitle,
    sub: unlinkSub(account),
    confirm: kUnlinkGo,
    onConfirm: () async {
      try {
        await Clipboard.setData(const ClipboardData(text: kUnlinkCommand));
        Haptics.light();
      } on Object {
        // 복사를 못 해도 DM은 연다(안내 글에 보낼 말이 있음)
      }
      await openInstagram(dmUrl(account));
    },
  );
}

/// 문의: 트리핀 인스타 DM
Future<void> openSupportDm(BuildContext context) => openInstagram(dmUrl(kTripinInstagram));

/// 개인정보처리방침
Future<void> openPrivacyPolicy(BuildContext context) => openWebPage(kPrivacyUrl);

/// 지도 데이터 저작권(OpenStreetMap)
Future<void> openOsmCopyright(BuildContext context) => openWebPage(kOsmCopyrightUrl);

/// 오픈소스 라이선스(Flutter 기본 화면 — 루트 Navigator). 버전은 설정을 열 때 읽어 둔 값(기다리지 않음).
Future<void> openLicenses(BuildContext context) async =>
    showLicensePage(context: context, applicationName: '트리핀', applicationVersion: appVersionNow, useRootNavigator: true);

/// 로그아웃(A4 — 닉네임 계정이면 확인 시트)
Future<void> signOutFromSettings(BuildContext context) => confirmSignOut(context);

/// 그래픽 확인(디버그 빌드만 — 라우트 /dev/gallery)
Future<void> openGallery(BuildContext context) => GoRouter.of(context).push<void>('/dev/gallery');

// ---------- 앱 버전 ----------

String? _version;

/// 'v0.1.0 (1)'(한 번 읽어 둠). 못 읽으면 kVersionFallback.
Future<String> appVersionText() async {
  final v = _version;
  if (v != null) return v;
  try {
    final info = await PackageInfo.fromPlatform();
    return _version = 'v${info.version} (${info.buildNumber})';
  } on Object {
    return kVersionFallback;
  }
}

/// 이미 읽은 버전(아직이면 kVersionFallback) — 첫 그림용
String get appVersionNow => _version ?? kVersionFallback;

// ---------- 웹 페이지 ----------

/// 시험에서 웹 페이지 열기를 가로챈다(null이면 진짜로 연다). true/false = 열림 여부.
@visibleForTesting
Future<bool> Function(Uri uri)? debugOpenWebPage;

/// 웹 페이지를 앱 안 브라우저(iOS SFSafariViewController)로 연다. 못 열면 토스트 '페이지를 열지 못했어요'.
Future<bool> openWebPage(String url) async {
  final uri = Uri.tryParse(url);
  var ok = false;
  if (uri != null) {
    try {
      final hook = debugOpenWebPage;
      ok = hook != null ? await hook(uri) : await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    } on Object {
      ok = false;
    }
  }
  if (!ok) toast(kPageOpenFail, tone: ToastTone.error);
  return ok;
}
