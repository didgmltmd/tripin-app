// 순수 Dart 통합 시험 하네스(명세 §10.6): 진짜 ApiClient + ResourceCache + TripinActions를 격리 백엔드 사본에 붙인다.
//   flutter test test/live --dart-define=TRIPIN_LIVE=1 --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3200
// - TRIPIN_LIVE가 없으면 모두 건너뜀(평소 flutter test가 백엔드 없이도 통과).
// - origin이 3100(공용 시연 백엔드)이거나 127.0.0.1·localhost가 아니면 시작 전에 실패(공용·운영 보호).
// - testWidgets를 쓰지 않고 test()만. 파일 맨 앞에서 HttpOverrides.global = null.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tripin/config/env.dart';
import 'package:tripin/data/api/api_client.dart';
import 'package:tripin/data/api/sid_store.dart';
import 'package:tripin/data/bootstrap.dart';
import 'package:tripin/data/cache/resource_cache.dart';
import 'package:tripin/data/offline.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/util/prefs.dart';

/// --dart-define=TRIPIN_LIVE=1(또는 true)일 때만 돈다.
const kLive = String.fromEnvironment('TRIPIN_LIVE') == '1' || bool.fromEnvironment('TRIPIN_LIVE');

String get liveOrigin => Env.apiOrigin;

/// 공용 시연 백엔드(3100)·운영 주소·로컬 밖이면 던진다.
void guardLiveOrigin() {
  final u = Uri.parse(liveOrigin);
  if (u.scheme != 'http' || !(u.host == '127.0.0.1' || u.host == 'localhost')) {
    throw StateError('통합 시험은 로컬 격리 백엔드에만: $liveOrigin');
  }
  if (u.port == 3100) throw StateError('3100은 공용 시연 백엔드(GET만) — 격리 사본(3200)을 띄워 주세요');
}

/// 격리 사본의 demo.json({sid, tripId, firstSave, linkToken}). 사본이 없으면 원본 복사본(.dev/pristine-demo.json).
Map<String, Object?> liveDemo() {
  final port = Uri.parse(liveOrigin).port;
  for (final p in ['.dev/backend-$port/data/demo.json', '.dev/pristine-demo.json']) {
    final f = File(p);
    if (f.existsSync()) return (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();
  }
  throw StateError('demo.json이 없어요(.dev/backend-$port/data/demo.json)');
}

/// 사용자 한 명(쿠키 하나)의 데이터 계층.
class LiveClient {
  LiveClient({String? sid}) : sids = MemorySidStore(sid) {
    api = ApiClient.create(sids: sids, offline: OfflineState(), origin: liveOrigin, readonly: false);
    final layer = buildDataLayer(api: api, prefs: Prefs.memory(), isEditing: () => false);
    cache = layer.cache;
    container = ProviderContainer(overrides: layer.overrides);
    container.read(dataWiringProvider);
  }

  final MemorySidStore sids;
  late final ApiClient api;
  late final ResourceCache cache;
  late final ProviderContainer container;

  TripinActions get actions => container.read(actionsProvider);
  SessionState get session => container.read(sessionProvider);

  void dispose() {
    container.read(pollerProvider).dispose();
    container.dispose();
  }
}
