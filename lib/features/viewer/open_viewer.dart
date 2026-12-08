// V1 몰입 보기 열기(명세 §11.2 서명 그대로, W2).
//   openViewer(context, ctx, {initialIndex, sourceRect, onClosingTo}) — 부른 곳의 가지 Navigator에 HeroFadeRoute(hidesChrome: true)
//   saveViewerContext(...) · readonlyViewerContext(...) — T3·F3이 쓰는 맥락 만들기
// 화면은 viewer_screen.dart(ViewerScreen), 저장 맥락 3종은 save_contexts.dart.
import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../../ui/routes/hero_fade_page.dart';
import 'save_contexts.dart';
import 'viewer_context.dart';
import 'viewer_screen.dart';

export 'save_contexts.dart' show SaveViewerContext, ReadonlyViewerContext, NotPlaceViewerContext;
export 'viewer_screen.dart' show ViewerScreen;

/// 몰입 보기를 연다(부른 곳의 가지 Navigator — Hero가 같은 Navigator 안에서만 날기 때문).
/// onClosingTo: 페이지가 멈출 때마다 지금 저장 id(격자가 그 칸이 화면 밖이면 그때 jumpTo — SM1).
Future<void> openViewer(
  BuildContext context,
  ViewerContext ctx, {
  required int initialIndex,
  Rect? sourceRect,
  ValueChanged<int>? onClosingTo,
}) =>
    Navigator.of(context).push<void>(
      HeroFadeRoute<void>(
        hidesChrome: true,
        sourceRect: sourceRect,
        builder: (_) => ViewerScreen(ctx: ctx, initialIndex: initialIndex, onClosingTo: onClosingTo),
      ),
    );

/// 저장 맥락(T3 '안 담은 곳' 카드가 씀 — filter 'unassigned'면 Hero 범위 trips-unassigned)
SaveViewerContext saveViewerContext({required String? filter, required List<int> orderSaveIds}) =>
    SaveViewerContext(filter: filter, orderSaveIds: orderSaveIds);

/// 임시 보관함 맥락(F3이 엶 — 읽기만)
ReadonlyViewerContext readonlyViewerContext({required List<Save> saves}) => ReadonlyViewerContext(saves: saves);
