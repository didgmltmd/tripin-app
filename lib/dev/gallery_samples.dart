// 갤러리 견본 자료(디버그 전용). 시연 데이터와 같은 모양의 저장·여행 — 상태별로 하나씩.
import '../data/models/models.dart';

const _tokyo = Place(rawStatus: 'found', name: '규카츠 모토무라 시부야점', nameLocal: '牛かつもと村 渋谷店', city: '도쿄', area: '시부야', rawCategory: 'restaurant', lat: 35.6595, lng: 139.7005);

abstract final class GallerySamples {
  static const found = Save(
    id: 1,
    title: '규카츠 모토무라 시부야점',
    caption: '시부야 규카츠 원탑 웨이팅 30분은 기본 #도쿄맛집',
    duration: 30,
    createdAt: 1796604354230,
    place: _tokyo,
    tripIds: [1],
  );

  static const sight = Save(
    id: 2,
    title: '시부야 스카이',
    caption: '도쿄 야경 끝판왕',
    duration: 30,
    createdAt: 1796593554230,
    placeConfirmed: '시부야 스카이',
    place: Place(rawStatus: 'found', name: '시부야 스카이', nameLocal: 'SHIBUYA SKY', city: '도쿄', area: '시부야', rawCategory: 'sight', lat: 35.6584, lng: 139.7022),
    tripIds: [1],
  );

  static const cafe = Save(
    id: 3,
    title: '블루보틀 기요스미',
    caption: '도쿄 카페 투어 첫 번째, 아침 일찍 가면 한산해요',
    duration: 42,
    createdAt: 1796500000000,
    place: Place(rawStatus: 'found', name: '블루보틀 기요스미시라카와', nameLocal: 'ブルーボトルコーヒー', city: '도쿄', area: '기요스미', rawCategory: 'cafe', lat: 35.6806, lng: 139.8016),
  );

  static const analyzing = Save(
    id: 4,
    title: '후운지',
    caption: '신주쿠 츠케멘 줄 서서 먹는 곳',
    duration: 30,
    createdAt: 1796517954230,
    place: Place(rawStatus: 'analyzing', rawCategory: 'restaurant'),
  );

  static const noLocation = Save(
    id: 6,
    title: '센소지',
    caption: '도쿄 오면 한 번은 꼭',
    duration: 30,
    createdAt: 1796438754230,
    placeGuess: '센소지',
    place: Place(rawStatus: 'no_location', rawCategory: 'sight', area: '아사쿠사'),
  );

  static const notPlace = Save(
    id: 10,
    title: '도쿄 3박4일 브이로그',
    caption: '도쿄 3박4일 브이로그 다음 편에서 맛집 정리할게요',
    duration: 58,
    createdAt: 1796323554230,
    place: Place(rawStatus: 'not_place', rawCategory: 'other'),
    tripIds: [],
  );

  static const bar = Save(
    id: 11,
    title: '골든가이',
    caption: '작은 바 골목, 2차는 여기',
    duration: 25,
    createdAt: 1796300000000,
    place: Place(rawStatus: 'found', name: '신주쿠 골든가이', city: '도쿄', area: '신주쿠', rawCategory: 'bar', lat: 35.6939, lng: 139.7046),
  );

  static const shopping = Save(
    id: 12,
    title: '돈키호테',
    caption: '쇼핑 리스트 저장용',
    duration: 18,
    createdAt: 1796200000000,
    place: Place(rawStatus: 'found', name: '돈키호테 시부야', city: '도쿄', area: '시부야', rawCategory: 'shopping', lat: 35.6609, lng: 139.6983),
  );

  static const stay = Save(
    id: 13,
    title: '시부야 스트림 엑셀 호텔',
    caption: '역이랑 바로 붙어 있는 숙소',
    duration: 20,
    createdAt: 1796100000000,
    place: Place(rawStatus: 'found', name: '시부야 스트림 엑셀 호텔 도큐', city: '도쿄', area: '시부야', rawCategory: 'stay', lat: 35.6573, lng: 139.7032),
  );

  static const all = [found, sight, cafe, analyzing, noLocation, notPlace, bar, shopping, stay];

  /// 프레임이 있는 저장(주소는 시연 백엔드의 상대 경로 — 앱에서는 SessionImage가 받음)
  static Save withFrames(Save s, int n) => Save.fromJson({
        ...s.toJson(),
        'frames': [for (var i = 0; i < n; i++) '/api/saves/${s.id}/frames/$i'],
      });

  static const trip = Trip(
    id: 1,
    title: '도쿄 먹방 3박 4일',
    city: '도쿄',
    startDate: '2027-01-15',
    endDate: '2027-01-18',
    memberCount: 3,
    placeCount: 9,
  );

  static const tripOsaka = Trip(id: 2, title: '오사카 먹방', city: '오사카', startDate: '2027-03-02', endDate: '2027-03-04', memberCount: 2, placeCount: 4);

  static const members = ['지우', '민준', '서연'];

  static const votes = Votes(like: 2, dislike: 0, must: 1);
}
