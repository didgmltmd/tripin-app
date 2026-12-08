// 플레이어 시트(명세 §7 V1 '플레이어 시트' — 재생 원·레일 [원본]·V2 [릴스 보기] 공용, W2). 2026-12-08 구조 변경(로드맵 2절 #4).
// - showAppSheet(fraction 0.92, showClose, 제목 = 장소 이름) — 화면 끝 판(§5.4). 본문 아래 끝 = 아래 안전 영역 위(시트 틀이 뺌).
// - 본문: 위에 붙은 상자 + 바닥 고정 줄 [인스타에서 열기](S tertiary) — 상자 높이가 바뀌어도 버튼은 움직이지 않는다.
//   상자 폭 = min(본문 폭 − 40, 400). 인스타 /embed/ 모양(머리 54 + 미디어 4:5 + 바닥 약 150)이 가용 높이를 넘으면 다 들어가는 폭으로 줄인다
//   (웹뷰 안 스크롤 없음, 바닥의 인스타 로고까지 보임). 상자 높이 = min(실측 높이, 가용 높이) — 9:16 고정은 버렸다(명세 §7 V1 원래 뜻).
// - 웹뷰: 바탕 viewerBg(setBackgroundColor — 흰 화면 번쩍임 없음). 문서가 생기면(onProgress·onPageFinished) 스크립트 [kEmbedProbeJs] 주입:
//   ① viewport 메타(width=device-width) — 인스타 /embed/에 없어 980px로 그린 뒤 줄여 보이던 것(재생 깨짐 추정 1순위)
//   ② html·body 바탕 = 상자 바탕 ③ 내용 높이(ResizeObserver) ④ 미디어 load 신호(img.EmbeddedMediaImage·video)를 JS 채널 TripinEmbed로 보고.
//   인스타 표기(프로필·View more on Instagram·로고)는 가리지 않는다(Meta 약관) — 숨기는 CSS를 넣지 않는다.
// - 덮개(로딩): 임베드 모양 뼈대 — 머리 띠(막대) · 미디어 4:5(그 저장의 얼굴 + scrim + RouteLoader + 단계 글: 불러오는 중 → 화면에 맞추는 중 → 영상 준비 중) · 바닥 띠(막대).
//   실측 전 상자 높이 = 예상 임베드 높이(같은 높이의 뼈대). '높이 보고 + 미디어 load 신호'가 모두 온 뒤 200ms 크로스페이드로 걷는다
//   (onPageFinished가 아님). 채널이 아무 말이 없으면(스크립트가 막힘) 문서 끝 + 4초 뒤 예상 높이로 걷는다.
// - 실패: 10초(kPlayerTimeout) 안에 못 그림 · 메인 프레임 오류 · 문서가 끝났는데 미디어가 없음(임베드 불가) · embedUrl 없음 · 웹뷰 없는 플랫폼
//   = 같은 상자 크기 그대로, 미디어 가운데 글만 '여기서 재생할 수 없어요' + [인스타에서 열기](S secondary)로 크로스페이드(바닥 줄은 숨김, 높이 유지).
// - 메인 프레임이 다른 주소로 가려 하면 막고 바깥 앱으로 넘김(시트 안에 갇히지 않음). gestureRecognizers 없음 → 세로 끌기는 시트 것.
// - 디버그 빌드만(kDebugMode): 바닥 줄을 길게 누르면 '플레이어 진단' 토스트(innerWidth·주입 전 innerWidth·viewport 원래 유무·scrollHeight·
//   내용 높이·상자 크기) + debugPrint, 보고가 올 때마다 debugPrint, setInspectable(true)(맥 Safari 개발자 메뉴). 릴리스에는 들어가지 않는다.
// - Hero와의 관계(2026-12-08 확인): 플랫폼 뷰(WebViewWidget)는 이 시트(루트 Navigator의 PopupRoute) 안에만 있다. Flutter HeroController는
//   from·to가 모두 PageRoute일 때만 비행을 시작하고(heroes.dart _maybeStartHeroTransition), Hero 자식(사진 층·릴스 카드)에는 플랫폼 뷰가 없다
//   → 시트를 열고 닫을 때 Hero 비행이 없고, 비행 셔틀이 웹뷰를 담지 않는다(test/widget/reel_player_test.dart가 지킴).
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../copy/copy.dart' show kPlayerFailText;
import '../../data/models/models.dart';
import '../../ui/graphics/route_loader.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart' show ReelFlight;
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/toast.dart';
import '../../util/format.dart' show reelPlaceName;
import '../place/open_link.dart';

