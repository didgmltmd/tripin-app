// '처음 들어올 때만' 판단(웹 ui/motion/presets.ts usePlay). 한 번 정하면 그 부품 수명 동안 고정한다.
// - enter: 화면이 처음 열렸고(push·첫 그림) 캐시가 없을 때, 또는 '사용자가 방금 한 일의 결과'면 true
// - ready: 내용이 준비됐는지. 처음 준비된 순간에 정한다 — 그 전에 같은 자리에서 스켈레톤을 그렸으면 false
//   (스켈레톤 → 내용은 같은 자리에서 바로 바뀜, §6.1 Skeleton)
// - 움직임 줄이기면 언제나 false
import 'package:flutter/widgets.dart';

import 'motion.dart';

class PlayOnce {
  bool? _verdict;
  bool _skeletonShown = false;

  /// 이 자리에서 스켈레톤을 그렸다고 알림(그 뒤 내용은 연출 없이 바로)
  void markSkeleton() => _skeletonShown = true;

  /// 정해졌는지
  bool get decided => _verdict != null;

  /// 지금 틀지. build 안에서 불러도 된다(처음 ready가 된 순간 한 번만 정함).
  bool decide(BuildContext context, {required bool enter, bool ready = true}) {
    final reduce = reduceMotion(context);
    if (ready && _verdict == null) _verdict = enter && !reduce && !_skeletonShown;
    return (_verdict ?? false) && !reduce;
  }

  /// 다시 정하게(사용자가 같은 화면에서 새 결과를 만들었을 때)
  void reset() {
    _verdict = null;
    _skeletonShown = false;
  }
}
