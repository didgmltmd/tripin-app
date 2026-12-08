// 상호작용 지도(명세 §6.3 PaperMap): flutter_map 위에 타일 층 하나 + 루트 층 + 핀 층(CustomPainter 한 층), FlutterMap 바깥 위에 PinHitLayer.
// 상호작용(kPaperMapFlags) = 끌기 + 관성(flingAnimation) + 두 손가락 이동(pinchMove) + 핀치 확대 + 두 번 눌러 확대 + 두 번 눌러 끌어 확대.
//   회전은 뺀다(핀이 똑바로 서 있게). 확대 5~18. 처음엔 점 전체에 맞춤(점 0개면 일본 본섬 36.2, 138.25 · 5).
//   관성이 없으면 손을 뗀 순간 지도가 뚝 멈추고, 두 손가락 이동이 없으면 핀치가 손가락 사이가 아니라 화면 가운데를 기준으로 된다.
// 카메라는 사용자 것:
//   손가락이 닿으면 앱이 돌리던 카메라 애니메이션(focus·panTo·전체 보기·묶음 확대)과 flutter_map 관성을 멈춘다.
//   panTo(캐러셀 넘김)는 확대를 바꾸지 않고, 핀이 안전한 자리(padding 안)에 이미 있으면 움직이지도 않는다.
// 지도 위 조작 요소(chromeInsets 안쪽): 왼쪽 아래 '© OpenStreetMap'(누르면 openstreetmap.org/copyright) ·
//   오른쪽 아래 [전체 보기](카메라가 '전체 맞춤'에서 벗어났을 때만 보임, 누르면 모든 핀이 들어오게) · 위 가운데 일부 실패 알약.
//   아래 줄은 화면이 같은 줄에 띄운 것(chromeAvoid — R3 [닫기])을 피한다: 남는 폭에 맞춰 글자만 줄이고(12pt까지), 안 되면 그 위로
//   (map_chrome.dart). 아래 줄이 차지하는 높이는 onChromeExtent로 알려 화면이 그 위에 카드를 띄우게 한다.
// 빈 곳(핀·묶음 밖)을 한 번 누르면 onMapTap — 화면이 선택을 푼다(두 번 누름은 확대라 부르지 않음).
// 상태를 부품 안에 둔다(T2·R3가 함께 씀):
//  불러오는 중(첫 타일 전) = 같은 상자 surface + 점 세 개 / 첫 묶음이 모두 실패 = '지도를 불러오지 못했어요' + [다시 시도] + failExtra
//  / 받은 뒤 일부 칸 실패 = 지도는 그대로 + 위 알약 '일부 지도를 불러오지 못했어요 · 다시 시도'(오프라인이면 띠가 알리므로 숨김)
//  / 핀 0개 = 일본 본섬 + 가운데 카드 emptyLabel / 오프라인 = 받아 둔 타일·핀 유지(띠가 알림).
// 컨트롤러: focus · panTo · fit · select · highlight · drop · hold · release · pinPoint(화면 전역) · playRoute.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config/env.dart';
import '../../copy/copy.dart' show kMapLoadFailText, kRetryLabel;
import '../../data/models/plan.dart' show LatLngLite;
import '../../platform/launcher.dart' show openExternal;
import '../graphics/fly_pin.dart' show PinHolds;
import '../graphics/pins.dart' show PinKind, pinHeadFromTip;
import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/buttons.dart';
import '../widgets/offline_band.dart' show OfflineScope;
import '../widgets/pressable.dart';
import '../widgets/skeleton.dart' show WaitDots;
import 'map_chrome.dart';
import 'map_point.dart';
import 'paper_tile_provider.dart';
import 'pin_bitmaps.dart';
import 'pin_hit_layer.dart';
import 'pin_layer.dart';

export 'map_point.dart';

/// 지도 안쪽 여백(맞춤 때 점들이 가장자리에 붙지 않게)
typedef MapPadding = EdgeInsets;

/// 상호작용 지도의 손동작(회전만 뺌)
const int kPaperMapFlags = InteractiveFlag.drag |
    InteractiveFlag.flingAnimation |
    InteractiveFlag.pinchMove |
    InteractiveFlag.pinchZoom |
    InteractiveFlag.doubleTapZoom |
    InteractiveFlag.doubleTapDragZoom;

/// OSM 저작권·라이선스 안내(ODbL)
const kOsmCopyrightUrl = 'https://www.openstreetmap.org/copyright';

