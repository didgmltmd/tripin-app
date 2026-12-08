// dio 운반을 흉내 내는 어댑터(ApiClient 단위 시험: 쿠키·머리·오류 변환). 네트워크를 쓰지 않는다.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

class AdapterReply {
  AdapterReply(this.status, this.body, {this.headers = const {}});

  final int status;

  /// String이면 그대로, 그 밖은 JSON으로
  final Object? body;
  final Map<String, List<String>> headers;
}

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  /// 요청 하나 → 답(예외를 던지면 연결 실패처럼)
  AdapterReply Function(RequestOptions o, Object? body) handler;
  final requests = <RequestOptions>[];
  final bodies = <Object?>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    Object? body;
    if (requestStream != null) {
      final bytes = <int>[];
      await for (final c in requestStream) {
        bytes.addAll(c);
      }
      final text = utf8.decode(bytes);
      body = text.isEmpty ? null : jsonDecode(text);
    }
    bodies.add(body);
    final r = handler(options, body);
    final text = r.body is String ? r.body! as String : jsonEncode(r.body);
    final headers = {
      'content-type': [r.body is String ? 'text/plain; charset=utf-8' : 'application/json; charset=utf-8'],
      ...r.headers,
    };
    return ResponseBody.fromString(text, r.status, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}
