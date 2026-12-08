// Hero 태그(명세 §5.3 Hero 규칙). 태그 = 'reel:$scope:$saveId', 'ticket:$tripId'.
// scope는 여는 화면이 정한다: places · trips-unassigned · trip-$id · plan-$id · pick.
// 한 라우트 안에서 같은 태그가 두 번 나오면 안 된다(같은 여행 상세가 두 가지에 동시에 있어도 Navigator가 달라 괜찮다).
// 모든 릴스 Hero는 transitionOnUserGestures: true, flightShuttleBuilder는 ReelFlight(F-b reel_card.dart).

/// 릴스 카드·썸네일 → 몰입 보기 Hero 태그
String reelHeroTag(String scope, int saveId) => 'reel:$scope:$saveId';

/// 여행 목록 티켓 → 여행 상세 머리 티켓 Hero 태그
String ticketHeroTag(int tripId) => 'ticket:$tripId';

/// scope 이름(여는 화면이 고름)
abstract final class HeroScope {
  static const places = 'places';
  static const tripsUnassigned = 'trips-unassigned';
  static const pick = 'pick';
  static String trip(int tripId) => 'trip-$tripId';
  static String plan(int tripId) => 'plan-$tripId';
}
