// 상호작용 지도(명세 §6.3 PaperMap): flutter_map 위에 타일 층 하나 + 루트 층 + 핀 층(CustomPainter 한 층), FlutterMap 바깥 위에 PinHitLayer.
// 상호작용 = drag | pinchZoom | doubleTapZoom | doubleTapDragZoom(회전 없음), 확대 5~18. 처음엔 점 전체에 맞춤(점 0개면 일본 본섬 36.2, 138.25 · 5).
// 저작권 '© OpenStreetMap' caption 왼쪽 아래 8. 상태를 부품 안에 둔다(T2·R3가 함께 씀):
//  불러오는 중(첫 타일 전) = 같은 상자 surface + 점 세 개 / 실패(첫 묶음 또는 3장 연속) = '지도를 불러오지 못했어요' + [다시 시도] + failExtra
//  / 핀 0개 = 일본 본섬 + 가운데 카드 emptyLabel / 오프라인 = 받아 둔 타일·핀 유지(띠가 알림).
// 컨트롤러: focus · fit · select · highlight · drop · hold · release · pinPoint(화면 전역) · playRoute.
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config/env.dart';
import '../../copy/copy.dart' show kMapLoadFailText, kRetryLabel;
import '../../data/models/plan.dart' show LatLngLite;
import '../graphics/fly_pin.dart' show PinHolds;
import '../graphics/pins.dart' show PinKind;
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import '../widgets/buttons.dart';
import '../widgets/offline_band.dart' show OfflineScope;
import '../widgets/skeleton.dart' show WaitDots;
import 'map_point.dart';
import 'paper_tile_provider.dart';
import 'pin_bitmaps.dart';
import 'pin_hit_layer.dart';
import 'pin_layer.dart';

export 'map_point.dart';

/// 지도 안쪽 여백(맞춤 때 점들이 가장자리에 붙지 않게)
typedef MapPadding = EdgeInsets;

class PaperMapController {
  _PaperMapState? _s;

  bool get attached => _s != null;

  /// 지금 확대(지도가 준비 전이면 null)
  double? get zoom {
    final st = _s;
    if (st == null || !st._ready) return null;
    return st._map.camera.zoom;
  }

  /// 그 핀으로 이동(확대 기본 15, 350ms)
  void focus(int id, {double zoom = 15}) => _s?._focus(id, zoom);

  /// 점 전체에 맞춤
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
    this.interactive = true,
    this.onPinTap,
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
  final bool interactive;
  final void Function(int id)? onPinTap;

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
  final Map<int, Duration> _dropStart = {};
  late final Ticker _ticker;
  Duration _now = Duration.zero;
  bool _ready = false;
  int _reload = 0;
  PaperTileProvider? _provider;
  (bool, bool)? _providerKey;
  AnimationController? _move;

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
    _map.dispose();
    super.dispose();
  }

  void _onHealth() {
    if (mounted) setState(() {});
  }

  PaperTileProvider _providerFor(bool dark) {
    final k = (dark, widget.mini);
    if (_providerKey != k || _provider == null) {
      _providerKey = k;
      _provider = PaperTileProvider(dark: dark, mini: widget.mini, health: _health, generation: _reload);
    }
    return _provider!;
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
    if (reduceMotion(context)) {
      _map.move(center, zoom);
      return;
    }
    _move?.dispose();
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

  void _focus(int id, double zoom) {
    final p = _point(id);
    if (p != null) _animateTo(p.latLng, zoom);
  }

  CameraFit? _fitOf(EdgeInsets? padding) {
    final pts = [for (final p in widget.points) p.latLng, for (final r in widget.route ?? const <LatLngLite>[]) toLatLng(r)];
    if (pts.length < 2) return null;
    return CameraFit.coordinates(coordinates: pts, padding: padding ?? widget.padding, maxZoom: 16, minZoom: 5);
  }

  void _fit(EdgeInsets? padding) {
    if (!_ready) return;
    final f = _fitOf(padding);
    if (f != null) {
      _map.fitCamera(f);
    } else if (widget.points.length == 1) {
      _map.move(widget.points.first.latLng, widget.initialZoom ?? 15);
    }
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
    final flags = widget.interactive
        ? InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom | InteractiveFlag.doubleTapDragZoom
        : InteractiveFlag.none;
    final offline = OfflineScope.of(context);
    final failed = _health.failed && !(offline && _health.loaded);
    final loading = !_health.loaded && !failed;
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
              interactionOptions: InteractionOptions(flags: flags),
              onMapReady: () {
                _ready = true;
                if (widget.dropOnFirstShow && !reduceMotion(context)) _dropAllInOrder();
              },
            ),
            children: [
              TileLayer(
                key: ValueKey(_reload),
                urlTemplate: Env.tileUrl,
                tileProvider: provider,
                tileDisplay: const TileDisplay.fadeIn(),
              ),
              if (widget.route != null && widget.route!.length >= 2)
                RouteLayer(route: [for (final r in widget.route!) toLatLng(r)], progress: _routeP),
              PinLayer(points: widget.points, bitmaps: _bitmaps, state: _pins, extraHeld: PinHolds.instance),
            ],
          ),
          if (widget.interactive && widget.onPinTap != null && !empty)
            Positioned.fill(
              child: PinHitLayer(
                points: widget.points,
                controller: _map,
                onPinTap: widget.onPinTap!,
                isHidden: (id) => _pins.held.contains(id) || PinHolds.instance.isHeld(id),
              ),
            ),
          Positioned(
            left: 8,
            bottom: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(color: c.raised.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(4)),
                child: Text('© OpenStreetMap', style: t.caption.copyWith(color: c.text2)),
              ),
            ),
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
                      TButton(
                        kRetryLabel,
                        size: TButtonSize.s,
                        tone: TButtonTone.secondary,
                        onPressed: () {
                          _health.reset();
                          setState(() {
                            _reload++;
                            _provider = null;
                          });
                        },
                      ),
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
