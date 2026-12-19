// 배경 루프(구름·해·점선 흐름·핀 까딱·포스터 무늬 흐름)의 유일한 길(명세 §6.0). 루프는 반드시 이것으로 만든다.
// 도는 조건: enabled · TickerMode 켜짐(지금 탭) · CoveredScope 덮이지 않음 · 앱이 앞에 있음 · 움직임 줄이기 아님.
// 하나라도 아니면 멈추고(값은 그 자리), 움직임 줄이기면 t = 0(쉬는 모습)으로 그린다.
// Timer로 도는 것(프레임 넘김 2.4초 등)도 같은 신호를 [AmbientGate]로 본다(Timer는 TickerMode를 따르지 않음).
import 'package:flutter/widgets.dart';

import '../routes/covered_scope.dart';

bool _appForeground() {
  final s = WidgetsBinding.instance.lifecycleState;
  return s == null || s == AppLifecycleState.resumed;
}

/// 지금 이 자리에서 배경 움직임을 돌려도 되는지(앱 앞·탭 보임·덮이지 않음·움직임 줄이기 아님).
/// 의존을 등록하므로 didChangeDependencies에서 다시 읽으면 바뀜을 안다.
bool ambientAllowed(BuildContext context) =>
    TickerMode.valuesOf(context).enabled &&
    !CoveredScope.isCovered(context) &&
    !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) &&
    _appForeground();

/// 지금 이 자리가 보이는지(앱 앞·탭 보임·덮이지 않음). '움직임 줄이기'는 보지 않는다 —
/// 릴스 영상 재생처럼 배경 장식이 아닌 것용(움직임 줄이기면 부른 쪽이 자동 재생만 끈다). 의존을 등록한다.
bool playbackVisible(BuildContext context) =>
    TickerMode.valuesOf(context).enabled && !CoveredScope.isCovered(context) && _appForeground();

/// State에 섞어 '배경 움직임 켜짐'이 바뀔 때 알림을 받는다(Timer로 도는 것용).
mixin AmbientGate<W extends StatefulWidget> on State<W> {
  bool _gateOn = false;
  AppLifecycleListener? _life;

  /// 지금 켜져 있는지
  bool get ambientOn => _gateOn;

  /// 켜짐이 바뀔 때
  void onAmbientChanged(bool on);

  /// 부품 고유 조건(기본 true) — 바뀌면 [refreshAmbient]를 부른다
  bool get ambientWanted => true;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onStateChange: (_) => refreshAmbient());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    refreshAmbient();
  }

  void refreshAmbient() {
    if (!mounted) return;
    final on = ambientWanted && ambientAllowed(context);
    if (on == _gateOn) return;
    _gateOn = on;
    onAmbientChanged(on);
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }
}

/// 배경 루프 하나. builder의 t는 0~1(반복). reverse면 0→1→0 왕복.
/// 예: AmbientLoop(period: Dur.loopSlow, reverse: true, builder: (c, t, child) => Transform.translate(offset: Offset((t - .5) * 16, 0), child: child), child: cloud)
class AmbientLoop extends StatefulWidget {
  const AmbientLoop({
    super.key,
    required this.period,
    required this.builder,
    this.child,
    this.enabled = true,
    this.reverse = false,
  });

  final Duration period;
  final bool enabled;
  final bool reverse;
  final Widget Function(BuildContext context, double t, Widget? child) builder;
  final Widget? child;

  @override
  State<AmbientLoop> createState() => _AmbientLoopState();
}

class _AmbientLoopState extends State<AmbientLoop> with SingleTickerProviderStateMixin, AmbientGate<AmbientLoop> {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.period);

  @override
  bool get ambientWanted => widget.enabled;

  @override
  void onAmbientChanged(bool on) {
    if (on) {
      _c.repeat(reverse: widget.reverse);
    } else {
      _c.stop(canceled: false);
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 이미 멈춰 있다가 움직임 줄이기로 바뀌어도 쉬는 모습(t = 0)으로
    if ((MediaQuery.maybeDisableAnimationsOf(context) ?? false) && _c.value != 0) _c.value = 0;
  }

  @override
  void didUpdateWidget(AmbientLoop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) _c.duration = widget.period;
    if (oldWidget.enabled != widget.enabled || oldWidget.reverse != widget.reverse) {
      if (ambientOn && oldWidget.reverse != widget.reverse) _c.repeat(reverse: widget.reverse);
      refreshAmbient();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _c, builder: (context, child) => widget.builder(context, _c.value, child), child: widget.child);
}
