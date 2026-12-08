// 요청 머리 User-Agent(명세 §4.2·§6.3). dart:io는 Latin-1 밖 글자가 든 머리를 보내기 전에 FormatException으로
// 거부하므로 ASCII만 쓴다(시험 test/unit/request_headers_test.dart).

/// 앱 번들 ID(명세 O1). 바뀌면 이 상수와 플랫폼 설정 네 곳.
const kBundleId = 'kr.tripin.app';

/// API 요청: 'TripinApp/0.1.0+1 (ios)'.
String apiUserAgent({required String version, required String build, required String platform}) =>
    asciiOnly('TripinApp/$version+$build ($platform)');

/// 지도 타일 요청: 'TripinApp/0.1.0+1 (kr.tripin.app)'. 연락처는 주인이 정한 뒤 '; +https://…'로 더한다.
String tileUserAgent({required String version, required String build}) =>
    asciiOnly('TripinApp/$version+$build ($kBundleId)');

/// 머리 값이 출력 가능한 ASCII(0x20~0x7E)인지.
bool isAsciiHeaderValue(String v) => v.codeUnits.every((c) => c >= 0x20 && c <= 0x7e);

/// ASCII 밖 글자를 '?'로 바꾼다(버전 글자에 이상한 값이 들어와도 요청이 깨지지 않게).
String asciiOnly(String v) => String.fromCharCodes(v.codeUnits.map((c) => c >= 0x20 && c <= 0x7e ? c : 0x3f));