/// 받은 뒤 일부 타일이 실패했을 때 알약 글자
const kMapPartialFailText = '일부 지도를 불러오지 못했어요';

/// 모든 핀이 들어오게 맞추는 버튼
const kMapFitAllLabel = '전체 보기';

/// [전체 보기] 버튼 키(시험)
const kMapFitAllKey = ValueKey('map-fit-all');

class PaperMapController {
  _PaperMapState? _s;

  bool get attached => _s != null;

  /// 지금 확대(지도가 준비 전이면 null)
  double? get zoom {
    final st = _s;
    if (st == null || !st._ready) return null;
    return st._map.camera.zoom;
  }

  /// 지금 가운데(지도가 준비 전이면 null)
  LatLng? get center {
    final st = _s;
    if (st == null || !st._ready) return null;
    return st._map.camera.center;
  }

  /// 그 핀을 보러 감(확대 기본 15, 350ms) — 몰입 보기 [지도]·여행 지도 들어올 때처럼 '그 장소를 보여 줘'일 때
  void focus(int id, {double zoom = 15}) => _s?._focus(id, zoom);

  /// 그 핀이 보이게만 옮김(확대 유지). 이미 안전한 자리(padding 안)에 보이면 움직이지 않는다 — 캐러셀 넘기기
  void panTo(int id) => _s?._panTo(id);

  /// 점 전체에 맞춤(바로)
  void fit({EdgeInsets? padding}) => _s?._fit(padding);

  /// 고른 핀(1.15배 + 위로)
  void select(int? id) => _s?._setSelected(id);

  /// 강조(목록 행을 누른 채 머묾 등)
  void highlight(int? id) => _s?._setHighlighted(id);

  /// 그 자리에서 떨어지기 + 물결(보류 풀림)
  void drop(int id) => _s?._drop(id);

  /// 그리지 않음(비행이 내려앉을 때까지)
  void hold(int id) => _s?._hold(id);

  void release(int id) => _s?._release(id);

  /// 핀 끝점의 화면 좌표(루트 Overlay 기준 — 전역). 지도에 없거나 화면 밖 멀리면 null
  Offset? pinPoint(int id) => _s?._pinPoint(id);

  /// 루트가 그려지고(700ms) 번호 핀이 그 순서로 떨어짐(SM12). 움직임 줄이기면 바로 끝 모습.
  Future<void> playRoute({bool pins = true, bool route = true}) => _s?._playRoute(pins: pins, route: route) ?? Future.value();
}

class PaperMap extends StatefulWidget {
  const PaperMap({
    super.key,
    required this.points,
    this.route,
    this.controller,
    this.padding = const EdgeInsets.all(48),
    this.chromeInsets = EdgeInsets.zero,
    this.chromeAvoid = const [],
    this.onChromeExtent,
    this.interactive = true,
    this.onPinTap,
    this.onMapTap,
    this.dropOnFirstShow = false,
    this.emptyCenter,
    this.emptyLabel,
    this.failExtra,
    this.mini = false,
    this.initialZoom,
  });

  final List<MapPoint> points;
  final List<LatLngLite>? route;
  final PaperMapController? controller;
  final MapPadding padding;

  /// 지도 위 조작 요소(저작권 표기·[전체 보기]·일부 실패 알약)를 둘 안쪽 여백 — 화면이 지도 위에 띄운 줄(캐러셀·바닥 버튼)을 피해서
  final EdgeInsets chromeInsets;

  /// 아래 조작 요소가 피할 것(지도 상자 좌표) — 화면이 그 줄에 띄운 버튼(R3 바닥 [닫기] 알약). 규칙은 map_chrome.dart
  final List<Rect> chromeAvoid;

  /// 아래 조작 요소가 지도 아래 끝에서 차지하는 높이가 정해지거나 바뀌면(프레임 뒤에) — 화면이 그 위에 카드를 띄울 때(R3 미리보기 카드)
  final ValueChanged<double>? onChromeExtent;
  final bool interactive;
  final void Function(int id)? onPinTap;

  /// 빈 곳(핀·묶음 밖)을 한 번 누름 — 화면이 선택을 푼다
  final VoidCallback? onMapTap;

  /// 처음 보일 때 핀이 차례로 떨어짐(60ms 간격, 상한 8)
  final bool dropOnFirstShow;
  final LatLngLite? emptyCenter;

  /// 핀 0개일 때 가운데 카드 글자(T2·R3: '장소를 찾으면 여기에 핀이 꽂혀요')
  final String? emptyLabel;

