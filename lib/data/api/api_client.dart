// dio 한 겹: 쿠키 sid, 오류 변환, 오프라인 신호, 401 다시 로그인(웹 lib/api.ts, 명세 §4.2).
// 화면은 이 파일을 직접 부르지 않고 endpoints.dart의 타입 붙은 함수를 부른다(흐름 화면의 읽기만 예외, §4.6).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../config/env.dart';
import '../../config/user_agent.dart';
import '../../copy/login_copy.dart';
import '../models/session.dart';
import '../offline.dart';
import 'api_error.dart';
import 'sid_store.dart';

export 'package:dio/dio.dart' show CancelToken;

export '../../copy/login_copy.dart' show LoginReason;
export 'api_error.dart';

/// retry(기본): 401이면 다시 로그인 시트를 열고 한 번 다시 보낸다. none: 401을 그대로 던진다(세션·폴러).
enum ApiAuth { retry, none }

/// 운반 결과 하나(상태 코드 + 해석한 본문). FakeApi가 [ApiClient.send]를 바꿔 끼운다.
class RawResponse {
  const RawResponse(this.status, this.data, {this.parsed = true});

  final int status;

  /// JSON 해석 결과(해석 실패면 null, parsed false)
  final Object? data;
  final bool parsed;
}

/// 시연 서버(readonly)에서 쓰기를 막을 때의 문구.
const kReadonlyText = '시연 서버에서는 바꿀 수 없어요';

class ApiClient {
  ApiClient({
    required this.dio,
    required this.sids,
    required this.offline,
    bool? readonly,
    this.retryDelay = const Duration(seconds: 1),
  }) : readonly = readonly ?? Env.isReadonly {
    dio.interceptors.add(_SidCookies(this));
  }