/// 웹 PLAYER_TIMEOUT_MS — 이 안에 못 그리면 '인스타에서 열기'로 넘어감
const kPlayerTimeout = Duration(seconds: 10);

/// 채널 보고가 하나도 없을 때 문서 끝 뒤 기다리는 시간(그 뒤 예상 높이로 걷음)
const kPlayerSilentGrace = Duration(seconds: 4);

/// 플레이어 시트 높이(0.92 — 화면 끝 판)
const double kPlayerFraction = 0.92;

/// 인스타 /embed/ 모양(2026-12-08 공개 릴스 HTML): 머리(프로필 줄) · 미디어 4:5(padding-bottom 125%) · 바닥(반응·좋아요·댓글·로고)
const double kEmbedHead = 54;
const double kEmbedFoot = 150;
const double kEmbedMediaRatio = 5 / 4;
const double kEmbedMaxWidth = 400;
const double kEmbedMinWidth = 240;

/// 상자 아래(간격 12 + 버튼 S 40)
const double kPlayerBelow = T.s3 + T.hS;

/// 폭 w에서 예상 임베드 높이
double embedHeightFor(double w) => kEmbedHead + w * kEmbedMediaRatio + kEmbedFoot;

/// 본문 크기 → 상자 폭(실측 전)과 최대 높이. 예상 높이가 넘치면 다 들어가는 폭으로 줄인다(최소 240).
({double width, double maxHeight}) playerFrame(Size body) {
  final maxH = math.max(0.0, body.height - kPlayerBelow);
  final room = math.max(0.0, body.width - 2 * T.s5);
  var w = math.min(room, kEmbedMaxWidth);
  if (embedHeightFor(w) > maxH) {
    w = math.max(kEmbedMinWidth, (maxH - kEmbedHead - kEmbedFoot) / kEmbedMediaRatio);
  }
  return (width: math.min(w, room), maxHeight: maxH);
}

Future<void> showPlayerSheet(BuildContext context, Save save) => showAppSheet<void>(
      context,
      title: reelPlaceName(save) ?? save.title,
      height: const SheetHeight.fraction(kPlayerFraction),
      showClose: true,
      scrollBody: false,
      body: (context) => PlayerBody(save: save),
    );

enum PlayerState { loading, ok, failed }

/// 로딩 단계(덮개 아래 글)
enum PlayerStage { connecting, fitting, media }

const Map<PlayerStage, String> kPlayerStageText = {
  PlayerStage.connecting: '릴스를 불러오는 중',
  PlayerStage.fitting: '화면에 맞추는 중',
  PlayerStage.media: '영상 준비 중',
};

class PlayerBody extends StatefulWidget {
  const PlayerBody({super.key, required this.save});
  final Save save;

  /// 시험: 웹뷰가 있는 것처럼(로딩 모양·보고 처리를 본다)
  @visibleForTesting
  static bool debugPretendWebView = false;

  @override
  State<PlayerBody> createState() => PlayerBodyState();
}

class PlayerBodyState extends State<PlayerBody> {
  WebViewController? _web;
  late PlayerState _state;
  PlayerStage _stage = PlayerStage.connecting;
  Timer? _timeout;
  Timer? _silent;

  /// 실측 내용 높이(pt) — 채널 보고
  double? _contentH;

  /// 실측으로 한 번 줄인 상자 폭(머리·바닥이 예상보다 길 때). 줄인 뒤 새 폭의 보고가 올 때까지 걷지 않는다.
  double? _widthOverride;
  bool _adjusted = false;
  bool _awaitRelayout = false;
  bool _media = false;
  bool _anyReport = false;
  bool _pageDone = false;

  /// 지금 그리는 상자(보고를 pt로 바꿀 때·진단)
  double _boxW = 0;
  double _boxH = 0;
  double _maxH = double.infinity;

  /// 마지막 보고(진단)
  Map<String, Object?> _last = const {};

  String? get _embed => (widget.save.embedUrl ?? '').isEmpty ? null : widget.save.embedUrl;
  String? get _reel => (widget.save.reelUrl ?? '').isEmpty ? null : widget.save.reelUrl;

