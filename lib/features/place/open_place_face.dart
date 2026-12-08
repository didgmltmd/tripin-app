// V2 장소 면 열기(명세 §11.2 서명 그대로, W2): 같은 가지 Navigator에 HeroFadeRoute(hidesChrome: true).
// V1 사진 → 머리 카드(SM18, 같은 Hero 태그). 화면은 place_face_screen.dart.
import 'package:flutter/widgets.dart';

import '../../ui/routes/hero_fade_page.dart';
import '../viewer/viewer_context.dart';
import 'place_face_screen.dart';

export 'place_face_screen.dart' show PlaceFaceScreen;

Future<void> openPlaceFace(BuildContext context, ViewerContext ctx, ViewerItem item) => Navigator.of(context).push<void>(
      HeroFadeRoute<void>(hidesChrome: true, builder: (_) => PlaceFaceScreen(ctx: ctx, item: item)),
    );