  /// 앱·통합 시험용: 명세 §4.2의 BaseOptions로 dio를 만든다.
  factory ApiClient.create({
    required SidStore sids,
    required OfflineState offline,
    String origin = Env.apiOrigin,
    String? userAgent,
    bool? readonly,
    HttpClientAdapter? adapter,
    Duration retryDelay = const Duration(seconds: 1),
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: '$origin/api',
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 10),
        responseType: ResponseType.json,
        validateStatus: (_) => true,
        headers: {
          'accept': 'application/json',
          'user-agent': userAgent ?? apiUserAgent(version: '0.1.0', build: '1', platform: currentPlatformName()),
        },
      ),
    );
    if (adapter != null) dio.httpClientAdapter = adapter;
    return ApiClient(dio: dio, sids: sids, offline: offline, readonly: readonly, retryDelay: retryDelay);
  }

  final Dio dio;
  final SidStore sids;
  final OfflineState offline;

  /// true면 GET 아닌 요청을 보내기 전에 막는다(Env.flavor == 'readonly').
  final bool readonly;

  /// 읽기(GET)의 server 오류를 한 번 다시 보내기 전 기다림.
  final Duration retryDelay;

  // ---------- sid ----------

  String? _sid;
  bool _sidLoaded = false;
  Future<void>? _sidLoading;

  /// 지금 sid(처음 한 번 저장소에서 읽음).
  Future<String?> currentSid() async {
    if (!_sidLoaded) {
      _sidLoading ??= () async {
        final v = await sids.read();
        if (!_sidLoaded) {
          _sid = v;
          _sidLoaded = true;
        }
      }();
      await _sidLoading;
    }
    return _sid;
  }

  /// sid를 바꾼다(같으면 저장소에 쓰지 않음). null이면 지움.
  Future<void> setSid(String? v) async {
    final next = (v == null || v.isEmpty) ? null : v;
    if (_sidLoaded && next == _sid) return;
    _sid = next;
    _sidLoaded = true;
    if (next == null) {
      await sids.clear();
    } else {
      await sids.write(next);
    }
  }

  /// 로그아웃: sid 지움.
  Future<void> clearSid() => setSid(null);

  /// 프레임 이미지 등 dio 밖 요청에 붙일 머리(쿠키).
  Future<Map<String, String>> authHeaders() async {
    final sid = await currentSid();
    return sid == null ? const {} : {'cookie': 'sid=$sid'};
  }

  /// 응답의 set-cookie 머리들을 읽어 sid를 저장·삭제한다. 다른 쿠키(oauth_state)는 무시.
  Future<void> readSetCookies(List<String>? headers) async {
    if (headers == null) return;
    for (final raw in headers) {
      final parsed = parseSidCookie(raw);
      if (parsed == null) continue;
      await setSid(parsed.expired ? null : parsed.value);
    }
  }

  // ---------- 401: 다시 로그인(시트는 한 번에 하나) ----------

  Future<User?> Function(LoginReason reason)? _loginHandler;
  Future<void> Function()? _leaveHandler;
  Future<User?>? _relogin;
  final _cancelHooks = <VoidCallback>{};

  /// 셸·인증(F)이 앱 시작 때 한 번 등록한다. leave: 시트를 닫았을 때 갈 곳(router.go('/onboarding')).
  void setLoginHandler(Future<User?> Function(LoginReason reason)? fn, {Future<void> Function()? leave}) {
    _loginHandler = fn;
    _leaveHandler = leave;
  }

  /// 401 다시 로그인을 닫았을 때(취소) 비울 것(캐시·세션). 해제 함수를 돌려준다.
  VoidCallback onLoginCancel(VoidCallback fn) {
    _cancelHooks.add(fn);
    return () => _cancelHooks.remove(fn);
  }

  /// 다시 로그인 시트를 연다. 진행 중이면 같은 Future. 닫으면 leave → 취소 훅 → null.
  Future<User?> loginAgain() {
    final running = _relogin;
    if (running != null) return running;
    final handler = _loginHandler;
    if (handler == null) return Future.value(null);
    final f = () async {
      User? user;
      try {
        user = await handler(LoginReason.expired);
      } on Object {
        user = null;
      }
      if (user == null) await _leaveExpired();
      return user;
    }();
    _relogin = f;
    unawaited(f.whenComplete(() {
      if (identical(_relogin, f)) _relogin = null;
    }));
    return f;
  }

  Future<void> _leaveExpired() async {
    final leave = _leaveHandler;
    if (leave != null) {
      try {
        await leave();
      } on Object {
        // 이동이 실패해도 세션·캐시는 비운다.
      }
    }
    for (final fn in [..._cancelHooks]) {
      try {
        fn();
      } on Object {
        // 다음 정리를 막지 않는다.
      }
    }
  }

  // ---------- 요청 ----------

  /// '/api' + path. 응답 JSON을 parse로 바꿔 돌려주고 실패는 ApiError로 던진다.
  Future<R> call<R>(
    String path, {
    String method = 'GET',
    Object? body,
    CancelToken? cancel,
    ApiAuth auth = ApiAuth.retry,
    required R Function(Object? json) parse,
  }) async {
    final json = await _call(path, method: method, body: body, cancel: cancel, auth: auth, retryServer: method == 'GET');
    try {
      return parse(json);
    } on FormatException catch (e) {
      // 해석 실패는 status 0 + data['parse'](진단용 — 문구만, 응답 본문은 담지 않음)
      throw ApiError(0, ApiCode.server, kServerText, {'parse': parseFailureText(e)});
    } on TypeError catch (e) {
      throw ApiError(0, ApiCode.server, kServerText, {'parse': parseFailureText(e)});
    }
  }

  Future<Object?> _call(
    String path, {
    required String method,
    Object? body,
    CancelToken? cancel,
    required ApiAuth auth,
    required bool retryServer,
  }) async {
    if (cancel?.isCancelled ?? false) throw const ApiError(0, ApiCode.aborted, '');
    if (method != 'GET' && readonly) throw const ApiError(0, ApiCode.badRequest, kReadonlyText);
    if (method != 'GET' && offline.isOffline) throw const ApiError(0, ApiCode.offline, kOfflineText);

    final RawResponse res;
    try {
      res = await send(path, method: method, body: body, cancel: cancel);
    } on ApiError catch (e) {
      if (e.code == ApiCode.offline) offline.set(true);
      rethrow;
    }
    // 응답이 왔으면 연결은 살아 있다.
    offline.set(false);

    final data = res.data;
    final record = data is Map ? data.cast<String, Object?>() : const <String, Object?>{};
    if (res.status >= 200 && res.status < 300) {
      // 204(본문 없음 — 동선 신고·숨기기)는 본문을 읽지 않는 성공. 그 밖의 2xx인데 JSON이 아니면 서버 오류로 본다.
      if (res.status == 204) return null;
      if (!res.parsed) throw ApiError(res.status, ApiCode.server, kServerText);
      return data;
    }

    if (res.status == 401 && auth == ApiAuth.retry && _loginHandler != null) {
      final user = await loginAgain();
      if (cancel?.isCancelled ?? false) throw const ApiError(0, ApiCode.aborted, '');
      if (user != null) {
        return _call(path, method: method, body: body, cancel: cancel, auth: ApiAuth.none, retryServer: retryServer);
      }
      throw ApiError(401, ApiCode.cancelled, '', record);
    }

    final code = codeForStatus(res.status);
    if (code == ApiCode.server && retryServer) {
      await Future<void>.delayed(retryDelay);
      if (cancel?.isCancelled ?? false) throw const ApiError(0, ApiCode.aborted, '');
      return _call(path, method: method, body: body, cancel: cancel, auth: auth, retryServer: false);
    }
    final raw = record['error'] is String ? record['error']! as String : '';
    throw ApiError(res.status, code, hasHangul(raw) ? raw : kServerText, record);
  }

  /// 운반 한 번(dio). 연결 실패·시간 초과 → ApiError(offline), 취소 → ApiError(aborted).
  @protected
  Future<RawResponse> send(String path, {required String method, Object? body, CancelToken? cancel}) async {
    final Response<Object?> res;
    try {
      res = await dio.request<Object?>(
        path,
        data: body,
        cancelToken: cancel,
        options: Options(method: method, contentType: body != null ? 'application/json' : null),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel || (cancel?.isCancelled ?? false)) {
        throw const ApiError(0, ApiCode.aborted, '');
      }
      final r = e.response;
      if (r != null && e.error is FormatException) {
        // 응답은 왔는데 JSON이 아님
        return RawResponse(r.statusCode ?? 0, null, parsed: false);
      }
      throw const ApiError(0, ApiCode.offline, kOfflineText);
    }
    var data = res.data;
    var parsed = true;
    if (data is String) {
      if (data.isEmpty) {
        parsed = false;
        data = null;
      } else {
        try {
          data = jsonDecode(data);
        } on FormatException {
          parsed = false;
          data = null;
        }
      }
    } else if (data == null) {
      parsed = false;
    }
    return RawResponse(res.statusCode ?? 0, data, parsed: parsed);
  }
}

