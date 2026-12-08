// 플레이어 시트(명세 §7 V1 '플레이어 시트' — 재생 원·레일 [원본]·V2 [릴스 보기] 공용, W2).
// - showAppSheet(fraction 0.92, showClose, 제목 = 장소 이름) — 0.9 이상이라 화면 끝에 붙는 판(§5.4).
// - 본문: 9:16 상자(높이 = 본문 높이 − 56, 폭 = 높이 × 9/16, 가운데 — 높이를 먼저 잡음) + 아래 12에 [인스타에서 열기](S tertiary).
// - 웹뷰: 처음 연 embedUrl과 하위 프레임만 허용, 메인 프레임이 다른 주소로 가려 하면 막고 바깥 앱으로 넘김(시트 안에 갇히지 않음).
//   gestureRecognizers 없음 → 세로 끌기는 시트 것, 누름만 웹뷰로.
// - 로딩: 그 저장의 ReelPoster + RouteLoader('불러오는 중') → onPageFinished 뒤 200ms 크로스페이드.
//   10초(kPlayerTimeout, 웹 PLAYER_TIMEOUT_MS)·메인 프레임 오류·embedUrl 없음·웹뷰 없는 플랫폼(Windows) = '여기서 재생할 수 없어요' + [인스타에서 열기](S secondary).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../data/models/models.dart';
import '../../ui/graphics/route_loader.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/reel/reel_card.dart' show ReelPoster;
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../util/format.dart' show reelPlaceName;
import '../place/open_link.dart';

/// 웹 PLAYER_TIMEOUT_MS
const kPlayerTimeout = Duration(seconds: 10);

/// 플레이어 시트 높이(0.92 — 화면 끝 판)
const double kPlayerFraction = 0.92;

Future<void> showPlayerSheet(BuildContext context, Save save) => showAppSheet<void>(
      context,
      title: reelPlaceName(save) ?? save.title,
      height: const SheetHeight.fraction(kPlayerFraction),
      showClose: true,
      scrollBody: false,
      body: (context) => PlayerBody(save: save),
    );

enum PlayerState { loading, ok, failed }

class PlayerBody extends StatefulWidget {
  const PlayerBody({super.key, required this.save});
  final Save save;

  /// 시험: 웹뷰가 있는 것처럼(로딩 모양을 본다)
  @visibleForTesting
  static bool debugPretendWebView = false;

  @override
  State<PlayerBody> createState() => _PlayerBodyState();
}

class _PlayerBodyState extends State<PlayerBody> {
  WebViewController? _web;
  late PlayerState _state;
  Timer? _timeout;

  String? get _embed => (widget.save.embedUrl ?? '').isEmpty ? null : widget.save.embedUrl;
  String? get _reel => (widget.save.reelUrl ?? '').isEmpty ? null : widget.save.reelUrl;

  @override
  void initState() {
    super.initState();
    final embed = _embed;
    final platform = WebViewPlatform.instance;
    if (embed == null || (platform == null && !PlayerBody.debugPretendWebView)) {
      _state = PlayerState.failed;
      return;
    }
    _state = PlayerState.loading;
    _timeout = Timer(kPlayerTimeout, () {
      if (mounted && _state == PlayerState.loading) setState(() => _state = PlayerState.failed);
    });
    if (platform == null) return; // 시험: 로딩 모양만
    final PlatformWebViewControllerCreationParams params = platform is WebKitWebViewPlatform
        ? WebKitWebViewControllerCreationParams(allowsInlineMediaPlayback: true, mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{})
        : const PlatformWebViewControllerCreationParams();
    final web = WebViewController.fromPlatformCreationParams(params);
    unawaited(web.setJavaScriptMode(JavaScriptMode.unrestricted));
    unawaited(web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (r) {
          if (!r.isMainFrame || r.url == embed) return NavigationDecision.navigate;
          unawaited(openExternal(r.url));
          return NavigationDecision.prevent;
        },
        onPageFinished: (_) {
          if (!mounted || _state != PlayerState.loading) return;
          _timeout?.cancel();
          setState(() => _state = PlayerState.ok);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) {
            if (mounted) setState(() => _state = PlayerState.failed);
          }
        },
      ),
    ));
    unawaited(web.loadRequest(Uri.parse(embed)));
    _web = web;
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final h = (box.maxHeight - 56).clamp(0.0, double.infinity);
        var w = h * 9 / 16;
        var bh = h;
        final maxW = box.maxWidth - T.s10;
        if (w > maxW) {
          w = maxW;
          bh = w * 16 / 9;
        }
        final failed = _state == PlayerState.failed;
        final web = _web;
        return Column(
          children: [
            Center(
              child: SizedBox(
                width: w,
                height: bh,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(T.rLg),
                  child: failed
                      ? _Failed(reel: _reel)
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            if (web != null) WebViewWidget(controller: web, gestureRecognizers: const {}),
                            IgnorePointer(
                              ignoring: _state == PlayerState.ok,
                              child: AnimatedOpacity(
                                opacity: _state == PlayerState.ok ? 0 : 1,
                                duration: const Duration(milliseconds: 200),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ExcludeSemantics(child: FittedBox(fit: BoxFit.cover, child: ReelPoster(save: widget.save))),
                                    ColoredBox(color: c.scrim.withValues(alpha: c.scrim.a * 0.6)),
                                    const Center(child: RouteLoader(label: '불러오는 중')),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            const SizedBox(height: T.s3),
            if (!failed && _reel != null)
              TButton('인스타에서 열기', size: TButtonSize.s, tone: TButtonTone.tertiary, icon: TI.externalIcon, onPressed: () => openExternal(_reel!))
            else
              SizedBox(height: TButton.heightOf(TButtonSize.s)),
          ],
        );
      },
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.reel});
  final String? reel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return ColoredBox(
      color: c.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(T.s5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('여기서 재생할 수 없어요', style: t.body2Strong.copyWith(color: c.text1), textAlign: TextAlign.center),
              if (reel != null) ...[
                const SizedBox(height: T.s3),
                TButton('인스타에서 열기', size: TButtonSize.s, tone: TButtonTone.secondary, icon: TI.externalIcon, onPressed: () => openExternal(reel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
