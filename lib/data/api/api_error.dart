// API 오류 종류·사용자 문구(웹 lib/api.ts의 ApiError·errorText·isQuietError).

enum ApiCode { offline, unauthorized, notFound, badRequest, server, aborted, cancelled }

class ApiError implements Exception {
  const ApiError(this.status, this.code, this.message, [this.data = const {}]);

  final int status;
  final ApiCode code;

  /// 사용자에게 보일 수 있는 문구(한글이 든 서버 문구 또는 kServerText·kOfflineText, 조용한 오류는 '')
  final String message;

  /// 서버 응답 본문(400 {ok:false,status} 등)
  final Map<String, Object?> data;

  @override
  String toString() => 'ApiError($status, ${code.name}, $message)';
}

const kOfflineText = '인터넷 연결을 확인해 주세요';
const kServerText = '잠시 문제가 생겼어요';

final _hangul = RegExp('[가-힣]');

/// 글자에 한글이 있는지(영어 원문 오류를 화면에 보이지 않는 판단).
bool hasHangul(String s) => _hangul.hasMatch(s);

/// 사용자에게 보일 문구. aborted·cancelled → '' / offline → kOfflineText / 한글이 든 서버 문구 → 그대로 / 그 밖 → kServerText.
String errorText(Object? e) {
  if (e is ApiError) {
    if (e.code == ApiCode.aborted || e.code == ApiCode.cancelled) return '';
    if (e.code == ApiCode.offline) return kOfflineText;
    return e.message.isNotEmpty && hasHangul(e.message) ? e.message : kServerText;
  }
  return kServerText;
}

/// 조용히 넘길 오류(화면을 떠남·로그인 시트를 닫음). 토스트를 띄우지 않는다.
bool isQuietError(Object? e) => e is ApiError && (e.code == ApiCode.aborted || e.code == ApiCode.cancelled);

/// 그 종류의 ApiError인지.
bool isApiError(Object? e, [ApiCode? code]) => e is ApiError && (code == null || e.code == code);

/// 상태 코드 → 종류(웹 codeFor).
ApiCode codeForStatus(int status) {
  if (status == 401 || status == 403) return ApiCode.unauthorized;
  if (status == 404) return ApiCode.notFound;
  if (status >= 500) return ApiCode.server;
  return ApiCode.badRequest;
}
