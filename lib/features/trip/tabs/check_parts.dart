// T4c 준비물 탭 부품(W4): 요약 카드 88(SM19 진행 루트·도장) · 준비물 행(64/56, 왼쪽 밀기 G7) · '+ 항목 추가' 52 · 스켈레톤.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../../data/models/models.dart';
import '../../../platform/haptics.dart';
import '../../../ui/graphics/count_roll.dart';
import '../../../ui/graphics/passport_stamp.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/avatar.dart';
import '../../../ui/widgets/field.dart' show AppEditableText;
import '../../../ui/widgets/icon_btn.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/progress_route.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../util/clock.dart';
import '../../../util/format.dart';
import 'common_parts.dart';

const double kCheckRowShared = 64, kCheckRowPersonal = 56, kCheckAddH = 52, kCheckSummaryH = 88;

// ---------------------------------------------------------------------------
// 요약 카드 88
// ---------------------------------------------------------------------------

/// 요약 카드 88 고정(raised, 반경 20, 옆 20): '5 / 11 챙겼어요'(숫자 title2 tabular CountRoll + caption) + ProgressRoute /
/// 오른쪽 64 자리 = 100%면 PassportStamp('준비 완료', 64). 0개면 caption '같이 챙길 것을 적어 보세요'.
/// 도장: 내 체크로 100%가 됨(selfAt 5초 안) = 막대가 다 찬 뒤 쾅(heavy + 80ms success) · 친구 체크(폴링) = 150ms 페이드로 조용히 ·
/// 첫 진입(play)이고 이미 다 챙김 = 막대 뒤 쾅(햅틱 없음 — 연출).
class CheckSummary extends StatefulWidget {
  const CheckSummary({super.key, required this.done, required this.total, required this.startDate, required this.play, required this.selfAt});

  final int done;
  final int total;
  final String? startDate;

  /// 첫 진입 연출(막대 0부터, 숫자 굴림)
  final bool play;

  /// 마지막으로 내 손으로 체크를 바꾼 때
  final DateTime selfAt;

  @override
  State<CheckSummary> createState() => _CheckSummaryState();
}

enum _StampWay { none, slam, fade, still }

class _CheckSummaryState extends State<CheckSummary> with SingleTickerProviderStateMixin {
  // 컨트롤러는 initState에서 만든다(late 초기화가 dispose에서 처음 불리면 조상 조회 오류)
  late final AnimationController _fade;
  _StampWay _way = _StampWay.none;
  int _stampSeq = 0;