  /// 실패 상자 안 추가 줄(T2: 글자 버튼 '목록으로 보기')
  final Widget? failExtra;

  /// 작은 지도 행렬(StaticMap)
  final bool mini;

  /// 점이 하나일 때 확대(기본 15)
  final double? initialZoom;

  @override
  State<PaperMap> createState() => _PaperMapState();
}

class _PaperMapState extends State<PaperMap> with TickerProviderStateMixin {
  final MapController _map = MapController();
  final GlobalKey _box = GlobalKey();
  final TileHealth _health = TileHealth();
  final PinBitmaps _bitmaps = PinBitmaps();
  final PinLayerState _pins = PinLayerState();
  final ValueNotifier<double> _routeP = ValueNotifier(1);

  /// 카메라가 '전체 맞춤'에서 벗어남([전체 보기] 보임)
  final ValueNotifier<bool> _away = ValueNotifier(false);
  final Map<int, Duration> _dropStart = {};
  late final Ticker _ticker;
  Duration _now = Duration.zero;
  bool _ready = false;
  int _retry = 0;
  PaperTileProvider? _provider;
  (bool, bool)? _providerKey;
  AnimationController? _move;

  /// flutter_map이 관성·두 번 눌러 확대 애니메이션을 돌리는 중
  bool _inertia = false;
  Object? _fitKey;
  MapCamera? _fitCam;