  @visibleForTesting
  PlayerState get state => _state;
  @visibleForTesting
  PlayerStage get stage => _stage;
  @visibleForTesting
  Size get boxSize => Size(_boxW, _boxH);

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
    _timeout = Timer(kPlayerTimeout, () => _fail('10초 안에 못 그림'));
    if (platform == null) return; // 시험: 로딩 모양만
    final PlatformWebViewControllerCreationParams params = platform is WebKitWebViewPlatform
        ? WebKitWebViewControllerCreationParams(allowsInlineMediaPlayback: true, mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{})
        : const PlatformWebViewControllerCreationParams();
    final web = WebViewController.fromPlatformCreationParams(params);
    unawaited(web.setJavaScriptMode(JavaScriptMode.unrestricted));
    // 상자 바탕 = 몰입 보기 검정(viewerBg는 라이트·다크 같은 값 — initState라 테마를 읽지 않음)
    unawaited(web.setBackgroundColor(_kBoxBg));
    if (kDebugMode && web.platform is WebKitWebViewController) {
      unawaited((web.platform as WebKitWebViewController).setInspectable(true));
    }
    unawaited(web.addJavaScriptChannel('TripinEmbed', onMessageReceived: (m) => onEmbedReport(m.message)));
    unawaited(web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (r) {
          if (!r.isMainFrame || r.url == embed) return NavigationDecision.navigate;
          unawaited(openExternal(r.url));
          return NavigationDecision.prevent;
        },
        // 문서가 생긴 뒤(진행 중)부터 주입한다 — 스크립트는 여러 번 불려도 한 번만 설치된다
        onProgress: (p) {
          if (p >= 10) _probe();
        },
        onPageFinished: (_) => onPageDone(),
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) _fail('메인 프레임 오류 ${e.errorCode} ${e.description}');
        },
      ),
    ));
    unawaited(web.loadRequest(Uri.parse(embed)));
    _web = web;
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _silent?.cancel();
    super.dispose();
  }

  void _probe() {
    final web = _web;
    if (web == null || !mounted || _state == PlayerState.failed) return;
    unawaited(web.runJavaScript(embedProbeScript(_kBoxBg)).catchError((Object _) {}));
  }

  /// 메인 문서가 끝남(onPageFinished) — 스크립트를 한 번 더 넣고, 채널이 조용하면 예상 높이로 걷을 준비
  @visibleForTesting
  void onPageDone() {
    if (!mounted || _state != PlayerState.loading) return;
    _pageDone = true;
    _probe();
    if (_stage == PlayerStage.connecting) setState(() => _stage = PlayerStage.fitting);
    _silent?.cancel();
    _silent = Timer(kPlayerSilentGrace, () {
      if (!mounted || _state != PlayerState.loading || _anyReport) return;
      if (kDebugMode) debugPrint('[플레이어] 채널 보고 없음 — 예상 높이로 보여 줌');
      _reveal();
    });
  }

  /// JS 채널 보고 하나(JSON: vw0·vp0·injected·vw·h·sh·media·noMedia·loaded)
  @visibleForTesting
  void onEmbedReport(String message) {
    if (!mounted || _state != PlayerState.loading) return;
    Map<String, Object?> data;
    try {
      final d = jsonDecode(message);
      if (d is! Map) return;
      data = d.cast<String, Object?>();
    } catch (_) {
      return;
    }
    _anyReport = true;
    _last = data;
    if (kDebugMode) debugPrint('[플레이어] 보고 $data · 상자 ${_boxW.toStringAsFixed(0)}×${_boxH.toStringAsFixed(0)}');
    if (data['noMedia'] == true) {
      _fail('문서가 끝났는데 미디어가 없음(임베드 불가)');
      return;
    }
    final vw = _num(data['vw']);
    final ch = _num(data['h']);
    var next = _contentH;
    var stage = _stage;
    if (vw > 0 && ch > 0 && _boxW > 0) {
      // 폭을 줄인 직후: 새 폭으로 다시 그린 보고만 받는다(viewport가 먹은 문서는 innerWidth = 상자 폭.
      // viewport가 안 먹어 980 같은 넓은 폭으로 그린 문서는 비율로 바꿔 쓰므로 기다리지 않음)
      if (_awaitRelayout && vw < 600 && (vw - _boxW).abs() > 2) return;
      _awaitRelayout = false;
      final h = ch * _boxW / vw;
      if (!_adjusted && h > _maxH + 1) {
        // 한 번만: 머리·바닥 실제 높이를 알았으니 다 들어가는 폭으로 줄인다(웹뷰 안 스크롤 없음, 바닥 로고까지 보임)
        _adjusted = true;
        final fixed = h - _boxW * kEmbedMediaRatio;
        final nw = math.min(_boxW, math.max(kEmbedMinWidth, (_maxH - fixed) / kEmbedMediaRatio));
        if (nw < _boxW - 1) {
          setState(() {
            _widthOverride = nw;
            _contentH = null;
            _awaitRelayout = true;
          });
          return;
        }
      }
      next = h;
      if (stage == PlayerStage.connecting || stage == PlayerStage.fitting) stage = PlayerStage.media;
    }
    final media = _media || data['media'] == true;
    if (next != _contentH || stage != _stage || media != _media) {
      setState(() {
        _contentH = next;
        _stage = stage;
        _media = media;
      });
    }
    if (_contentH != null && _media && !_awaitRelayout) _reveal();
  }

  static double _num(Object? v) => v is num ? v.toDouble() : 0;

  void _reveal() {
    if (!mounted || _state != PlayerState.loading) return;
    _timeout?.cancel();
    _silent?.cancel();
    setState(() => _state = PlayerState.ok);
  }

  void _fail(String why) {
    if (!mounted || _state != PlayerState.loading) return;
    _timeout?.cancel();
    _silent?.cancel();
    if (kDebugMode) debugPrint('[플레이어] 실패: $why');
    setState(() => _state = PlayerState.failed);
  }

  /// 디버그 빌드 전용 '플레이어 진단' — 실기기에서 깨짐 원인을 확정하려고(innerWidth = 980이면 viewport 없음이 원인)
  Future<void> _diagnose() async {
    if (!kDebugMode) return;
    var d = _last;
    final web = _web;
    if (web != null) {
      try {
        final r = await web.runJavaScriptReturningResult('window.__tripin ? window.__tripin.snap() : "{}"');
        var v = r is String ? jsonDecode(r) : r;
        if (v is String) v = jsonDecode(v);
        if (v is Map && v.isNotEmpty) d = v.cast<String, Object?>();
      } catch (_) {}
    }
    final text = playerDiagnosis(d, Size(_boxW, _boxH), pageDone: _pageDone, anyReport: _anyReport);
    debugPrint('[플레이어 진단] $text · 원자료 $d');
    toast(text, duration: const Duration(seconds: 8));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final reduce = reduceMotion(context);
    return LayoutBuilder(
      builder: (context, box) {
        final frame = playerFrame(box.biggest);
        final w = math.min(_widthOverride ?? frame.width, frame.width);
        final predicted = math.min(embedHeightFor(w), frame.maxHeight);
        final h = _contentH == null ? predicted : math.min(_contentH!, frame.maxHeight);
        _boxW = w;
        _boxH = h;
        _maxH = frame.maxHeight;
        final failed = _state == PlayerState.failed;
        final ok = _state == PlayerState.ok;
        final web = _web;
        Widget bottom = SizedBox(
          height: TButton.heightOf(TButtonSize.s),
          child: !failed && _reel != null
              ? Center(
                  child: TButton('인스타에서 열기', size: TButtonSize.s, tone: TButtonTone.tertiary, icon: TI.externalIcon, onPressed: () => openExternal(_reel!)),
                )
              : null,
        );
        if (kDebugMode) {
          bottom = GestureDetector(behavior: HitTestBehavior.translucent, onLongPress: _diagnose, child: bottom);
        }
        return Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: AnimatedContainer(
                  key: const ValueKey('player-box'),
                  duration: reduce ? Duration.zero : Dur.base,
                  curve: Ease.out,
                  width: w,
                  height: h,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: c.viewerBg, borderRadius: BorderRadius.circular(T.rLg)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (web != null && !failed) WebViewWidget(controller: web, gestureRecognizers: const {}),
                      IgnorePointer(
                        ignoring: ok,
                        child: AnimatedOpacity(
                          opacity: ok ? 0 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: _Cover(save: widget.save, failed: failed, stage: _stage, reel: _reel, reduce: reduce),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: T.s3),
            bottom,
          ],
        );
      },
    );
  }
}

