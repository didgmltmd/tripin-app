// Riverpod 공급자 전부(명세 §4.6). 화면은 ref.watch(...)로 그리고, 쓰기는 ref.read(actionsProvider).xxx()만 부른다.
// 코드 생성 없이 Provider/Notifier만(riverpod 2.6.1).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../util/prefs.dart';
import 'actions.dart';
import 'api/api_client.dart';
import 'api/endpoints.dart';
import 'cache/disk_cache.dart';
import 'cache/resource_cache.dart';
import 'models/models.dart';
import 'offline.dart';
import 'poll/poller.dart';
import 'relocating.dart';
import 'session_controller.dart';

export 'actions.dart' show MySave, TripinActions, mineOrUnknown;
export 'cache/resource_cache.dart' show ResKey, ResKeyPrefix, ResState;
export 'session_controller.dart' show SessionController, SessionState, SessionStatus;

// ---------- main에서 넣는 것(openDataLayer().overrides) ----------

final apiProvider = Provider<ApiClient>((ref) => throw StateError('apiProvider는 main에서 넣는다(시험은 override)'));
final cacheProvider = Provider<ResourceCache>((ref) => throw StateError('cacheProvider는 main에서 넣는다(시험은 override)'));
final pollerProvider = Provider<Poller>((ref) => throw StateError('pollerProvider는 main에서 넣는다(시험은 override)'));

/// `ValueListenable<bool>` — 오프라인 띠가 구독
final offlineProvider = Provider<OfflineState>((ref) => throw StateError('offlineProvider는 main에서 넣는다(시험은 override)'));

/// 기기 설정(기본 메모리 — 앱은 Prefs.open()으로 넣음)
final prefsProvider = Provider<Prefs>((ref) => Prefs.memory());

/// 응답·이미지 디스크 캐시(기본 없음 — 앱은 DiskCache()로 넣음. 위젯 시험은 없음이라 타이머가 남지 않는다)
final diskCacheProvider = Provider<DiskCache?>((ref) => null);

/// 로그아웃 뒤 화면 쪽 정리: 열린 시트 모두 닫기 → router.go('/onboarding') → 토스트 '로그아웃했어요'(F가 앱에서 넣음).
final signOutUiProvider = Provider<Future<void> Function()>((ref) => () async {});

// ---------- 세션 ----------

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);

// ---------- 공항 표 ----------

/// 공항 코드 → 공항(GET /airports). 앱이 켜져 있는 동안 한 번 받는다. 못 받으면 빈 표(코드 글자 그대로 보임) —
/// 항공편·숙소 시트가 열릴 때 표가 비어 있으면 다시 받는다(ref.invalidate).
final airportsProvider = FutureProvider<Map<String, Airport>>((ref) async {
  try {
    final list = await ref.watch(apiProvider).getAirports();
    return {for (final a in list) a.code.toUpperCase(): a};
  } on Object {
    return const {};
  }
});

// ---------- 추천(내 저장에서 이 여행에 어울리는 곳) ----------

/// GET /trips/:id/suggestions. 그 여행에 담긴 장소가 바뀌면 다시 받는다(담은 곳은 서버가 뺀다). 못 받으면 빈 목록 — 추천 줄은 조용히 숨는다.
final suggestionsProvider = FutureProvider.autoDispose.family<List<Suggestion>, int>((ref, tripId) async {
  ref.watch(cachedProvider(ResKey.trip(tripId)).select((s) => (s.data as TripDetail?)?.places.map((p) => p.save.id).join(',')));
  try {
    return await ref.watch(apiProvider).getSuggestions(tripId);
  } on Object {
    return const [];
  }
});

// ---------- 여행에 딸린 그 밖의 자료(화면이 열릴 때 받고, 쓰기 뒤 actions가 무효화한다) ----------

/// 취향 문항(제목·선택지). 앱이 켜져 있는 동안 한 번.
final prefQuestionsProvider = FutureProvider<List<PrefQuestion>>((ref) => ref.watch(apiProvider).getPrefQuestions());

final tripPrefsProvider =
    FutureProvider.autoDispose.family<TripPrefs, int>((ref, tripId) => ref.watch(apiProvider).getTripPrefs(tripId));

final conditionsProvider =
    FutureProvider.autoDispose.family<ConditionsView, int>((ref, tripId) => ref.watch(apiProvider).getConditions(tripId));

final expensesProvider =
    FutureProvider.autoDispose.family<ExpenseList, int>((ref, tripId) => ref.watch(apiProvider).getExpenses(tripId));

