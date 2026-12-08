// 데이터 계층 열기(main이 runApp 전에 한 번, 명세 §4.10·§5.9-1).
//   final data = await openDataLayer();
//   runApp(ProviderScope(overrides: data.overrides, child: const TripinApp()));
//   // 앱 첫 build에서 ref.read(dataWiringProvider) 한 번, lifecycle은 data.poller.setForeground(...)
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/env.dart';
import '../config/user_agent.dart';
import '../util/prefs.dart';
import 'api/api_client.dart';
import 'api/endpoints.dart';
import 'api/sid_store.dart';
import 'cache/disk_cache.dart';
import 'cache/resource_cache.dart';
import 'models/models.dart';
import 'offline.dart';
import 'poll/poller.dart';
import 'providers.dart';

class DataLayer {
  DataLayer({
    required this.prefs,
    required this.sids,
    required this.offline,
    required this.api,
    required this.cache,
    required this.poller,
    this.disk,
  });

  final Prefs prefs;
  final SidStore sids;
  final OfflineState offline;
  final ApiClient api;
  final ResourceCache cache;
  final Poller poller;
  final DiskCache? disk;

  /// ProviderScope에 넣을 것.
  List<Override> get overrides => [
        prefsProvider.overrideWithValue(prefs),
        offlineProvider.overrideWithValue(offline),
        apiProvider.overrideWithValue(api),
        cacheProvider.overrideWithValue(cache),
        pollerProvider.overrideWithValue(poller),
        diskCacheProvider.overrideWithValue(disk),
      ];
}

/// 캐시·폴러를 API 하나에 묶는다(앱·시험 공통). disk가 있으면 받은 값을 마지막 사용자 id로 디스크에 남긴다.
DataLayer buildDataLayer({
  required ApiClient api,
  required Prefs prefs,
  DiskCache? disk,
  bool Function()? isEditing,
}) {
  final cache = ResourceCache(
    fetch: (k, {cancel, auth = ApiAuth.retry}) => fetchResource(api, k, cancel: cancel, auth: auth),
    onData: disk == null ? null : (k, v) => disk.scheduleWrite(k, encodeModel(v), userId: prefs.lastUserId),
  );
  final poller = Poller(cache: cache, loginAgain: api.loginAgain, isEditing: isEditing);
  return DataLayer(
    prefs: prefs,
    sids: api.sids,
    offline: api.offline,
    api: api,
    cache: cache,
    poller: poller,
    disk: disk,
  );
}

/// 앱: 설정·키체인·connectivity·디스크 캐시를 열고, 같은 사용자의 마지막 응답(session·saves·trips)을 캐시에 미리 넣는다
/// (200ms 안에 끝나지 않으면 기다리지 않음).
Future<DataLayer> openDataLayer() async {
  final prefs = await Prefs.open();
  final SidStore sids = (kDebugMode && Env.testSid.isNotEmpty) ? MemorySidStore(Env.testSid) : SecureSidStore();
  final offline = OfflineState()..attachConnectivity();
  var version = '0.1.0';
  var build = '1';
  try {
    final info = await PackageInfo.fromPlatform();
    version = info.version;
    build = info.buildNumber;
  } on Object {
    // 기본값으로
  }
  final api = ApiClient.create(
    sids: sids,
    offline: offline,
    userAgent: apiUserAgent(version: version, build: build, platform: currentPlatformName()),
  );
  final disk = DiskCache();
  final layer = buildDataLayer(api: api, prefs: prefs, disk: disk);
  final uid = prefs.lastUserId;
  if (uid != null) {
    final first = await disk.preload(uid);
    for (final e in first.entries) {
      layer.cache.put<Object>(e.key, e.value);
    }
  }
  return layer;
}
