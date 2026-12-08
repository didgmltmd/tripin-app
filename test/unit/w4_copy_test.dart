// W4 화면 문구 동등: 앱이 쓰는 웹 문구가 웹 원본 파일에 글자 그대로 있는지(웹 폴더가 있는 PC에서만 — 없으면 건너뜀).
// 웹 원본은 읽기만 한다(D:/orca/tripin-frontend/src).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _web = 'D:/orca/tripin-frontend/src';

/// 웹 파일 → 앱 W4 화면이 그대로 옮긴 문구(템플릿 문자열은 고정 부분만)
const _copy = <String, List<String>>{
  'screens/trip/places-tab.tsx': [
    '투표 많은 순', '장소를 찾으면 지도에 표시돼요', '크게 보기', '모두 꼭', '의견 갈림', '장소 찾는 중', '위치 확인 필요',
    '아직 저장한 장소가 없어요', '릴스 보내는 법 보기', 'DM으로 릴스를 보낼 때 이 여행을 고를 수도 있어요.', '곳에서 골라 담아요',
    '장소 담기', '여행 지도 크게 보기', ' 지도`',
  ],
  'screens/trip/plan-tab.tsx': [
    '동선을 짜고 있어요', '대중교통', '걸어서', '자유 시간', '동선을 다시 짜는 중이에요', '곳은 아직 위치를 찾는 중이에요',
    '일로 나눠 봤어요', '숙소 위치를 못 찾아 시내 중심에서 출발해요', '출발점이 없어 투표가 많은 곳부터 이어 짰어요',
    '일정이 꽉 찼어요 · 투표가 많은 곳부터 넣었어요', '위치를 못 찾았어요', '숙소는 일정에 넣지 않아요', '숙소에서 출발',
    '시내 중심에서 출발', '이동 약 ', '이 날 경로를 지도 앱에서 열기', '일정에 없는 곳 ',
    '이 날은 일정이 없어요 · 장소를 더 담으면 채워져요', '장소를 담으면 하루 동선을 짜 드려요', '동선을 짜지 못했어요', '일차 동선',
    '· 하루 ', '일차 지도',
  ],
  'screens/trip/check-tab.tsx': [
    '함께 챙길 것', '모두에게 보여요', '친구를 초대하면 나눠 맡을 수 있어요', '함께 챙길 것 추가', '내 준비물', '나만 보여요',
    '내 준비물 추가', '같이 챙길 것을 적어 보세요', '다 챙겼어요', '챙겼어요', '준비 완료', '항목 추가', '예) 우산', '담당',
    '항목 메뉴', '준비물 진행',
  ],
  'screens/trip/sheets/assignee.tsx': [' 누가 챙길까요?', '내가 챙기기로 했어요', '님이 챙기기로 했어요', '담당 지우기', '담당을 지웠어요'],
  'screens/trip/sheets/item-menu.tsx': ['이름 바꾸기', '삭제', '항목 이름 바꾸기', "label: '항목'", '이름을 바꿨어요', '삭제했어요', "confirm: '저장'"],
  'screens/trip/sheets/pick-saves.tsx': [
    '어떤 장소를 담을까요?', '아직 저장한 장소가 없어요', '저장한 장소를 모두 담았어요', '릴스를 보내면 여기서 골라 담을 수 있어요',
    '릴스를 더 보내면 여기서 골라 담을 수 있어요', '곳을 담았어요', '곳 담기', '담을 곳을 골라 주세요', '닫기', '저장한 장소 ',
    '곳을 담을 수 있어요', '장소를 불러오지 못했어요',
  ],
  'features/place/place-menu.tsx': ['여행에서 빼기', '이름 고치기', '인스타에서 열기', '여행에서 뺐어요', '여행에서 뺄까요?'],
};

void main() {
  final has = Directory(_web).existsSync();
  test('W4 문구가 웹 원본과 글자 그대로', () {
    final missing = <String>[];
    _copy.forEach((file, list) {
      final src = File('$_web/$file').readAsStringSync();
      for (final s in list) {
        if (!src.contains(s)) missing.add('$file: $s');
      }
    });
    expect(missing, isEmpty);
  }, skip: has ? false : '웹 원본 폴더가 없는 PC(CI)');

  test('W4 lib 파일이 위 문구를 실제로 씀(문구를 바꾸면 이 표도 함께)', () {
    final lib = [
      for (final f in Directory('lib/features/trip').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f.readAsStringSync(),
    ].join('\n');
    for (final s in ['투표 많은 순', '동선을 다시 짜는 중이에요', '같이 챙길 것을 적어 보세요', '담을 곳을 골라 주세요', '항목 이름 바꾸기', '여행에서 뺐어요']) {
      expect(lib.contains(s), isTrue, reason: s);
    }
  });
}
