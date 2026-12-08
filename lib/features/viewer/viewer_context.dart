// 몰입 보기(V1) 맥락 계약(명세 §7 V1, F가 이대로 만든다). 화면·레일·덮개·넘기기·Hero는 W2(viewer_screen.dart),
// 맥락의 내용은 만드는 쪽이 이 계약으로 공급한다(save·notPlace·readonly = W2, trip·vote·route = W4).
// W4가 V1 화면 코드를 고치지 않고 SM10(넘기며 투표)·SM11(동선 따라 넘기기)을 만들 수 있게 슬롯을 둔다:
//   topCenter · topTrailing(폭 88 · 높이 44, 늘 잡혀 있음) · topExtra(높이 40) · overlayFooter · endCard · ViewerControls.pointerDown · nextIfIdle.
// 선택 슬롯은 기본 구현을 둔다(맥락이 필요한 것만 덮어씀). F의 stub 시험이 슬롯이 V1에서 그려지고 불리는지 잰다.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart' show ResKey;
import '../../ui/sheets/pill_menu.dart' show MenuEntry;
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import 'viewer_item.dart';

export '../../ui/sheets/pill_menu.dart' show MenuAction, MenuEntry, MenuHeader, MenuSoon;
export 'viewer_item.dart';

enum ViewerKind { save, notPlace, readonly, trip, vote, route }

/// 레일 버튼 하나(원 48 + 글자 micro)
@immutable
class RailAction {
  const RailAction({
    required this.icon,
    required this.label,
    required this.semanticsLabel,
    this.onTap,
    this.dimmed = false,
    this.labelOverride,
    this.key,
  });

  final String icon;
  final String label;
  final String semanticsLabel;
  final VoidCallback? onTap;

  /// 흐림(좌표 없음 등) — 눌러도 onTap(토스트·warning 햅틱은 맥락이)
  final bool dimmed;

  /// 글자 대신 그릴 것(예: '담김 2')
  final Widget? labelOverride;

  /// 버튼 사각을 잴 때(P5 핀이 레일 버튼에서 튀어나옴)
  final GlobalKey? key;
}

/// 몰입 보기 조작(맥락이 슬롯 안에서 씀)
abstract class ViewerControls {
  int get index;
  int get count;
  void next();
  void prev();
  void jumpTo(int i);
  Future<void> close();

  /// 손가락이 V1 화면에 닿아 있는지(화면 전체 Listener — 넘기는 중 포함)
  ValueListenable<bool> get pointerDown;

  /// after 뒤 손이 닿아 있지 않으면 next(). 그 사이 닿거나 페이지가 바뀌면 취소.
  /// MediaQuery.accessibleNavigationOf(context)(VoiceOver 등)면 아무것도 하지 않는다.
  void nextIfIdle(Duration after);
}

abstract class ViewerContext {
  const ViewerContext();

  ViewerKind get kind;

  /// §5.3 Hero 태그 범위(places·trips-unassigned·trip-$id·plan-$id·pick)
  String get heroScope;

  /// saves 또는 trip(id)
  ResKey get pollKey;

  /// 4초 또는 5초
  Duration get pollEvery;

  /// 열 때 정한 순서(키 목록)를 지키며 최신 데이터로 채운 항목. 새로 생긴 것은 끝에 붙이고(vote 맥락만), 빠진 것은 removed.
  List<ViewerItem> items(WidgetRef ref);

  /// 예 '안 담은 곳 · 3 / 12', '1일차 · 2 / 5', '남은 곳 4' — 접근 이름에도 씀
  String topLabel(int index, int total);

  /// 위 줄 가운데. 기본 = topLabel 글자(caption 600 onViewer2). vote는 '남은 곳 ' + SplitFlap(k, 바뀐 칸만)
  Widget topCenter(BuildContext c, WidgetRef ref, int index, int total) {
    final colors = TripinColors.of(c);
    final t = TripinText.of(c);
    return Text(
      topLabel(index, total),
      style: t.caption.copyWith(fontWeight: FontWeight.w600, color: colors.onViewer2),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// 위 줄 오른쪽 자리(폭 88 · 높이 44, 늘 잡혀 있음 — null이면 빈 자리). vote의 [되돌리기] 글자 버튼
  Widget? topTrailing(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => null;

  /// 위 줄 아래 한 줄(높이 40 고정)
  Widget? topExtra(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => null;

  /// 레일(위 → 아래)
  List<RailAction> rail(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => const [];

  /// 덮개 맨 아래(투표 줄)
  Widget? overlayFooter(BuildContext c, WidgetRef ref, ViewerItem item, ViewerControls ctl) => null;

  /// save만 true
  bool get doubleTapToAdd => false;

  bool canEdit(WidgetRef ref, ViewerItem item) => false;

  /// '민준님이 담음'
  String? adderLine(WidgetRef ref, ViewerItem item) => null;

  /// V2 바닥 줄
  Widget faceBottom(BuildContext c, WidgetRef ref, ViewerItem item) => const SizedBox.shrink();

  /// ⋯ 메뉴(PillMenu)
  List<MenuEntry> menu(BuildContext c, WidgetRef ref, ViewerItem item) => const [];

  /// 마지막에 붙는 장(없으면 null)
  Widget? endCard(BuildContext c, WidgetRef ref, ViewerControls ctl) => null;

  /// [지도]·위치 블록
  Future<void> openMap(BuildContext c, ViewerItem item, Rect photoRect) async {}

  /// 페이지가 멈춤(동선 줄 그리기)
  void onSettled(BuildContext c, ViewerItem item, int index) {}
}
