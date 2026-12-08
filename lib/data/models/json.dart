// 안전 읽기 도우미(명세 §4.4). 없는 키·null·타입이 다른 값은 '없을 때' 값으로 읽고 예외를 던지지 않는다.
// 단 필수 키(req*)가 없거나 타입이 틀리면 FormatException.

typedef Json = Map<String, Object?>;

/// 모든 모델이 구현한다: 받은 모양 그대로 되돌림(디스크 캐시·같음 비교).
abstract interface class JsonModel {
  Json toJson();
}

/// 모델 하나 또는 모델 목록을 JSON 값으로(캐시 비교·디스크 캐시).
Object? encodeModel(Object? v) {
  if (v is JsonModel) return v.toJson();
  if (v is List) return [for (final x in v) encodeModel(x)];
  return v;
}

Json asMap(Object? v) => v is Map ? v.cast<String, Object?>() : const <String, Object?>{};

Json? asMapOrNull(Object? v) => v is Map ? v.cast<String, Object?>() : null;

String asString(Object? v, [String fallback = '']) => v is String ? v : fallback;

String? asStringOrNull(Object? v) => v is String ? v : null;

int asInt(Object? v, [int fallback = 0]) => asIntOrNull(v) ?? fallback;

int? asIntOrNull(Object? v) => v is num && v.isFinite ? v.toInt() : null;

double asDouble(Object? v, [double fallback = 0]) => asDoubleOrNull(v) ?? fallback;

double? asDoubleOrNull(Object? v) => v is num && v.isFinite ? v.toDouble() : null;

bool asBool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

bool? asBoolOrNull(Object? v) => v is bool ? v : null;

List<String> asStringList(Object? v) => v is List ? [for (final x in v) if (x is String) x] : const <String>[];

List<String>? asStringListOrNull(Object? v) => v is List ? asStringList(v) : null;

List<int>? asIntListOrNull(Object? v) =>
    v is List ? [for (final x in v) if (x is num && x.isFinite) x.toInt()] : null;

/// 객체 목록: Map이 아닌 항목은 건너뛴다.
List<M> asModelList<M>(Object? v, M Function(Json j) parse) =>
    v is List ? [for (final x in v) if (x is Map) parse(asMap(x))] : <M>[];

/// 필수 정수 키. 없거나 숫자가 아니면 FormatException.
int reqInt(Json j, String key) {
  final v = j[key];
  if (v is num && v.isFinite) return v.toInt();
  throw FormatException('필수 키 "$key"가 숫자가 아니에요', j);
}

/// 필수 글자 키. 없거나 글자가 아니면 FormatException.
String reqString(Json j, String key) {
  final v = j[key];
  if (v is String) return v;
  throw FormatException('필수 키 "$key"가 글자가 아니에요', j);
}

/// 필수 객체 키.
Json reqMap(Json j, String key) {
  final v = j[key];
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('필수 키 "$key"가 객체가 아니에요', j);
}

/// copyWith에서 'null로 바꿈'과 '그대로 둠'을 가르는 표식.
const Object kKeep = _Keep();

class _Keep {
  const _Keep();
}