/// 진단 한 줄(디버그 토스트·로그). d = 스크립트 보고.
@visibleForTesting
String playerDiagnosis(Map<String, Object?> d, Size box, {required bool pageDone, required bool anyReport}) {
  String n(Object? v) => v is num ? v.round().toString() : '?';
  final vp = switch (d['vp0']) {
    true => '있음',
    false => '없음',
    _ => '?',
  };
  final head = anyReport ? '' : (pageDone ? '채널 보고 없음 · ' : '문서 전 · ');
  return '$head'
      'innerWidth ${n(d['vw'])}(주입 전 ${n(d['vw0'])}) · viewport 원래 $vp · '
      'scrollHeight ${n(d['sh'])} · 내용 ${n(d['h'])}\n'
      '상자 ${box.width.round()}×${box.height.round()} · 미디어 ${d['media'] == true ? '준비됨' : '기다림'}';
}

/// 상자 바탕(웹뷰 setBackgroundColor·문서 html/body) — 몰입 보기와 같은 검정(viewerBg는 라이트·다크 같은 값)
final Color _kBoxBg = TripinColors.light.viewerBg;

/// CSS 색 문자열(rgb)
String _cssColor(Color c) =>
    'rgb(${(c.r * 255).round()},${(c.g * 255).round()},${(c.b * 255).round()})';

