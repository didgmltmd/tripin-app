// 부트스트랩(명세 §2.3 main.dart): 바인딩 → 데이터 계층 열기(설정·키체인·connectivity·디스크 첫 그림) → 이미지·타일 설정
// → 차가운 시작 딥링크 받기 → ProviderScope → runApp.
import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'config/user_agent.dart';
import 'data/bootstrap.dart';
import 'data/providers.dart';
import 'platform/kakao.dart';
import 'ui/map/paper_tile_provider.dart';
import 'ui/reel/reel_video_store.dart';
import 'ui/reel/session_image.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final data = await openDataLayer();
  SessionImage.configure(api: data.api, disk: data.disk);
  ReelVideoStore.configure(api: data.api, disk: data.disk);
  try {
    final info = await PackageInfo.fromPlatform();
    PaperTileProvider.userAgent = tileUserAgent(version: info.version, build: info.buildNumber);
  } on Object {
    // 기본 User-Agent 그대로
  }
  unawaited(initKakao()); // 카카오 앱 키가 든 빌드만(없으면 아무것도 안 함)
  PaperTileProvider.cacheDir = () async => Directory('${(await getApplicationCacheDirectory()).path}${Platform.pathSeparator}tiles');
  Uri? initialLink;
  try {
    initialLink = await AppLinks().getInitialLink().timeout(const Duration(milliseconds: 300));
  } on Object {
    initialLink = null;
  }
  runApp(
    ProviderScope(
      overrides: [...data.overrides, signOutUiProvider.overrideWithValue(defaultSignOutUi)],
      child: TripinApp(initialLink: initialLink),
    ),
  );
}