  bool get _complete => widget.total > 0 && widget.done == widget.total;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(vsync: this, duration: Dur.fast, value: 1);
    if (_complete) _way = widget.play ? _StampWay.slam : _StampWay.still;
  }

  @override
  void didUpdateWidget(CheckSummary old) {
    super.didUpdateWidget(old);
    final was = old.total > 0 && old.done == old.total;
    if (_complete && !was) {
      final self = AppClock.within(widget.selfAt, const Duration(seconds: 5));
      if (reduceMotion(context)) {
        _way = _StampWay.still;
        if (self) _haptics();
      } else if (self) {
        _way = _StampWay.slam;
      } else {
        _way = _StampWay.fade;
        _fade.forward(from: 0);
      }
      _stampSeq++;
    } else if (!_complete && was) {
      _way = _StampWay.none;
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _haptics() {
    Haptics.heavy();
    Timer(const Duration(milliseconds: 80), Haptics.success);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final total = widget.total, done = widget.done;
    final num = TripinText.tabular(t.title2.copyWith(color: c.text1));
    final firstSlam = !widget.play || _stampSeq > 0 ? false : true;
    Widget body;
    if (total == 0) {
      body = Center(child: Text('같이 챙길 것을 적어 보세요', style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center));
    } else {
      body = Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  label: '$total개 중 $done개 ${_complete ? '다 챙겼어요' : '챙겼어요'}',
                  excludeSemantics: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      CountRoll(value: done, style: num),
                      Text(' / $total', style: num),
                      const SizedBox(width: T.s2),
                      Flexible(child: Text(_complete ? '다 챙겼어요' : '챙겼어요', style: t.caption.copyWith(color: c.text2), maxLines: 1)),
                    ],
                  ),
                ),
                const SizedBox(height: T.s1),
                ProgressRoute(
                  value: done / total,
                  fromZero: widget.play,
                  label: '준비물 진행',
                  valueText: '$total개 중 $done개',
                ),
              ],
            ),
          ),
          const SizedBox(width: T.s3),
          SizedBox.square(
            dimension: 64,
            child: switch (_way) {
              _StampWay.none => const SizedBox.shrink(),
              _StampWay.still => _stamp(play: false),
              _StampWay.fade => FadeTransition(opacity: _fade, child: _stamp(play: false)),
              // 내 체크로 끝남: 막대가 다 찬 뒤(450ms) 쾅 · 첫 진입: 막대 뒤 쾅(햅틱 없음)
              _StampWay.slam => _stamp(
                  key: ValueKey('slam-$_stampSeq'),
                  play: true,
                  delay: Dur.slow,
                  onStamp: firstSlam ? null : _haptics,
                ),
            },
          ),
        ],
      );
    }
    return Semantics(
      container: true,
      label: '준비물 진행',
      child: Container(
        constraints: const BoxConstraints(minHeight: kCheckSummaryH),
        padding: const EdgeInsets.fromLTRB(T.s5, T.s3, T.s3, T.s3),
        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(T.rXl), boxShadow: c.shadow1, border: c.outline),
        child: body,
      ),
    );
  }

  Widget _stamp({Key? key, required bool play, Duration delay = Duration.zero, VoidCallback? onStamp}) => PassportStamp(
        key: key,
        text: '준비 완료',
        date: checkStampDate(widget.startDate),
        mark: StampMark.check,
        size: 64,
        play: play,
        delay: delay,
        seed: 11,
        decorative: true,
        onStamp: onStamp,
      );
}

// ---------------------------------------------------------------------------
// 체크 원 28 · 제목 줄 긋기 (SM19)
// ---------------------------------------------------------------------------

/// 체크 원 28 + 제목 줄 긋기의 진행. checked가 true가 되면 원 ink(0~150) → 체크 선(150~300) → 줄 긋기(300~450),
/// false가 되면 150ms에 사라짐. 움직임 줄이기면 바로.
class CheckProgress {
  const CheckProgress(this.fill, this.mark, this.strike);
  final double fill, mark, strike;
}

class CheckVisual extends StatefulWidget {
  const CheckVisual({super.key, required this.checked, required this.builder});
  final bool checked;
  final Widget Function(BuildContext context, CheckProgress p) builder;

  @override
  State<CheckVisual> createState() => _CheckVisualState();
}

class _CheckVisualState extends State<CheckVisual> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450), value: widget.checked ? 1 : 0);
  bool _off = false;

  @override
  void didUpdateWidget(CheckVisual old) {
    super.didUpdateWidget(old);
    if (widget.checked == old.checked) return;
    if (reduceMotion(context)) {
      _off = false;
      _c.value = widget.checked ? 1 : 0;
      return;
    }
    if (widget.checked) {
      _off = false;
      unawaited(_c.forward(from: 0));
    } else {
      // 체크·줄 긋기가 150ms에 사라짐(투명도로 — 원 채움은 함께 빠짐)
      _off = true;
      unawaited(_c.animateBack(0, duration: Dur.fast, curve: Curves.linear));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final v = _c.value;
          if (_off) return widget.builder(context, CheckProgress(v, v, v));
          double seg(double a, double b) => ((v * 450 - a) / (b - a)).clamp(0.0, 1.0);
          return widget.builder(
            context,
            CheckProgress(Ease.out.transform(seg(0, 150)), Ease.inOut.transform(seg(150, 300)), Ease.inOut.transform(seg(300, 450))),
          );
        },
      );
}

