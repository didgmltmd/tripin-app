// 시연 데이터에 없는 모양을 채우는 손 자료(명세 §4.5)를 saves.json에서 만든다. 네트워크를 쓰지 않는다.
//
//   dart run tool/make_hand_fixtures.dart
//
// - hand/link_valid.json: {status:'valid', username:'jiwoo.trip', saves:[2개, 각 frames 2장 ?t=TEST_LINK]} (tripIds 없음)
// - hand/saves_unassigned.json: saves.json + 장소 찾음 1개를 tripIds: []로
// - hand/saves_frames.json: 프레임 2장인 저장 1개({saves:[…]})
import 'dart:convert';
import 'dart:io';

void main() {
  final src = jsonDecode(File('test/fixtures/api/saves.json').readAsStringSync()) as Map<String, Object?>;
  final saves = (src['saves']! as List).cast<Map<String, Object?>>();
  final found = saves.where((s) => (s['place']! as Map)['status'] == 'found').toList();
  final out = Directory('test/fixtures/api/hand')..createSync(recursive: true);
  const enc = JsonEncoder.withIndent('  ');
  void write(String name, Object v) => File('${out.path}/$name').writeAsStringSync('${enc.convert(v)}\n');

  Map<String, Object?> withFrames(Map<String, Object?> s, {String q = ''}) {
    final id = s['id'];
    final copy = Map<String, Object?>.of(s)..remove('tripIds');
    copy['frames'] = ['/api/saves/$id/frames/0$q', '/api/saves/$id/frames/1$q'];
    return copy;
  }

  write('link_valid.json', {
    'status': 'valid',
    'username': 'jiwoo.trip',
    'saves': [for (final s in found.take(2)) withFrames(s, q: '?t=TEST_LINK')],
  });

  final unassigned = [
    for (final s in saves)
      if (identical(s, found.last)) {...s, 'tripIds': <Object?>[]} else s,
  ];
  write('saves_unassigned.json', {'saves': unassigned});

  write('saves_frames.json', {
    'saves': [
      {...withFrames(found.first), 'tripIds': found.first['tripIds']},
    ],
  });
  stdout.writeln('손 자료 3개를 만들었어요');
}