final settlementProvider =
    FutureProvider.autoDispose.family<Settlement, int>((ref, tripId) => ref.watch(apiProvider).getSettlement(tripId));

final budgetProvider =
    FutureProvider.autoDispose.family<Budget, int>((ref, tripId) => ref.watch(apiProvider).getBudget(tripId));

final stayAreasProvider =
    FutureProvider.autoDispose.family<StayAreas, int>((ref, tripId) => ref.watch(apiProvider).getStayAreas(tripId));

/// 여행 날짜의 공휴일·혼잡 시기. 못 받으면 빈 값(안내 줄이 조용히 숨는다).
final calendarProvider = FutureProvider.autoDispose.family<CalendarInfo, ({String from, String to})>((ref, range) async {
  try {
    return await ref.watch(apiProvider).getCalendar(range.from, range.to);
  } on Object {
    return const CalendarInfo();
  }
});

final splitsProvider =
    FutureProvider.autoDispose.family<SplitsView, int>((ref, tripId) => ref.watch(apiProvider).getSplits(tripId));

final shareProvider =
    FutureProvider.autoDispose.family<RouteShare?, int>((ref, tripId) => ref.watch(apiProvider).getShare(tripId));

final sharedRouteProvider =
    FutureProvider.autoDispose.family<SharedRouteResult, String>((ref, slug) => ref.watch(apiProvider).getSharedRoute(slug));

/// 여행 기록 영상 상태(만드는 중이면 시트가 잠시 뒤 다시 받는다).
final recapProvider = FutureProvider.autoDispose.family<RecapInfo, int>((ref, tripId) => ref.watch(apiProvider).getRecap(tripId));

/// 같은 도시의 공개 동선 추천. 못 받으면 빈 목록(줄이 조용히 숨는다).
final routeSuggestionsProvider = FutureProvider.autoDispose.family<RouteSuggestions, int>((ref, tripId) async {
  try {
    return await ref.watch(apiProvider).getRouteSuggestions(tripId);
  } on Object {
    return const RouteSuggestions();
  }
});

// ---------- 자원(웹 React Query 키와 1:1) ----------

/// 캐시 키 하나에 붙는다: 지금 값부터 그리고, 처음 구독될 때마다 뒤에서 한 번 받는다(웹 staleTime 0).
ResState<V> _bindRes<V>(Ref<Object?> ref, ResKey key, void Function(ResState<V> s) emit, {bool fetch = true}) {
  final cache = ref.watch(cacheProvider);
  final l = cache.listen(key);
  var alive = true;
  void cb() {
    if (alive) emit(cache.read<V>(key));
  }

  l.addListener(cb);
  ref.onDispose(() {
    alive = false;
    l.removeListener(cb);
  });
  if (fetch) {
    scheduleMicrotask(() {
      if (!alive) return;
      unawaited(cache.load<V>(key, force: true).then<void>((_) {}, onError: (Object _) {}));
    });
  }
  return cache.read<V>(key);
}

/// saves·trips 같은 인자 없는 자원.
class ResNotifier<V> extends AutoDisposeNotifier<ResState<V>> {
  ResNotifier(this.resKey);

  final ResKey resKey;

  @override
  ResState<V> build() => _bindRes<V>(ref, resKey, (s) => state = s);

  /// 당겨서 새로 고침·다시 시도: 지금 바로 다시 받는다(오류는 던짐).
  Future<V> refresh() => ref.read(cacheProvider).load<V>(resKey, force: true);
}

/// 여행 상세. id <= 0이면 받지 않는다. 받는 중 404면 ApiError(notFound) 상태 → T4가 X tripNotFound.
class TripNotifier extends AutoDisposeFamilyNotifier<ResState<TripDetail>, int> {
  @override
  ResState<TripDetail> build(int arg) {
    if (arg <= 0) return const ResState<TripDetail>();
    return _bindRes<TripDetail>(ref, ResKey.trip(arg), (s) => state = s);
  }

  Future<TripDetail> refresh() => ref.read(cacheProvider).load<TripDetail>(ResKey.trip(arg), force: true);
}

/// 여행 일정. 다시 받는 조건(장소 서명·3초 디바운스)은 일정 탭이 invalidate로 정한다.
class PlanNotifier extends AutoDisposeFamilyNotifier<ResState<Plan>, int> {
  @override
  ResState<Plan> build(int arg) {
    if (arg <= 0) return const ResState<Plan>();
    return _bindRes<Plan>(ref, ResKey.plan(arg), (s) => state = s);
  }

