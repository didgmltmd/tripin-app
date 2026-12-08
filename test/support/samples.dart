// 시험·골든 견본 자료: 고정 자료(test/fixtures/api)의 저장·여행을 읽고, 상태 변형(찾는 중·위치 없음·장소 없음·프레임 있음)을 만든다.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:tripin/data/models/models.dart';

import 'fake_api.dart' show readFixture;

List<Save> fixtureSaves() =>
    ((readFixture('api/saves.json') as Map)['saves'] as List).map((x) => Save.fromJson((x as Map).cast<String, Object?>())).toList();

List<Trip> fixtureTrips() =>
    ((readFixture('api/trips.json') as Map)['trips'] as List).map((x) => Trip.fromJson((x as Map).cast<String, Object?>())).toList();

Save _mut(Save s, Map<String, Object?> Function(Map<String, Object?> j) f) => Save.fromJson(f(s.toJson()));

/// 상태를 바꾼 저장
Save withStatus(Save s, String status) => _mut(s, (j) {
      final p = (j['place'] as Map).cast<String, Object?>();
      p['status'] = status;
      return {...j, 'place': p};
    });

/// 프레임이 있는 저장(주소는 시험용 — SessionImage.debugFetch가 그림을 줌)
Save withFrames(Save s, int n) => _mut(s, (j) => {...j, 'frames': [for (var i = 0; i < n; i++) '/api/saves/${s.id}/frames/$i']});

/// 시험용 '사진': 종류 없이 하늘·땅 두 색 + 원 하나(프레임 모드 배치 확인용)
Future<Uint8List> fakePhoto(String url, {int w = 360, int h = 640}) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  final seed = url.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0xFFFF);
  final hue = (seed % 360).toDouble();
  c.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h * 0.6), Paint()..color = HSLColor.fromAHSL(1, hue, 0.45, 0.62).toColor());
  c.drawRect(Rect.fromLTWH(0, h * 0.6, w.toDouble(), h * 0.4), Paint()..color = HSLColor.fromAHSL(1, (hue + 40) % 360, 0.35, 0.38).toColor());
  c.drawCircle(Offset(w * 0.5, h * 0.42), w * 0.22, Paint()..color = HSLColor.fromAHSL(1, (hue + 180) % 360, 0.55, 0.7).toColor());
  final img = await rec.endRecording().toImage(w, h);
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bd!.buffer.asUint8List();
}

/// 시험용 지도 타일(256): 종이색 바탕 + 흰 길 격자 + 물 한 조각 — 색 행렬이 걸리는지 보려고 채도 있는 색을 씀
Future<Uint8List> fakeTile(String url) async {
  const n = 256;
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, 256, 256), Paint()..color = const Color(0xFFF2EFE9));
  final seed = url.codeUnits.fold<int>(3, (a, b) => (a * 33 + b) & 0xFFFF);
  c.drawCircle(Offset((seed % 200) + 28.0, ((seed ~/ 7) % 200) + 28.0), 40, Paint()..color = const Color(0xFFAAD3DF));
  final road = Paint()
    ..color = const Color(0xFFFCD6A4)
    ..strokeWidth = 6;
  for (var i = 0; i < 4; i++) {
    c.drawLine(Offset(0, 40.0 + i * 64), const Offset(256, 0) + Offset(0, 60.0 + i * 64), road);
  }
  final img = await rec.endRecording().toImage(n, n);
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bd!.buffer.asUint8List();
}