/// 임베드 문서에 넣는 스크립트(여러 번 불려도 한 번만 설치 — 다시 부르면 지금 상태를 다시 보고).
/// viewport 메타(data-tripin 표시)·바탕색을 넣고, 내용 높이·미디어 신호를 TripinEmbed 채널로 보낸다. 인스타 요소를 숨기거나 바꾸지 않는다.
String embedProbeScript(Color bg) => _kEmbedProbeJs.replaceAll('%BG%', _cssColor(bg));

const String _kEmbedProbeJs = r'''
(function(){
var w=window,d=document;
if(w.__tripin){w.__tripin.kick();return;}
var T={vw0:0,vp0:null,injected:false,vw:0,dpr:w.devicePixelRatio||1,h:0,sh:0,media:false,noMedia:false,loaded:false};
var loadedAt=0,last='',raf=0;
function prep(){
  var hd=d.head||d.getElementsByTagName('head')[0];
  if(!hd||!d.body) return false;
  if(T.vp0===null){T.vp0=d.querySelectorAll('meta[name="viewport"]').length>0;T.vw0=w.innerWidth;}
  if(!d.querySelector('meta[data-tripin]')){
    var m=d.createElement('meta');m.name='viewport';m.setAttribute('data-tripin','1');
    m.content='width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no';
    hd.appendChild(m);T.injected=true;
  }
  d.documentElement.style.background='%BG%';d.body.style.background='%BG%';
  return true;
}
function media(){
  var vs=d.getElementsByTagName('video'),i;
  for(i=0;i<vs.length;i++){if(vs[i].readyState>=2) return 2;}
  var c=[],im=d.querySelectorAll('img.EmbeddedMediaImage');
  for(i=0;i<im.length;i++) c.push(im[i]);
  if(!c.length){var a=d.images;for(i=0;i<a.length;i++){if(a[i].getBoundingClientRect().width>=w.innerWidth*0.5) c.push(a[i]);}}
  if(!c.length&&!vs.length) return 0;
  for(i=0;i<c.length;i++){if(c[i].complete&&c[i].naturalWidth>0) return 2;}
  return 1;
}
function height(){
  var b=d.body,e=d.querySelector('.Embed'),els=e?[e]:b.children,max=0,i;
  for(i=0;i<els.length;i++){var r=els[i].getBoundingClientRect();if(r.height>0&&r.bottom>max) max=r.bottom;}
  var cs=w.getComputedStyle(b);
  return Math.ceil(max+w.scrollY+(parseFloat(cs.marginBottom)||0)+(parseFloat(cs.paddingBottom)||0));
}
function post(){
  if(!prep()) return;
  var mm=media(),since=T.loaded?Date.now()-loadedAt:0;
  T.vw=w.innerWidth;T.h=height();T.sh=d.documentElement.scrollHeight;
  T.media=mm===2||(T.loaded&&since>3000&&mm===1);
  T.noMedia=T.loaded&&since>3000&&mm===0;
  var s=JSON.stringify(T);
  if(s!==last){last=s;try{TripinEmbed.postMessage(s);}catch(x){}}
}
function kick(){if(raf) return;raf=w.requestAnimationFrame(function(){raf=0;post();});}
w.__tripin={kick:kick,snap:function(){post();return JSON.stringify(T);}};
function start(){
  if(!prep()){setTimeout(start,50);return;}
  try{var ro=new ResizeObserver(kick);ro.observe(d.documentElement);ro.observe(d.body);}catch(x){}
  d.addEventListener('load',kick,true);d.addEventListener('loadeddata',kick,true);d.addEventListener('error',kick,true);
  w.addEventListener('resize',kick);
  function done(){if(!T.loaded){T.loaded=true;loadedAt=Date.now();}kick();}
  if(d.readyState==='complete') done(); else w.addEventListener('load',done);
  var n=0,iv=setInterval(function(){n++;post();if(n>60) clearInterval(iv);},250);
  post();
}
if(d.readyState==='loading') d.addEventListener('DOMContentLoaded',start); else start();
})();
''';