  /// 마지막으로 알린 아래 조작 요소 높이
  double? _chromeExtent;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.controller?._s = this;
    _health.addListener(_onHealth);
  }

  @override
  void didUpdateWidget(PaperMap old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?._s = null;
      widget.controller?._s = this;
    }
    if (old.points != widget.points || old.route != widget.route || old.padding != widget.padding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateAway();
      });
    }
  }

  @override
  void dispose() {
    if (widget.controller?._s == this) widget.controller?._s = null;
    _ticker.dispose();
    _move?.dispose();
    _health.removeListener(_onHealth);
    _health.dispose();
    _bitmaps.dispose();
    _pins.dispose();
    _routeP.dispose();
    _away.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onHealth() {
    if (mounted) setState(() {});
  }

  // 배치 중(LayoutBuilder)에 정해지므로 화면에는 프레임 뒤에 알린다
  void _reportChromeExtent(double v) {
    if (_chromeExtent == v || widget.onChromeExtent == null) return;
    _chromeExtent = v;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _chromeExtent == v) widget.onChromeExtent?.call(v);
    });
  }

  PaperTileProvider _providerFor(bool dark) {
    final k = (dark, widget.mini);
    if (_providerKey != k || _provider == null) {
      _providerKey = k;
      _provider = PaperTileProvider(dark: dark, mini: widget.mini, health: _health);
    }
    return _provider!;
  }

  /// [다시 시도]: flutter_map이 칸마다 다시 묻게 한다 — 받은 칸은 캐시에서 그대로(깜빡이지 않음), 실패한 칸만 새로 받는다.
  /// 받은 칸이 하나도 없을 때(전체 실패 상자)만 셈을 처음부터(불러오는 중으로). 일부 실패 알약에서는 셈을 두어 지도를 덮지 않는다.
  void _retryTiles() {
    if (!_health.loaded) _health.reset();
    setState(() => _retry++);
  }

  // ---------- 카메라 ----------

  MapPoint? _point(int id) {
    for (final p in widget.points) {
      if (p.id == id) return p;
    }
    return null;
  }

  void _animateTo(LatLng center, double zoom) {
    if (!_ready) return;
    final from = _map.camera;
    _move?.dispose();
    _move = null;
    if (reduceMotion(context)) {
      _map.move(center, zoom);
      return;
    }
    final c = AnimationController(vsync: this, duration: Dur.pop);
    _move = c;
    final a = CurvedAnimation(parent: c, curve: Ease.out);
    c.addListener(() {
      final t = a.value;
      _map.move(
        LatLng(from.center.latitude + (center.latitude - from.center.latitude) * t,
            from.center.longitude + (center.longitude - from.center.longitude) * t),
        from.zoom + (zoom - from.zoom) * t,
      );
    });
    c.forward();
  }

  /// 손가락이 닿음: 앱 애니메이션과 flutter_map 관성을 멈춘다(카메라는 사용자 것)
  void _onUserTouch() {
    _move?.stop();
    // 끊는 이동이 실제로 일어났을 때만 관성이 끝난 것으로 친다(못 끊었으면 끝 이벤트가 올 때까지 그대로)
    if (_inertia && _ready && _interruptMapAnimation()) _inertia = false;
  }

  /// flutter_map 관성·두 번 눌러 확대 애니메이션을 끊는다. 8.4.0에는 끊는 공개 API가 없어 보이지 않을 만큼 작은 MapController 이동을 보낸다.
  /// 기대는 flutter_map 8.4.0 동작(map_controller_impl.dart — 버전을 올리면 map_gestures_test '관성 중 손가락' 두 시험이 잡는다):
  /// - _emitMapEvent(661~664행): source가 mapController인 MapEventMove면 interruptAnimatedMovement로 애니메이션을 멈춘다.
  /// - moveRaw(171행 clampZoom, 175~178행): 확대를 min~max로 자른 뒤 카메라가 같으면 이동이 아니다(false, 이벤트 없음).
  ///   그래서 확대만 +ε 하면 최대 확대 18에서 잘려 끊기지 않는다 → 확대는 두고 가운데를 아주 조금 옮긴다
  ///   (경도 1e-9도 = 확대 18에서 0.001px 미만, 확대 단계가 바뀌지 않아 타일 묶음도 그대로). 그래도 같은 카메라면 확대를 범위 안쪽으로 민다.
  bool _interruptMapAnimation() {
    const eps = 1e-9;
    final c = _map.camera;
    final lng = c.center.longitude;
    // 180도 경계를 넘지 않게 0 쪽으로
    if (_map.move(LatLng(c.center.latitude, lng + (lng > 0 ? -eps : eps)), c.zoom)) return true;
    final up = c.zoom + eps <= (c.maxZoom ?? double.infinity);
    return _map.move(c.center, up ? c.zoom + eps : c.zoom - eps);
  }

  void _onMapEvent(MapEvent e) {
    switch (e) {
      case MapEventFlingAnimationStart() || MapEventDoubleTapZoomStart():
        _inertia = true;
      case MapEventFlingAnimationEnd() || MapEventFlingAnimationNotStarted() || MapEventDoubleTapZoomEnd():
        _inertia = false;
      default:
        break;
    }
  }

  void _focus(int id, double zoom) {
    final p = _point(id);
    if (p != null) _animateTo(p.latLng, zoom);
  }

  /// 핀이 놓여도 가려지지 않는 자리(padding 안쪽, 지도 상자 좌표)
  Rect _safeRect(Size size) {
    final pad = widget.padding;
    final r = Rect.fromLTRB(pad.left, pad.top, size.width - pad.right, size.height - pad.bottom);
    return r.width >= 1 && r.height >= 1 ? r : (Offset.zero & size).deflate(math.min(48, size.shortestSide / 4));
  }

  void _panTo(int id) {
    final p = _point(id);
    if (p == null || !_ready) return;
    final cam = _map.camera;
    final size = cam.nonRotatedSize;
    final safe = _safeRect(size);
    final tip = cam.latLngToScreenOffset(p.latLng);
    final headTop = tip + pinHeadFromTip(p.kind, p.size) - Offset(0, p.size / 2);
    if (safe.contains(tip) && safe.contains(headTop)) return;
    // 핀 끝점이 안전한 자리 가운데에 오게(확대 그대로)
    _animateTo(cam.screenOffsetToLatLng(size.center(Offset.zero) + (tip - safe.center)), cam.zoom);
  }

  CameraFit? _fitOf(EdgeInsets? padding) {
    final pts = [for (final p in widget.points) p.latLng, for (final r in widget.route ?? const <LatLngLite>[]) toLatLng(r)];
    if (pts.length < 2) return null;
    return CameraFit.coordinates(coordinates: pts, padding: padding ?? widget.padding, maxZoom: 16, minZoom: 5);
  }

  void _fit(EdgeInsets? padding) {
    if (!_ready) return;
    _move?.stop();
    final f = _fitOf(padding);
    if (f != null) {
      _map.fitCamera(f);
    } else if (widget.points.length == 1) {
      _map.move(widget.points.first.latLng, widget.initialZoom ?? 15);
    }
  }

  /// '전체 맞춤' 카메라(점·경로·padding·지도 크기가 같으면 다시 계산하지 않음)
  MapCamera? _fitTarget(MapCamera cam) {
    final key = (widget.points, widget.route, widget.padding, cam.nonRotatedSize, widget.initialZoom);
    if (key == _fitKey) return _fitCam;
    _fitKey = key;
    final f = _fitOf(widget.padding);
    if (f != null) {
      _fitCam = f.fit(cam);
    } else if (widget.points.length == 1) {
      _fitCam = cam.withPosition(center: widget.points.first.latLng, zoom: widget.initialZoom ?? 15);
    } else {
      _fitCam = null;
    }
    return _fitCam;
  }

  /// 카메라가 '전체 맞춤'에서 화면 24pt 넘게 옮겨졌거나 확대가 0.3 넘게 다르면 [전체 보기]를 보인다
  void _updateAway([MapCamera? cam]) {
    if (!_ready || !widget.interactive) return _setAway(false);
    final c = cam ?? _map.camera;
    final t = _fitTarget(c);
    if (t == null) return _setAway(false);
    final moved = (c.projectAtZoom(c.center) - c.projectAtZoom(t.center)).distance;
    _setAway(moved > 24 || (c.zoom - t.zoom).abs() > 0.3);
  }

  void _setAway(bool v) {
    if (_away.value == v) return;
    // 지도가 배치 중(크기 바뀜)에 알릴 수 있어, 그리는 단계면 프레임 뒤로 미룬다
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateAway();
      });
      return;
    }
    _away.value = v;
  }

  /// [전체 보기]: 모든 핀이 들어오게(350ms, 줄이기면 바로)
  void _showAll() {
    if (!_ready) return;
    final t = _fitTarget(_map.camera);
    if (t != null) _animateTo(t.center, t.zoom);
  }

  /// 묶음 원 누름: 그 묶음의 점들이 들어오게 확대(적어도 한 단계)
  void _zoomInto(List<MapPoint> members) {
    if (!_ready || members.isEmpty) return;
    final cam = _map.camera;
    final fitted = CameraFit.coordinates(coordinates: [for (final m in members) m.latLng], padding: widget.padding, maxZoom: 16, minZoom: 5)
        .fit(cam);
    _animateTo(fitted.center, math.min(18, math.max(fitted.zoom, cam.zoom + 1)));
  }

  Offset? _pinPoint(int id) {
    final p = _point(id);
    final box = _box.currentContext?.findRenderObject();
    if (p == null || !_ready || box is! RenderBox || !box.attached) return null;
    final local = _map.camera.latLngToScreenOffset(p.latLng);
    if (!(Offset.zero & box.size).inflate(200).contains(local)) return null;
    return box.localToGlobal(local);
  }

  // ---------- 핀 상태 ----------

  void _setSelected(int? id) {
    _pins.selected = id;
    _pins.changed();
  }

  void _setHighlighted(int? id) {
    _pins.highlighted = id;
    _pins.changed();
  }

  void _hold(int id) {
    _pins.held = {..._pins.held, id};
    _pins.changed();
  }

  void _release(int id) {
    _pins.held = {..._pins.held}..remove(id);
    _pins.changed();
  }

  void _drop(int id) {
    _pins.held = {..._pins.held}..remove(id);
    if (reduceMotion(context)) {
      _pins.changed();
      return;
    }
    _dropStart[id] = _now;
    _pins.drops = {..._pins.drops, id: 0};
    if (!_ticker.isActive) _ticker.start();
    _pins.changed();
  }

  void _onTick(Duration elapsed) {
    _now = elapsed;
    final next = <int, double>{};
    _dropStart.removeWhere((id, start) {
      final ms = (elapsed - start).inMicroseconds / 1000;
      if (ms > 1200) return true;
      next[id] = ms;
      return false;
    });
    _pins.drops = next;
    _pins.changed();
    if (_dropStart.isEmpty) {
      _ticker.stop();
      _now = Duration.zero;
    }
  }

  void _dropAllInOrder() {
    final ids = [for (final p in widget.points) p.id];
    for (var i = 0; i < ids.length; i++) {
      _hold(ids[i]);
    }
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      Timer(Stagger.of(i), () {
        if (mounted) _drop(id);
      });
    }
  }

  Future<void> _playRoute({required bool pins, required bool route}) async {
    if (!mounted) return;
    final numbered = [for (final p in widget.points) if (p.kind == PinKind.number) p];
    if (reduceMotion(context)) {
      _routeP.value = 1;
      for (final p in numbered) {
        _release(p.id);
      }
      return;
    }
    if (pins) {
      for (final p in numbered) {
        _hold(p.id);
      }
    }
    final c = AnimationController(vsync: this, duration: Dur.draw);
    final dropped = <int>{};
    c.addListener(() {
      final t = Ease.inOut.transform(c.value);
      if (route) _routeP.value = t;
      if (!pins) return;
      for (var i = 0; i < numbered.length; i++) {
        final at = numbered.length <= 1 ? 0.0 : i / (numbered.length - 1);
        if (t >= at - 0.001 && dropped.add(numbered[i].id)) _drop(numbered[i].id);
      }
    });
    if (route) _routeP.value = 0;
    await c.forward();
    c.dispose();
    if (mounted) _routeP.value = 1;
  }

  // ---------- 그리기 ----------

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final provider = _providerFor(c.isDark);
    final empty = widget.points.isEmpty;
    final fit = _fitOf(widget.padding);
    final center = empty
        ? (widget.emptyCenter == null ? kJapanCenter : toLatLng(widget.emptyCenter!))
        : (widget.points.length == 1 ? widget.points.first.latLng : null);
    final live = widget.interactive;
    final offline = OfflineScope.of(context);
    final failed = _health.failed && !(offline && _health.loaded);
    final loading = !_health.loaded && !failed;
    final partial = live && _health.partial && !offline;
    final inset = widget.chromeInsets;
    final fade = reduceMotion(context) ? Duration.zero : Dur.fast;
    return ClipRect(
      child: Stack(
        key: _box,
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: center ?? kJapanCenter,
              initialZoom: empty ? kJapanZoom : (widget.initialZoom ?? 15),
              initialCameraFit: center == null ? fit : null,
              minZoom: 5,
              maxZoom: 18,
              backgroundColor: c.surface,
              interactionOptions: InteractionOptions(flags: live ? kPaperMapFlags : InteractiveFlag.none),
              onMapReady: () {
                _ready = true;
                if (widget.dropOnFirstShow && !reduceMotion(context)) _dropAllInOrder();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _updateAway();
                });
              },
              onPointerDown: live ? (_, _) => _onUserTouch() : null,
              onTap: live && widget.onMapTap != null ? (_, _) => widget.onMapTap!() : null,
              onMapEvent: live ? _onMapEvent : null,
              onPositionChanged: live ? (cam, _) => _updateAway(cam) : null,
            ),
            children: [
              TileLayer(
                urlTemplate: Env.tileUrl,
                tileProvider: provider,
                tileDisplay: const TileDisplay.fadeIn(),
                // 값이 바뀌면 flutter_map이 칸마다 새 공급자로 다시 묻는다: 받은 칸은 캐시에서 그대로, 실패한 칸만 다시 받음
                additionalOptions: {'retry': '$_retry', 'tone': c.isDark ? 'dark' : 'light'},
              ),
              if (widget.route != null && widget.route!.length >= 2)
                RouteLayer(route: [for (final r in widget.route!) toLatLng(r)], progress: _routeP),
              PinLayer(points: widget.points, bitmaps: _bitmaps, state: _pins, extraHeld: PinHolds.instance),
            ],
          ),
          if (live && !empty)
            Positioned.fill(
              child: PinHitLayer(
                points: widget.points,
                controller: _map,
                state: _pins,
                extraHeld: PinHolds.instance,
                onPinTap: widget.onPinTap,
                onClusterTap: _zoomInto,
              ),
            ),
          Positioned.fill(
            child: _BottomChrome(
              insets: inset,
              avoid: widget.chromeAvoid,
              live: live,
              fitAll: live && !empty,
              away: _away,
              settled: !loading && !failed,
              fade: fade,
              onFitAll: _showAll,
              onExtent: _reportChromeExtent,
            ),
          ),
          if (live)
            Positioned(
              left: 0,
              right: 0,
              top: inset.top + T.s2,
              child: Center(child: _PartialPill(visible: partial, fade: fade, onTap: _retryTiles)),
            ),
          if (empty && widget.emptyLabel != null && !loading && !failed)
            Center(
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: T.s10),
                  padding: const EdgeInsets.symmetric(horizontal: T.s5, vertical: T.s4),
                  decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rLg), boxShadow: c.shadow2, border: c.outline),
                  child: Text(widget.emptyLabel!, style: t.body2Strong.copyWith(color: c.text1), textAlign: TextAlign.center),
                ),
              ),
            ),
          if (loading)
            Positioned.fill(
              child: ColoredBox(
                color: c.surface,
                child: Center(child: WaitDots(color: c.text3, semanticsLabel: '지도를 불러오는 중')),
              ),
            ),
          if (failed)
            Positioned.fill(
              child: ColoredBox(
                color: c.surface,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(kMapLoadFailText, style: t.body2Strong.copyWith(color: c.text1)),
                      const SizedBox(height: T.s3),
                      TButton(kRetryLabel, size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: _retryTiles),
                      if (widget.failExtra != null) widget.failExtra!,
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 저작권 표기 보이는 상자 키(시험)
const kMapAttributionKey = ValueKey('map-attribution');

const _kOsmLabel = '© OpenStreetMap';
// 저작권 표기: 글자 배율 상한(법적 표기라 크게 키우지 않음) · 상자 안쪽 여백 · 누름 자리(보이는 상자 둘레)
const _kAttrMaxScale = 1.15;
const _kAttrPad = EdgeInsets.symmetric(horizontal: 4, vertical: 1);
const _kAttrHit = T.s2;
// [전체 보기]: 글자 배율 상한 · 알약 높이 · 옆 여백 · 아이콘 · 아이콘 뒤 틈 · 누름 자리 위아래
const _kFitMaxScale = 1.3;
const _kFitHeight = 36.0;
const _kFitPadX = T.s3;
const _kFitIcon = 16.0;
const _kFitIconGap = 6.0;
const _kFitHit = T.s1;

/// 아래 조작 요소 줄(왼쪽 저작권 표기 · 오른쪽 [전체 보기]). 자리는 layoutMapChrome(map_chrome.dart)이 정한다 —
/// 글자 폭은 그리는 Text와 같은 스타일·배율로 재고, 줄여야 하면 그 폭(글자 높이는 그대로)을 요소에 넘긴다.
class _BottomChrome extends StatelessWidget {
  const _BottomChrome({
    required this.insets,
    required this.avoid,
    required this.live,
    required this.fitAll,
    required this.away,
    required this.settled,
    required this.fade,
    required this.onFitAll,
    required this.onExtent,
  });

  final EdgeInsets insets;
  final List<Rect> avoid;
  final bool live;

  /// [전체 보기]를 둠(상호작용 지도 · 핀 있음) — 보일지는 away·settled
  final bool fitAll;
  final ValueListenable<bool> away;

  /// 불러오는 중·실패 상자가 아님
  final bool settled;
  final Duration fade;
  final VoidCallback onFitAll;
  final ValueChanged<double> onExtent;

  /// 그리는 Text와 같은 크기(DefaultTextStyle에 합친 스타일·굵은 글씨 설정이면 bold — Text.build와 같음·같은 배율 상한·같은 줄 높이 규칙)
  static Size _textSize(BuildContext context, String s, TextStyle style, double maxScale) {
    final dts = DefaultTextStyle.of(context);
    var effective = dts.style.merge(style);
    if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    final tp = TextPainter(
      text: TextSpan(text: s, style: effective),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxScale),
      textHeightBehavior: dts.textHeightBehavior ?? DefaultTextHeightBehavior.maybeOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final size = tp.size;
    tp.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final osm = _textSize(context, _kOsmLabel, t.caption, _kAttrMaxScale);
    final fit = fitAll ? _textSize(context, kMapFitAllLabel, t.captionStrong, _kFitMaxScale) : null;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final l = layoutMapChrome(
          box: size,
          insets: insets,
          avoid: avoid,
          attribution: ChromePiece(
            fixed: _kAttrPad.horizontal,
            text: osm.width,
            fontSize: scaler.clamp(maxScaleFactor: _kAttrMaxScale).scale(t.caption.fontSize!),
            height: osm.height + _kAttrPad.vertical,
          ),
          fitAll: fit == null
              ? null
              : ChromePiece(
                  fixed: 2 * _kFitPadX + _kFitIcon + _kFitIconGap + (c.outline?.dimensions.horizontal ?? 0),
                  text: fit.width,
                  fontSize: scaler.clamp(maxScaleFactor: _kFitMaxScale).scale(t.captionStrong.fontSize!),
                  height: _kFitHeight,
                ),
        );
        onExtent(chromeExtent([l.attribution, l.fitAll]));
        final a = l.attribution, f = l.fitAll;
        return Stack(
          children: [
            Positioned(
              left: a.side - _kAttrHit,
              bottom: a.bottom - _kAttrHit,
              child: _Attribution(live: live, squeeze: a.textScale < 1 ? Size(osm.width * a.textScale, osm.height) : null),
            ),
            if (f != null)
              Positioned(
                right: f.side,
                bottom: f.bottom - _kFitHit,
                child: ValueListenableBuilder<bool>(
                  valueListenable: away,
                  builder: (context, away, _) => _FitAllButton(
                    visible: away && settled,
                    fade: fade,
                    onTap: onFitAll,
                    squeeze: f.textScale < 1 ? Size(fit!.width * f.textScale, fit.height) : null,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 글자를 주어진 폭에 맞춰 줄임(높이 그대로, 가운데) — 아래 조작 요소가 피할 것 옆 남는 폭에 들어갈 때
Widget _squeezed(Widget text, Size? squeeze) =>
    squeeze == null ? text : SizedBox.fromSize(size: squeeze, child: FittedBox(fit: BoxFit.scaleDown, child: text));

/// 왼쪽 아래 '© OpenStreetMap'(caption, raised 80%). 상호작용 지도에서는 누르면 OSM 저작권 안내(ODbL)를 연다.
/// 누름 자리는 글자 둘레 8까지(보이는 상자는 chromeInsets 안쪽 왼쪽·아래 8). squeeze면 글자를 그 크기에 맞춰 줄임(_BottomChrome).
class _Attribution extends StatelessWidget {
  const _Attribution({required this.live, this.squeeze});
  final bool live;
  final Size? squeeze;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final label = Padding(
      padding: const EdgeInsets.all(_kAttrHit),
      child: Container(
        key: kMapAttributionKey,
        padding: _kAttrPad,
        decoration: BoxDecoration(color: c.raised.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(4)),
        // 법적 표기라 1.15배까지만 키운다. 같은 줄의 버튼 옆에 들어가지 않으면 _BottomChrome이 줄이거나 올린다.
        child: _squeezed(
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: _kAttrMaxScale,
            child: Text(_kOsmLabel, style: t.caption.copyWith(color: c.text2), maxLines: 1),
          ),
          squeeze,
        ),
      ),
    );
    if (!live) return IgnorePointer(child: ExcludeSemantics(child: label));
    return Pressable(
      onTap: () => unawaited(openExternal(kOsmCopyrightUrl, map: true)),
      semanticsLabel: '지도 데이터 © OpenStreetMap 기여자, 저작권 안내 열기',
      child: ExcludeSemantics(child: label),
    );
  }
}

/// 오른쪽 아래 [전체 보기](raised 알약 36, 누름 자리 44). 보일 때만 누를 수 있고, 나타남·사라짐은 150ms 페이드(줄이기면 바로).
/// squeeze면 글자를 그 크기에 맞춰 줄임(알약 높이·누름 자리는 그대로 — _BottomChrome).
class _FitAllButton extends StatelessWidget {
  const _FitAllButton({required this.visible, required this.fade, required this.onTap, this.squeeze});
  final bool visible;
  final Duration fade;
  final VoidCallback onTap;
  final Size? squeeze;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: fade,
          curve: Ease.out,
          child: Pressable(
            key: kMapFitAllKey,
            onTap: onTap,
            semanticsLabel: kMapFitAllLabel,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: _kFitHit),
              child: Container(
                height: _kFitHeight,
                padding: const EdgeInsets.symmetric(horizontal: _kFitPadX),
                decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(_kFitHeight / 2), boxShadow: c.shadow1, border: c.outline),
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TripinIcon(TI.expand, size: _kFitIcon, color: c.text1),
                      const SizedBox(width: _kFitIconGap),
                      _squeezed(
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: _kFitMaxScale,
                          child: Text(kMapFitAllLabel, style: t.captionStrong.copyWith(color: c.text1), maxLines: 1),
                        ),
                        squeeze,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 위 가운데 '일부 지도를 불러오지 못했어요 · 다시 시도'(raised 알약 32). 누르면 실패한 칸만 다시 받는다.
class _PartialPill extends StatelessWidget {
  const _PartialPill({required this.visible, required this.fade, required this.onTap});
  final bool visible;
  final Duration fade;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final style = t.captionStrong.copyWith(color: c.text1);
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: fade,
          curve: Ease.out,
          child: Pressable(
            onTap: onTap,
            semanticsLabel: '$kMapPartialFailText, $kRetryLabel',
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: T.s3),
              decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(16), boxShadow: c.shadow1, border: c.outline),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TripinIcon(TI.warning, size: 16, color: c.text2),
                    const SizedBox(width: 6),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: kMapPartialFailText),
                          TextSpan(text: ' · $kRetryLabel', style: style.copyWith(color: c.accentText)),
                        ]),
                        style: style,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
