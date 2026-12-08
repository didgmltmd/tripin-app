// 여행 상세 탭 계약(명세 §7 T4 탭 계약, F). 틀(W3 trip_screen.dart)이 만들어 탭(W4 PlacesTab·PlanTab·CheckTab)에 넘긴다.
// 탭은 각각 Sliver 목록을 돌려준다(틀의 CustomScrollView 안에 들어감).
// 여기에 여행 상세를 여는 길의 extra(TripOpen)도 둔다(라우트 표 `/trips/:id` extra).
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../util/todo.dart';

export '../../util/todo.dart' show TodoId;

enum TripTabId {
  places,
  plan,
  check;

  /// 'places'|'plan'|'check' → 값(모르면 null)
  static TripTabId? parse(String? v) {
    for (final t in values) {
      if (t.name == v) return t;
    }
    return null;
  }
}

@immutable
class TripTabCtx {
  const TripTabCtx({
    required this.tripId,
    required this.me,
    required this.active,
    required this.firstPlay,
    this.focus,
    this.initialDay,
    required this.openPickSaves,
    required this.openTripInfo,
    required this.switchTab,
    required this.addItemRequests,
    required this.stickyTop,
  });

  final int tripId;
  final User me;

  /// 이 탭이 지금 보이는지
  final bool active;

  /// 첫 진입 연출을 틀지(틀의 PlayOnce)
  final bool firstPlay;

  /// 할 일 칩·?focus에서 온 요청(seq가 바뀔 때마다 한 번)
  final ({TodoId target, int seq})? focus;

  /// ?day=
  final int? initialDay;

  /// 장소 담기(알약 + 와 같은 일, 빈 상태 버튼에서 열면 그 사각)
  final void Function({Rect? from}) openPickSaves;

  /// R4
  final VoidCallback openTripInfo;
  final void Function(TripTabId) switchTab;

  /// 준비물 탭의 알약 + (§5.1)가 올리는 seq — CheckTab이 들으면 '함께 챙길 것' 끝 '+ 항목 추가'를 엶
  final ValueListenable<int> addItemRequests;

  /// 탭 줄이 붙는 y(바 아랫변, 오프라인이면 +36) — 탭이 ensureVisible 기준으로 씀
  final double stickyTop;
}

/// `/trips/:id`의 extra(라우트 표 §5.2): 티켓에서 열었으면 HeroFadePage(머리 티켓 Hero), 아니면 coveredCupertinoPage.
/// seed = 목록의 Trip(머리를 바로 그림).
@immutable
class TripOpen {
  const TripOpen({this.fromTicket = false, this.seed});
  final bool fromTicket;
  final Trip? seed;
}
