// 몰입 보기 항목(명세 §7 V1 맥락 계약, F). 저장 하나 + (여행 맥락이면) 여행 장소·정류장.
import 'package:flutter/foundation.dart';

import '../../data/models/models.dart';

@immutable
class ViewerItem {
  const ViewerItem({
    required this.save,
    this.tripId,
    this.tp,
    this.stop,
    this.prevStop,
    this.dayIndex,
    this.stopIndex,
    this.removed = false,
  });

  final Save save;

  /// trip·vote·route
  final int? tripId;

  /// trip·vote·route
  final TripPlace? tp;

  /// route
  final PlanStop? stop;

  /// route(null = 출발점에서)
  final PlanStop? prevStop;

  /// route
  final int? dayIndex;

  /// route, 0부터
  final int? stopIndex;

  /// 여행에서 빠짐(폴링으로 알게 됨) — 항목은 남기고 표시만
  final bool removed;

  /// tp가 있으면 `tp:<tripPlaceId>`, 없으면 `s:<saveId>`
  String get key => tp != null ? 'tp:${tp!.tripPlaceId}' : 's:${save.id}';

  ViewerItem copyWith({Save? save, TripPlace? tp, bool? removed}) => ViewerItem(
        save: save ?? this.save,
        tripId: tripId,
        tp: tp ?? this.tp,
        stop: stop,
        prevStop: prevStop,
        dayIndex: dayIndex,
        stopIndex: stopIndex,
        removed: removed ?? this.removed,
      );

  @override
  String toString() => 'ViewerItem($key${removed ? ', removed' : ''})';
}