/// 체크 원 28(lineStrong 테두리 2; 챙김 = ink 채움 + 흰 체크 선)
class CheckCircle28 extends StatelessWidget {
  const CheckCircle28({super.key, required this.p});
  final CheckProgress p;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return SizedBox.square(dimension: 28, child: CustomPaint(painter: _CirclePainter(p, c.lineStrong, c.ink, c.onInk)));
  }
}

class _CirclePainter extends CustomPainter {
  _CirclePainter(this.p, this.ring, this.fill, this.mark);
  final CheckProgress p;
  final Color ring, fill, mark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(center, r - 1, Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    if (p.fill > 0) {
      canvas.drawCircle(center, r * (0.6 + 0.4 * p.fill), Paint()..color = fill.withValues(alpha: fill.a * p.fill));
    }
    if (p.mark > 0) {
      final path = Path()
        ..moveTo(size.width * 0.29, size.height * 0.52)
        ..lineTo(size.width * 0.44, size.height * 0.67)
        ..lineTo(size.width * 0.72, size.height * 0.37);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * p.mark),
        Paint()
          ..color = mark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_CirclePainter old) => old.p.fill != p.fill || old.p.mark != p.mark || old.ring != ring || old.fill != fill;
}

/// 제목 + 왼쪽 → 오른쪽으로 그려지는 줄 긋기(글자 폭만큼)
class StrikeText extends StatelessWidget {
  const StrikeText(this.text, {super.key, required this.style, required this.strike, required this.color});
  final String text;
  final TextStyle style;
  final double strike;
  final Color color;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (strike > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _StrikePainter(strike, color)),
              ),
            ),
        ],
      );
}

class _StrikePainter extends CustomPainter {
  _StrikePainter(this.p, this.color);
  final double p;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * 0.54;
    canvas.drawLine(Offset(0, y), Offset(size.width * p, y), Paint()
      ..color = color
      ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_StrikePainter old) => old.p != p || old.color != color;
}

// ---------------------------------------------------------------------------
// 준비물 행
// ---------------------------------------------------------------------------

/// 준비물 행(함께 챙길 것 64 · 내 준비물 56 고정): 체크 원 28 → 12 → 제목 body1(챙김이면 줄 긋기) + caption 챙긴 사람(함께만, 아직이면 빈 자리)
/// → 담당 칩(함께 + 멤버 2명 이상: Avatar 24 + 이름, 없으면 점선 '담당') → ⋯.
/// 손: 누름 = 체크(light) / 다시 누름 = 취소(selection) · 꾹 = R8(medium) · ⋯ = R8 · 담당 칩 = R7 ·
/// 왼쪽으로 밀기(여백 안쪽에서 시작) = [이름 바꾸기][삭제](문턱 40% selection) · 끝까지(70%) = 바로 삭제.
class CheckRow extends StatefulWidget {
  const CheckRow({
    super.key,
    required this.item,
    required this.me,
    required this.canAssign,
    required this.members,
    required this.onToggle,
    required this.onMenu,
    required this.onAssignee,
    required this.onRename,
    required this.onDelete,
    this.flash = 0,
  });

  final ChecklistItem item;
  final User me;
  final bool canAssign;
  final List<Member> members;
  final VoidCallback onToggle;
  final VoidCallback onMenu;
  final VoidCallback onAssignee;
  final VoidCallback onRename;

  /// swiped = 끝까지 밀어 지움(행은 Slidable이 이미 접음)
  final void Function({required bool swiped}) onDelete;
  final int flash;

