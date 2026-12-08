// 토스트(명세 §6.1 Toast, 웹 ui/toast.tsx). 명령형 toast(text) + 앱 builder가 한 번 두는 ToastHost.
// - 기준선은 맨 위 라우트의 ToastAnchor가 정한다(알약 있음: 아래 끝 = 알약 위 − 8 / V1: fromTop / T2: 캐러셀 위 − 8).
//   ToastAnchor가 없으면 아래 안전 영역 + 16.
// - 폭 = 화면 − 32, 최소 높이 48, 반경 24, ink 바탕 onInk 글자 body2Strong(2줄), 아이콘 20(check·error·info — 웹과 같음).
// - 기준선 쪽 12에서 나옴(Springs.enter) · 성공·정보 2.2초, 오류 3.5초 · 기준선 반대쪽으로 쓸면 바로 닫힘 · 새 토스트는 바꿔치기.
// - 햅틱은 부른 쪽이. 토스트는 liveRegion(VoiceOver가 읽음). 토스트 밖은 누름을 막지 않는다.
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../icons/tripin_icon.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';

enum ToastTone { info, success, error }

class _ToastData {
  _ToastData(this.id, this.text, this.tone, this.stay);
  final int id;
  final String text;
  final ToastTone tone;
  final Duration stay;
}

class _AnchorEntry {
  _AnchorEntry(this.context, this.bottom, this.fromTop);
  final BuildContext context;
  double bottom;
  bool fromTop;
}

/// 토스트 상태(앱에 하나)
class ToastController {
  ToastController._();
  static final instance = ToastController._();

  final ValueNotifier<_ToastData?> _current = ValueNotifier(null);
  final List<_AnchorEntry> _anchors = [];
  int _seq = 0;

  /// 시험·로그아웃: 떠 있는 토스트를 바로 걷음
  void dismiss() => _current.value = null;

  /// 지금 떠 있는 글자(시험용)
  String? get currentText => _current.value?.text;

  void _show(String text, ToastTone tone, Duration? duration) {
    final stay = duration ?? (tone == ToastTone.error ? const Duration(milliseconds: 3500) : const Duration(milliseconds: 2200));
    _current.value = _ToastData(++_seq, text, tone, stay);
  }

  /// 지금 쓸 기준선(맨 위 라우트의 앵커 — 지금 라우트이고 TickerMode가 켜진 것 중 마지막)
  _AnchorEntry? _anchor() {
    for (final a in _anchors.reversed) {
      final ctx = a.context;
      if (!ctx.mounted) continue;
      final route = ModalRoute.of(ctx);
      if (route != null && !route.isCurrent) continue;
      if (!TickerMode.valuesOf(ctx).enabled) continue;
      return a;
    }
    return null;
  }
}

/// 토스트를 띄운다. URL·코드 같은 긴 값은 넣지 않는다.
void toast(String text, {ToastTone tone = ToastTone.info, Duration? duration}) =>
    ToastController.instance._show(text, tone, duration);

/// 떠 있는 토스트를 바로 걷는다(로그아웃 등 화면이 통째로 바뀔 때)
void dismissToast() => ToastController.instance.dismiss();

/// 화면이 정하는 토스트 기준선. bottom = 화면 아래 끝에서 토스트 아래 끝까지(fromTop이면 화면 위 끝에서 토스트 위 끝까지).
class ToastAnchor extends StatefulWidget {
  const ToastAnchor({super.key, required this.bottom, this.fromTop = false, required this.child});

  final double bottom;
  final bool fromTop;
  final Widget child;

  @override
  State<ToastAnchor> createState() => _ToastAnchorState();
}

class _ToastAnchorState extends State<ToastAnchor> {
  late final _AnchorEntry _e = _AnchorEntry(context, widget.bottom, widget.fromTop);

  @override
  void initState() {
    super.initState();
    ToastController.instance._anchors.add(_e);
  }

  @override
  void didUpdateWidget(ToastAnchor old) {
    super.didUpdateWidget(old);
    _e
      ..bottom = widget.bottom
      ..fromTop = widget.fromTop;
  }

  @override
  void dispose() {
    ToastController.instance._anchors.remove(_e);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 앱 builder가 한 번 둔다(라우터 위). 토스트는 이 Stack의 맨 위 층.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
        textDirection: TextDirection.ltr,
        children: [
          Positioned.fill(child: child),
          Positioned.fill(
            child: ValueListenableBuilder<_ToastData?>(
              valueListenable: ToastController.instance._current,
              builder: (context, data, _) => data == null ? const SizedBox.shrink() : _ToastLayer(key: ValueKey(data.id), data: data),
            ),
          ),
        ],
      );
}

class _ToastLayer extends StatefulWidget {
  const _ToastLayer({super.key, required this.data});
  final _ToastData data;

  @override
  State<_ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends State<_ToastLayer> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this);
  late final AnimationController _out = AnimationController(vsync: this, duration: Dur.fast);
  Timer? _stay;
  double _drag = 0;
  _AnchorEntry? _anchor;

  @override
  void initState() {
    super.initState();
    _anchor = ToastController.instance._anchor();
    _stay = Timer(widget.data.stay, _close);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.value == 0 && !_in.isAnimating) _in.springTo(1, Springs.enter, reduce: reduceMotion(context));
  }

  void _close() {
    _stay?.cancel();
    if (!mounted) return;
    _out.forward().whenComplete(() {
      if (mounted && ToastController.instance._current.value?.id == widget.data.id) {
        ToastController.instance._current.value = null;
      }
    });
  }

  @override
  void dispose() {
    _stay?.cancel();
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final a = _anchor;
    final fromTop = a?.fromTop ?? false;
    final edge = a?.bottom ?? (mq.padding.bottom + T.s4);
    final icon = switch (widget.data.tone) {
      ToastTone.success => TI.check,
      ToastTone.error => TI.error,
      ToastTone.info => TI.info,
    };
    final card = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s3),
      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(24), boxShadow: c.shadow2),
      child: Row(
        children: [
          TripinIcon(icon, size: 20, color: c.onInk),
          const SizedBox(width: T.s2),
          Expanded(
            child: Text(
              widget.data.text,
              style: t.body2Strong.copyWith(color: c.onInk),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    final dir = fromTop ? -1.0 : 1.0; // 기준선 바깥쪽(나오는 쪽)
    final moving = AnimatedBuilder(
      animation: Listenable.merge([_in, _out]),
      builder: (context, child) {
        final dy = (1 - _in.value) * 12 * dir + _drag;
        final o = (_in.value.clamp(0.0, 1.0)) * (1 - _out.value);
        return Opacity(opacity: o, child: Transform.translate(offset: Offset(0, dy), child: child));
      },
      child: GestureDetector(
        onVerticalDragUpdate: (d) => setState(() {
          final v = _drag + d.delta.dy;
          _drag = fromTop ? v.clamp(-80.0, 0.0) : v.clamp(0.0, 80.0);
        }),
        onVerticalDragEnd: (d) {
          final away = fromTop ? (_drag < -16 || d.velocity.pixelsPerSecond.dy < -300) : (_drag > 16 || d.velocity.pixelsPerSecond.dy > 300);
          if (away) {
            _close();
          } else {
            setState(() => _drag = 0);
          }
        },
        child: Semantics(liveRegion: true, container: true, child: card),
      ),
    );
    return Stack(
      children: [
        Positioned(
          left: 16,
          right: 16,
          top: fromTop ? edge : null,
          bottom: fromTop ? null : edge,
          child: moving,
        ),
      ],
    );
  }
}