  Future<Plan> refresh() => ref.read(cacheProvider).load<Plan>(ResKey.plan(arg), force: true);
}

final savesProvider = NotifierProvider.autoDispose<ResNotifier<List<Save>>, ResState<List<Save>>>(
  () => ResNotifier<List<Save>>(ResKey.saves),
);
final tripsProvider = NotifierProvider.autoDispose<ResNotifier<List<Trip>>, ResState<List<Trip>>>(
  () => ResNotifier<List<Trip>>(ResKey.trips),
);
final tripProvider = NotifierProvider.autoDispose.family<TripNotifier, ResState<TripDetail>, int>(TripNotifier.new);
final planProvider = NotifierProvider.autoDispose.family<PlanNotifier, ResState<Plan>, int>(PlanNotifier.new);

/// 받지 않고 캐시만 구독(웹 useCached). 예: 여행 상세 행이 saves 캐시로 내 저장인지, 시트가 trips 캐시로 여행 이름.
final cachedProvider = Provider.autoDispose.family<ResState<Object?>, ResKey>((ref, key) {
  final cache = ref.watch(cacheProvider);
  final l = cache.listen(key);
  void cb() => ref.invalidateSelf();
  l.addListener(cb);
  ref.onDispose(() => l.removeListener(cb));
  return cache.read<Object?>(key);
});

/// 받지 않는 saves 캐시 값(없으면 null).
final cachedSavesProvider =
    Provider.autoDispose<List<Save>?>((ref) => ref.watch(cachedProvider(ResKey.saves)).data as List<Save>?);

/// 받지 않는 trips 캐시 값(없으면 null).
final cachedTripsProvider =
    Provider.autoDispose<List<Trip>?>((ref) => ref.watch(cachedProvider(ResKey.trips)).data as List<Trip>?);

// ---------- 쓰기·보류 표시·내 저장 ----------

final actionsProvider = Provider<TripinActions>((ref) => TripinActions(ref.watch(apiProvider), ref.watch(cacheProvider), ref));

/// isRelocating(saveId). 캐시 받기(화면 받기·폴러 회차)마다 풀 조건을 센다.
final relocatingProvider = ChangeNotifierProvider<Relocating>((ref) {
  final r = Relocating();
  final off = ref.watch(cacheProvider).addFetchListener(r.check);
  ref.onDispose(off);
  return r;
});

/// yes|no|unknown(웹 mySaveState). saves 캐시가 도착·변경되면 다시 계산(받지는 않음).
final mySaveProvider = Provider.autoDispose.family<MySave, int>((ref, saveId) {
  final cache = ref.watch(cacheProvider);
  final l = cache.listen(ResKey.saves);
  void cb() => ref.invalidateSelf();
  l.addListener(cb);
  ref.onDispose(() => l.removeListener(cb));
  return mySaveStateOf(cache, saveId);
});

// ---------- 연결(앱 시작 때 한 번 읽는다) ----------

/// 401 취소 훅(캐시·세션 비움), 다시 연결(보이는 자원 다시 받기 + 폴러 즉시 1회), 가입·다시 로그인 → 폴러 재개.
/// 앱(F)은 시작 때 `ref.read(dataWiringProvider)`를 한 번 부른다. 통합 시험도 같다.
final dataWiringProvider = Provider<void>((ref) {
  final api = ref.watch(apiProvider);
  final cache = ref.watch(cacheProvider);
  final offline = ref.watch(offlineProvider);
  Poller? poller;
  try {
    poller = ref.watch(pollerProvider);
  } on Object {
    poller = null;
  }
  bool polled(ResKey k) => poller?.pollingKeys.contains(k) ?? false;

  final offCancel = api.onLoginCancel(() {
    ref.read(relocatingProvider).stopAll();
    cache.clearAll();
    ref.read(sessionProvider.notifier).clearSession();
  });
  final offRetry = offline.onRetry(() {
    unawaited(cache.refetchActive(except: polled));
    poller?.tickAllNow();
  });
  var wasOffline = offline.isOffline;
  void onOffline() {
    final now = offline.isOffline;
    if (wasOffline && !now) unawaited(cache.refetchActive(except: polled));
    wasOffline = now;
  }

  offline.addListener(onOffline);
  ref.listen<SessionState>(sessionProvider, (prev, next) {
    if (prev?.user == null && next.user != null) poller?.onSignedIn();
  });
  ref.onDispose(() {
    offCancel();
    offRetry();
    offline.removeListener(onOffline);
  });
});