/// 로딩·실패 덮개 = 임베드 모양 뼈대(같은 높이): 머리 띠 54(프로필 원 32 + 막대 둘) · 미디어 4:5(그 저장의 얼굴 — 포스터 바탕·무늬,
/// 프레임이 있으면 첫 사진 — + scrim + RouteLoader + 단계 글) · 바닥 띠(막대 셋). 띠끼리 겹치지 않는다.
/// 실패: 상자 크기·띠는 그대로, 막대만 사라지고 미디어 가운데가 '여기서 재생할 수 없어요' + [인스타에서 열기]로 크로스페이드.
class _Cover extends StatelessWidget {
  const _Cover({required this.save, required this.failed, required this.stage, required this.reel, required this.reduce});
  final Save save;
  final bool failed;
  final PlayerStage stage;
  final String? reel;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fade = reduce ? Duration.zero : Dur.fast;
    final bar = c.onScrim.withValues(alpha: 0.16);
    Widget sk(double w, double h) => Container(width: w, height: h, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(h / 2)));
    // 띠 높이가 실측·애니메이션으로 줄어도 넘침 없이 위에서부터 잘림
    Widget bars(Widget child) => ExcludeSemantics(
          child: AnimatedOpacity(
            opacity: failed ? 0 : 1,
            duration: fade,
            child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, minHeight: 0, maxHeight: double.infinity, child: child)),
          ),
        );
    final center = failed
        ? Padding(
            key: const ValueKey('failed'),
            padding: const EdgeInsets.all(T.s5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(kPlayerFailText, style: t.body2Strong.copyWith(color: c.onScrim), textAlign: TextAlign.center),
                if (reel != null) ...[
                  const SizedBox(height: T.s3),
                  TButton('인스타에서 열기', size: TButtonSize.s, tone: TButtonTone.secondary, icon: TI.externalIcon, onPressed: () => openExternal(reel!)),
                ],
              ],
            ),
          )
        : Column(
            key: const ValueKey('loading'),
            mainAxisSize: MainAxisSize.min,
            children: [
              const RouteLoader(label: '불러오는 중'),
              const SizedBox(height: T.s2),
              SizedBox(
                height: 18,
                child: AnimatedSwitcher(
                  duration: fade,
                  child: Text(
                    kPlayerStageText[stage]!,
                    key: ValueKey(stage),
                    style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.onScrim),
                  ),
                ),
              ),
            ],
          );
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final mediaH = math.min(w * kEmbedMediaRatio, math.max(0.0, h - kEmbedHead));
        final footH = math.max(0.0, h - kEmbedHead - mediaH);
        return ColoredBox(
          color: c.viewerBg,
          child: Column(
            children: [
              SizedBox(
                height: math.min(kEmbedHead, h),
                child: bars(
                  Container(
                    height: kEmbedHead,
                    padding: const EdgeInsets.symmetric(horizontal: T.s3),
                    child: Row(
                      children: [
                        Container(width: 32, height: 32, decoration: BoxDecoration(color: bar, shape: BoxShape.circle)),
                        const SizedBox(width: T.s2),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [sk(96, 10), const SizedBox(height: 6), sk(64, 8)],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: mediaH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeSemantics(child: ReelFlight(save: save, radius: 0)),
                    ColoredBox(color: c.scrim.withValues(alpha: c.scrim.a * 0.6)),
                    Center(child: FittedBox(fit: BoxFit.scaleDown, child: AnimatedSwitcher(duration: fade, child: center))),
                  ],
                ),
              ),
              if (footH > 0)
                SizedBox(
                  height: footH,
                  child: bars(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(T.s3, T.s4, T.s3, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [sk(120, 10), const SizedBox(height: T.s3), sk(72, 8), const SizedBox(height: T.s3), sk(160, 8)],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
