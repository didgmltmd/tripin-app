// 캐시 키(웹 React Query 키와 1:1, 명세 §4.6): ['session'] ['saves'] ['trips'] ['trip', id] ['plan', id].

enum ResKind { session, saves, trips, trip, plan }

/// 무효화 묶음: 키 하나(ResKey) 또는 종류 전체(ResKeyPrefix.allTrips·allPlans).
abstract interface class ResKeyPrefix {
  /// 모든 여행 상세(trip:*)
  static const ResKeyPrefix allTrips = _KindPrefix(ResKind.trip);

  /// 모든 일정(plan:*)
  static const ResKeyPrefix allPlans = _KindPrefix(ResKind.plan);

  bool matches(ResKey k);
}

final class _KindPrefix implements ResKeyPrefix {
  const _KindPrefix(this.kind);

  final ResKind kind;

  @override
  bool matches(ResKey k) => k.kind == kind;
}

final class ResKey implements ResKeyPrefix {
  const ResKey._(this.kind, [this.id = 0]);

  static const session = ResKey._(ResKind.session);
  static const saves = ResKey._(ResKind.saves);
  static const trips = ResKey._(ResKind.trips);

  factory ResKey.trip(int id) => ResKey._(ResKind.trip, id);
  factory ResKey.plan(int id) => ResKey._(ResKind.plan, id);

  final ResKind kind;

  /// trip·plan의 여행 id(그 밖 0)
  final int id;

  @override
  bool matches(ResKey k) => k == this;

  /// 디스크 캐시 이름(session·saves·trips·`trip_{id}`·`plan_{id}`, 명세 §4.10)
  String get diskName => switch (kind) {
        ResKind.trip => 'trip_$id',
        ResKind.plan => 'plan_$id',
        _ => kind.name,
      };

  @override
  bool operator ==(Object other) => other is ResKey && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => kind == ResKind.trip || kind == ResKind.plan ? '[${kind.name}, $id]' : '[${kind.name}]';
}
