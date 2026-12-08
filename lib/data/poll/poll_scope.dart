// 화면에 붙이는 폴링(명세 §4.9). 등록한 화면이 '안 보이면' 그 회차를 건너뛴다:
// 안 보임 = !TickerMode.valuesOf(context).enabled(다른 탭) 또는 CoveredScope.isCovered(context)(위에 PageRoute).
// 모달 시트(PopupRoute)가 위에 있을 때는 계속 돈다(웹과 같음). 다시 보이면 그 키를 즉시 한 번.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/routes/covered_scope.dart';
import '../api/api_client.dart' show CancelToken;
import '../providers.dart';

export 'poller.dart' show PollEvery;

/// 키 하나를 every마다 다시 받는다(saves 4초 · trip(id) 5초). resKey가 null이면 등록하지 않는다(데이터 준비 전).
class PollScope extends ConsumerStatefulWidget {
  const PollScope({super.key, required this.resKey, required this.every, this.when, required this.child});

  final ResKey? resKey;
  final Duration every;

  /// 추가 조건(예: 일정 탭이 보일 때만). false면 그 회차를 건너뜀
  final bool Function()? when;
  final Widget child;

  @override
  ConsumerState<PollScope> createState() => _PollScopeState();
}

class _PollScopeState extends ConsumerState<PollScope> {
  VoidCallback? _off;
  bool _visible = true;

  bool _wanted() => _visible && (widget.when?.call() ?? true);

  void _register() {
    _off?.call();
    _off = null;
    final k = widget.resKey;
    if (k == null) return;
    _off = ref.read(pollerProvider).register(k, widget.every, _wanted);
  }

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final was = _visible;
    _visible = TickerMode.valuesOf(context).enabled && !CoveredScope.isCovered(context);
    final k = widget.resKey;
    if (!was && _visible && k != null) ref.read(pollerProvider).tickNow(k);
  }

  @override
  void didUpdateWidget(PollScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resKey != widget.resKey || oldWidget.every != widget.every) _register();
  }

  @override
  void dispose() {
    _off?.call();
    _off = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 캐시 밖 루프(F4 연결 코드 상태 2초)를 폴러와 같은 규칙으로. enabled가 false면 돌지 않는다(만료·연결 완료 뒤 멈춤).
class PollTask extends ConsumerStatefulWidget {
  const PollTask({super.key, required this.run, required this.every, this.enabled = true, this.name = 'task', required this.child});

  /// 진단 기록의 이름(설정 > 개발 > 진단)
  final String name;

  /// 한 회차. 화면이 사라지면 cancel이 취소된다.
  final Future<void> Function(CancelToken cancel) run;
  final Duration every;
  final bool enabled;
  final Widget child;

  @override
  ConsumerState<PollTask> createState() => _PollTaskState();
}

class _PollTaskState extends ConsumerState<PollTask> {
  VoidCallback? _off;
  bool _visible = true;

  void _sync() {
    _off?.call();
    _off = null;
    if (!widget.enabled) return;
    _off = ref.read(pollerProvider).addTask((c) => widget.run(c), widget.every, () => _visible, widget.name);
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled && !CoveredScope.isCovered(context);
  }

  @override
  void didUpdateWidget(PollTask oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled || oldWidget.every != widget.every) _sync();
  }

  @override
  void dispose() {
    _off?.call();
    _off = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