/// 응답 해석 실패의 진단 글(형식 오류는 문구만 — 원문 JSON(캡션 등)을 담지 않게, 그 밖은 앞 120자).
String parseFailureText(Object e) {
  final t = e is FormatException ? 'FormatException: ${e.message}' : e.toString();
  return t.length > 120 ? '${t.substring(0, 120)}…' : t;
}

/// 이 기기 플랫폼 이름(User-Agent).
String currentPlatformName() {
  try {
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    return Platform.operatingSystem;
  } on Object {
    return 'unknown';
  }
}

/// set-cookie 한 줄에서 sid를 읽는다. sid가 아니면 null.
({String value, bool expired})? parseSidCookie(String raw, {DateTime? now}) {
  final parts = raw.split(';');
  final first = parts.first;
  final eq = first.indexOf('=');
  if (eq < 0) return null;
  if (first.substring(0, eq).trim() != 'sid') return null;
  final value = first.substring(eq + 1).trim();
  int? maxAge;
  DateTime? expires;
  for (final attr in parts.skip(1)) {
    final a = attr.trim();
    final i = a.indexOf('=');
    final k = (i < 0 ? a : a.substring(0, i)).trim().toLowerCase();
    final v = i < 0 ? '' : a.substring(i + 1).trim();
    if (k == 'max-age') maxAge = int.tryParse(v);
    if (k == 'expires') {
      try {
        expires = HttpDate.parse(v);
      } on Object {
        expires = null;
      }
    }
  }
  var expired = value.isEmpty;
  if (maxAge != null) {
    if (maxAge <= 0) expired = true;
  } else if (expires != null && expires.isBefore(now ?? DateTime.now())) {
    expired = true;
  }
  return (value: value, expired: expired);
}

/// 요청마다 cookie: sid=<값>(값이 있을 때만), 응답마다 set-cookie 읽기.
class _SidCookies extends Interceptor {
  _SidCookies(this.client);

  final ApiClient client;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final sid = await client.currentSid();
    if (sid != null) options.headers['cookie'] = 'sid=$sid';
    handler.next(options);
  }

  @override
  Future<void> onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) async {
    await client.readSetCookies(response.headers['set-cookie']);
    handler.next(response);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final r = err.response;
    if (r != null) await client.readSetCookies(r.headers['set-cookie']);
    handler.next(err);
  }
}
