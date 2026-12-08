// 세션(누가 로그인했는지·인스타 연결·서버 기능)(웹 lib/session.ts, 명세 §4.7).
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_client.dart';
import 'api/endpoints.dart';
import 'models/models.dart';
import 'providers.dart';

/// idle: 아직 확인 전. loading: 첫 확인 중. ok: 마지막 확인 성공.
/// offline·error: 마지막 확인 실패(로그아웃으로 뭉개지 않는다 — user는 직전 값 그대로).
enum SessionStatus { idle, loading, ok, offline, error }

@immutable
class SessionState {
  const SessionState({
    this.user,
    this.links = const [],
    this.methods = const [],
    this.providers = const {},
    this.account,
    this.features = const SessionFeatures(),
    this.status = SessionStatus.idle,
  });

  factory SessionState.fromSession(Session s, SessionStatus status) => SessionState(
        user: s.user,
        links: s.links,
        methods: s.methods,
        providers: s.providers,
        account: s.account,
        features: s.features,
        status: status,
      );

  final User? user;
  final List<Link> links;
  final List<String> methods;
  final Map<String, bool> providers;
  final String? account;
  final SessionFeatures features;
  final SessionStatus status;

  bool get signedIn => user != null;

  SessionState copyWith({Object? user = kKeep, List<Link>? links, List<String>? methods, SessionStatus? status}) =>
      SessionState(
        user: identical(user, kKeep) ? this.user : user as User?,
        links: links ?? this.links,
        methods: methods ?? this.methods,
        providers: providers,
        account: account,
        features: features,
        status: status ?? this.status,
      );

  Json _sig() => {
        'user': user?.toJson(),
        'links': [for (final l in links) l.toJson()],
        'methods': methods,
        'providers': providers,
        'account': account,
        'features': features.toJson(),
        'status': status.name,
      };

  @override
  bool operator ==(Object other) =>
      other is SessionState && const DeepCollectionEquality().equals(_sig(), other._sig());

  @override
  int get hashCode => const DeepCollectionEquality().hash(_sig());
}

class SessionController extends Notifier<SessionState> {
  Future<SessionStatus>? _inflight;

  /// 사용자 id가 바뀌었을 때(다른 계정·세션 끊김) — 이미지 캐시 비우기 등 화면 쪽 정리(F가 넣음).
  VoidCallback? onUserChanged;

  @override
  SessionState build() {
    // 디스크 첫 그림으로 미리 넣은 세션이 있으면 그것부터(확인 전이라 idle).
    final cached = ref.read(cacheProvider).peek<Session>(ResKey.session);
    return cached == null ? const SessionState() : SessionState.fromSession(cached, SessionStatus.idle);
  }

  User? get user => state.user;

  /// GET /session으로 다시 확인한다. 진행 중이면 같은 Future. 실패를 로그아웃으로 뭉개지 않는다.
  Future<SessionStatus> refresh() {
    final running = _inflight;
    if (running != null) return running;
    final f = _refresh();
    _inflight = f;
    unawaited(f.whenComplete(() {
      if (identical(_inflight, f)) _inflight = null;
    }));
    return f;
  }

  Future<SessionStatus> _refresh() async {
    if (state.status == SessionStatus.idle) _set(state.copyWith(status: SessionStatus.loading));
    final api = ref.read(apiProvider);
    final cache = ref.read(cacheProvider);
    final prefs = ref.read(prefsProvider);
    try {
      final s = await api.getSession();
      final prevId = state.user?.id;
      if (prevId != null && s.user?.id != prevId) {
        cache.clearAll();
        onUserChanged?.call();
      }
      prefs.lastSignedIn = s.user != null;
      if (s.user != null) prefs.lastUserId = s.user!.id;
      _set(SessionState.fromSession(s, SessionStatus.ok));
      cache.put<Session>(ResKey.session, s);
      return SessionStatus.ok;
    } on ApiError catch (e) {
      final r = e.code == ApiCode.offline ? SessionStatus.offline : SessionStatus.error;
      _set(state.copyWith(status: r));
      return r;
    }
  }

  /// 로그아웃·401 취소: 사람 정보만 비운다(서버 기능·공급자 키·서비스 계정 이름은 그대로).
  void clearSession() {
    ref.read(prefsProvider).lastSignedIn = false;
    _set(state.copyWith(user: null, links: const [], methods: const []));
  }

  /// 첫 확인이 끝나기 전 '로그인돼 있을 것 같은지'(첫 화면 모양 고르기에만, 권한 판단 금지).
  bool expectSignedIn() => ref.read(prefsProvider).lastSignedIn;

  void _set(SessionState next) {
    if (next == state) return;
    state = next;
  }
}