  @override
  State<CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<CheckRow> with TickerProviderStateMixin {
  late final SlidableController _slide = SlidableController(this);
  late final AnimationController _chipPop;
  bool _past = false;
  int _gen = 0;

  bool get _shared => widget.item.scope == 'shared';

  @override
  void initState() {
    super.initState();
    _chipPop = AnimationController(vsync: this, value: 1, upperBound: 2);
    _slide.animation.addListener(_onSlide);
  }

  @override
  void didUpdateWidget(CheckRow old) {
    super.didUpdateWidget(old);
    if (old.item.assigneeId != widget.item.assigneeId && widget.item.assigneeId != null && !reduceMotion(context)) {
      _chipPop.value = 0.6;
      _chipPop.springTo(1, Springs.pop);
    }
  }

  void _onSlide() {
    final v = _slide.ratio.abs();
    if (!_past && v >= 0.4) {
      _past = true;
      Haptics.selection();
    } else if (_past && v < 0.4) {
      _past = false;
    }
  }

  @override
  void dispose() {
    _slide.animation.removeListener(_onSlide);
    _slide.dispose();
    _chipPop.dispose();
    super.dispose();
  }

  /// 실패로 되살아난 행(밀어 지운 Slidable 상태를 새로)
  void revive() => setState(() => _gen++);

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final item = widget.item;
    final h = _shared ? kCheckRowShared : kCheckRowPersonal;
    final mineDone = item.doneByName != null && item.doneByName == widget.me.nickname;
    final by = _shared && item.done ? doneByText(item.doneByName, mineDone) : '';

    Widget? chip;
    if (_shared && widget.canAssign) {
      final name = item.assigneeId == null
          ? null
          : (item.assigneeName ?? () {
              for (final m in widget.members) {
                if (m.id == item.assigneeId) return m.nickname;
              }
              return null;
            }());
      final isMe = item.assigneeId == widget.me.id;
      final shown = name == null ? null : (isMe ? '나' : name);
      chip = Semantics(
        button: true,
        label: shown == null ? '담당 정하기' : '담당: $shown',
        excludeSemantics: true,
        child: Pressable(
          onTap: widget.onAssignee,
          child: SizedBox(
            height: T.tap,
            child: Center(
              child: AnimatedBuilder(
                animation: _chipPop,
                builder: (context, child) => Transform.scale(scale: _chipPop.value, child: child),
                child: shown == null
                    ? CustomPaint(
                        painter: _DashedPill(c.lineStrong),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          child: Text('담당', style: t.caption.copyWith(color: c.text2)),
                        ),
                      )
                    : Container(
                        height: 32,
                        padding: const EdgeInsets.only(left: 4, right: 10),
                        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Avatar(name!, size: 24),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 64),
                              child: Text(shown, style: t.caption.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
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

    final content = CheckVisual(
      checked: item.done,
      builder: (context, p) => Pressable(
        onTap: widget.onToggle,
        onLongPress: () {
          Haptics.medium();
          widget.onMenu();
        },
        scale: 0.98,
        button: false,
        child: Semantics(
          checked: item.done,
          label: [item.title, if (by.isNotEmpty) by].join(', '),
          customSemanticsActions: {
            const CustomSemanticsAction(label: '이름 바꾸기'): widget.onRename,
            const CustomSemanticsAction(label: '삭제'): () => widget.onDelete(swiped: false),
          },
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h),
            child: Row(
              children: [
                CheckCircle28(p: p),
                const SizedBox(width: T.s3),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StrikeText(
                        item.title,
                        style: t.body1.copyWith(color: item.done ? c.text2 : c.text1),
                        strike: p.strike,
                        color: c.text2,
                      ),
                      if (_shared) Text(by, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final row = ColoredBox(
      color: c.bg,
      child: Row(
        children: [
          Expanded(child: content),
          ?chip,
          TIconButton(TI.more, label: '항목 메뉴', color: c.text2, onPressed: widget.onMenu),
        ],
      ),
    );

    return FlashBox(
      seq: widget.flash,
      child: Padding(
        // Slidable은 여백 안쪽 내용에만(행 밀기 시작 x ≥ kBackEdge — 가장자리 뒤로 가기와 겹치지 않음)
        padding: const EdgeInsets.only(left: T.gutter, right: T.s2),
        child: Slidable(
          key: ValueKey('slide-${item.id}-$_gen'),
          controller: _slide,
          endActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: 0.46,
            openThreshold: 0.4,
            dismissible: DismissiblePane(
              dismissThreshold: 0.7,
              resizeDuration: Dur.fast,
              dismissalDuration: Dur.fast,
              onDismissed: () => widget.onDelete(swiped: true),
            ),
            children: [
              _SwipeAction(label: '이름 바꾸기', bg: c.surface, fg: c.text1, onTap: widget.onRename),
              _SwipeAction(label: '삭제', bg: c.danger, fg: c.onAccent, onTap: () => widget.onDelete(swiped: false)),
            ],
          ),
          child: row,
        ),
      ),
    );
  }
}

class _SwipeAction extends StatelessWidget {
  const _SwipeAction({required this.label, required this.bg, required this.fg, required this.onTap});
  final String label;
  final Color bg, fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Slidable.of(context)?.close();
          onTap();
        },
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: ColoredBox(
            color: bg,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(label, style: t.captionStrong.copyWith(color: fg), textAlign: TextAlign.center, maxLines: 2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedPill extends CustomPainter {
  _DashedPill(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)).deflate(0.75);
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) => old.color != color;
}

// ---------------------------------------------------------------------------
// '+ 항목 추가' 52
// ---------------------------------------------------------------------------

/// '+ 항목 추가' 줄 52 와 같은 자리 입력칸 52(키보드). 저장(서버 — 함께 챙길 것은 일행에게 보임)은 사용자가 끝냈다고 알린 때만:
/// [완료] = 저장하고 비운 채 열어 둠(이어 적기) · 값이 있는 채 바깥 '누름' = 저장하고 닫음 · 빈 값 = 닫음.
/// 그 밖에 포커스를 잃으면(라우트 바뀜·탭 바뀜·시스템이 키보드를 닫음 등) 저장하지 않는다 — 덜 쓴 글은 칸에 남겨 두고(열린 채, 키보드만
/// 내려감) 다시 누르면 이어 쓴다. 빈 칸이면 닫는다. 바깥에서 시작한 끌기(목록 스크롤)는 누름이 아니라 포커스도 그대로다(platform/keyboard.dart).
/// 저장은 selection. 실패하면 입력을 되살리고(닫혔으면 다시 열어) 토스트 + error(부른 쪽).
class CheckAdder extends StatefulWidget {
  const CheckAdder({super.key, required this.label, required this.onSubmit, this.onEditingChanged});

  /// 입력칸 이름('함께 챙길 것 추가' · '내 준비물 추가')
  final String label;

  /// 저장 — 실패하면 false
  final Future<bool> Function(String title) onSubmit;

  /// 입력 중(열려 있고 포커스가 있음 — 키보드가 올라옴)이 바뀜. 부른 쪽이 칸을 키보드 위에 두고 본문 끝 여백을 키보드만큼 늘린다.
  final ValueChanged<bool>? onEditingChanged;

  @override
  State<CheckAdder> createState() => CheckAdderState();
}

class CheckAdderState extends State<CheckAdder> {
  final TextEditingController _ctl = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _open = false;
  bool _editing = false;

  bool get isOpen => _open;

  /// 열려 있고 포커스가 있음(키보드가 올라옴)
  bool get isEditing => _editing;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _ctl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _ctl.dispose();
    super.dispose();
  }

  void _setEditing(bool on) {
    if (_editing == on) return;
    _editing = on;
    widget.onEditingChanged?.call(on);
  }

  /// 입력칸을 연다(알약 + 도 이것을 부른다). 남겨 둔 글이 있으면 그대로 이어 쓴다.
  void open() {
    if (!_open) setState(() => _open = true);
    _focus.requestFocus();
  }

  void _close() {
    if (!_open) return;
    setState(() => _open = false);
    _setEditing(false);
  }

  void _onFocus() {
    if (!_open) return;
    if (_focus.hasFocus) {
      _setEditing(true);
      return;
    }
    // 바깥 누름·[완료]가 아닌 포커스 잃음: 저장하지 않는다. 빈 칸이면 닫고, 글이 있으면 칸에 남겨 둔다(키보드만 내려감).
    _setEditing(false);
    if (_ctl.text.trim().isEmpty) _close();
  }

  /// 바깥 누름(끌기 제외): 값이 있으면 저장하고 닫고, 비었으면 닫음
  void _tappedOutside() {
    final v = _ctl.text.trim();
    _ctl.clear();
    _close();
    _focus.unfocus();
    if (v.isNotEmpty) unawaited(_save(v, keepOpen: false));
  }

  Future<void> _save(String v, {required bool keepOpen}) async {
    Haptics.selection();
    final ok = await widget.onSubmit(v);
    if (ok || !mounted) return;
    // 실패: 입력을 되살림(닫혔으면 다시 열어)
    if (_ctl.text.isEmpty) _ctl.text = v;
    if (!keepOpen) open();
  }

  /// 키보드 [완료](포커스는 지킴 — AppEditableText keepFocusOnSubmit): 값이 있으면 저장하고 비운 채 열어 둠, 비었으면 닫음
  void _done() {
    final v = _ctl.text.trim();
    if (v.isEmpty) {
      _focus.unfocus();
      _close();
      return;
    }
    _ctl.clear();
    unawaited(_save(v, keepOpen: true));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    if (!_open) {
      return Pressable(
        onTap: open,
        scale: 0.98,
        semanticsLabel: widget.label,
        child: SizedBox(
          height: kCheckAddH,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Row(
              children: [
                SizedBox(width: 28, child: Center(child: TripinIcon(TI.plus, size: 20, color: c.text3))),
                const SizedBox(width: T.s3),
                Text('항목 추가', style: t.body2.copyWith(color: c.text2)),
              ],
            ),
          ),
        ),
      );
    }
    // 칸 전체(글자 수 포함)가 입력 안 — 칸 안을 눌러서는 닫히지 않음
    return TextFieldTapRegion(
      child: SizedBox(
        height: kCheckAddH,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: 4),
          child: Semantics(
            label: widget.label,
            textField: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: T.s3),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(T.rMd),
                border: Border.all(color: c.ink, width: 1.5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        if (_ctl.text.isEmpty)
                          IgnorePointer(child: ExcludeSemantics(child: Text('예) 우산', style: t.body1.copyWith(color: c.text3)))),
                        // 바깥 누름(끌기 제외) = 저장하고 닫음. [완료]는 포커스를 지키고 이어 적기
                        AppEditableText(
                          controller: _ctl,
                          focusNode: _focus,
                          max: 60,
                          keepFocusOnSubmit: true,
                          onSubmitted: (_) => _done(),
                          onTapOutside: _tappedOutside,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: T.s2),
                  ExcludeSemantics(
                    child: Text('${_ctl.text.length}/60', style: TripinText.tabular(t.micro.copyWith(color: c.text3))),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 스켈레톤
// ---------------------------------------------------------------------------

/// 실제 모양 스켈레톤: 요약 88 + 섹션 머리 44 + 행 64 × 5
class CheckSkeleton extends StatelessWidget {
  const CheckSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return SkeletonScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: T.s4),
          const Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: SkBox(h: 88, r: T.rXl)),
          const SizedBox(height: T.s4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: SizedBox(height: 44, child: Align(alignment: Alignment.centerLeft, child: SkLine(t.body1, widthFactor: 0.42))),
          ),
          for (var i = 0; i < 5; i++)
            SizedBox(
              height: kCheckRowShared,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                child: Row(
                  children: [
                    const SkBox(w: 28, h: 28, r: T.rFull),
                    const SizedBox(width: T.s3),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkLine(t.body1, widthFactor: i.isOdd ? 0.46 : 0.62),
                          const SizedBox(height: 4),
                          SkLine(t.caption, widthFactor: 0.28),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
