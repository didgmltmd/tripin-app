// T4c 준비물 탭(명세 §7 T4c, W4 — 웹 screens/trip/check-tab.tsx 문구·규칙 그대로).
// 틀(T4)의 CustomScrollView 안에 들어가는 Sliver를 돌려준다. 서명은 바꾸지 않는다: const CheckTab({super.key, required this.ctx})
// 요약 88(SM19) → '함께 챙길 것'(행 64 + 담당 칩 + ⋯) → '+ 항목 추가' 52 → '내 준비물'(행 56) → '+ 항목 추가' → 준비 중 '자동 준비물 목록'.
// - 체크·추가·담당·이름·삭제는 actions만(낙관적·되돌림). 실패는 토스트 + error.
// - 체크해도 행 높이·아래 행 y가 같다(챙긴 사람 줄은 비어 있어도 자리를 둠). 진행 막대는 같은 부품이라 이전 값에서 이어 참.
// - 폴링으로 바뀐 행만 제자리에서 번쩍, 새 행은 펼쳐진 뒤 번쩍(250ms), 빠진 행은 150ms 접힘. 입력 중이면 폴링 회차 건너뜀(폴러가 봄).
// - 할 일 포커스(mine·unassigned): 그 행들로 스크롤 + 번쩍 한 번(seq마다). 알약 +(준비물 추가): '함께 챙길 것' 끝 줄로 스크롤 → 입력칸.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/haptics.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../util/clock.dart';
import '../../../util/todo.dart' show canAssign;
import '../../../ui/widgets/toast.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../trip_sheets_w4.dart';
import '../trip_tab_ctx.dart';
import 'check_parts.dart';
import 'common_parts.dart';

/// 섹션 문구(웹 check-tab SECTION)
const _kShared = (title: '함께 챙길 것', note: '모두에게 보여요', add: '함께 챙길 것 추가');
const _kSharedSolo = (title: '함께 챙길 것', note: '친구를 초대하면 나눠 맡을 수 있어요', add: '함께 챙길 것 추가');
const _kPersonal = (title: '내 준비물', note: '나만 보여요', add: '내 준비물 추가');

class CheckTab extends ConsumerWidget {
  const CheckTab({super.key, required this.ctx});
  final TripTabCtx ctx;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _CheckSliver(ctx: ctx);
}

class _CheckSliver extends ConsumerStatefulWidget {
  const _CheckSliver({required this.ctx});
  final TripTabCtx ctx;

  @override
  ConsumerState<_CheckSliver> createState() => _CheckSliverState();
}

/// 준비물 탭 맨 끝 버튼
const kAutoChecklistLabel = '일정에 맞춰 준비물 채우기';

class _CheckSliverState extends ConsumerState<_CheckSliver> with WidgetsBindingObserver {
  TripTabCtx get ctx => widget.ctx;

  /// 준비물 자동 채우기를 기다리는 중
  bool _autoFilling = false;

  /// 목적지·날짜·동행 조건 규칙으로 준비물을 더 넣는다(더하기만 — 지운 자동 항목은 다시 넣지 않음)
  Future<void> _autoFill() async {
    if (_autoFilling) return;
    setState(() => _autoFilling = true);
    var added = 0;
    final ok = await runAction(context, () async => added = await ref.read(actionsProvider).autoChecklist(ctx.tripId));
    if (!mounted) return;
    setState(() => _autoFilling = false);
    if (ok) toast(added > 0 ? '준비물 $added개를 더 넣었어요' : '더 넣을 준비물이 없어요', tone: added > 0 ? ToastTone.success : ToastTone.info);
  }

  DateTime _selfAt = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<int, DateTime> _selfItem = {};
  bool _decided = false;
  bool _play = false;
  bool _skeletonShown = false;

  // 들고 남
  List<ChecklistItem>? _prev;
  final Map<int, ({ChecklistItem item, int? anchor})> _ghost = {};
  final Set<int> _fresh = {};
  final Set<int> _swiped = {};
  final Map<int, int> _gen = {};
  final Map<int, String> _sig = {};
  final Map<int, int> _flash = {};
  final Map<int, GlobalKey> _rowKeys = {};

  final GlobalKey<CheckAdderState> _sharedAdder = GlobalKey();
  final GlobalKey<CheckAdderState> _personalAdder = GlobalKey();
  bool _editing = false;
  int? _handledFocus;

  @override
  void initState() {
    super.initState();
    ctx.addItemRequests.addListener(_onAddRequest);
    WidgetsBinding.instance.addObserver(this);
  }

  /// 키보드가 오르내리면(틀이 본문을 줄여도 이 위젯의 MediaQuery는 그대로일 수 있음) 열린 입력칸을 키보드 위 16에
  @override
  void didChangeMetrics() {
    if (!_editing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keepAdderVisible();
    });
  }

  @override
  void didUpdateWidget(_CheckSliver old) {
    super.didUpdateWidget(old);
    if (old.ctx.addItemRequests != ctx.addItemRequests) {
      old.ctx.addItemRequests.removeListener(_onAddRequest);
      ctx.addItemRequests.addListener(_onAddRequest);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ctx.addItemRequests.removeListener(_onAddRequest);
    super.dispose();
  }

  // ---------- 손 ----------

  /// 알약 +(준비물 추가): '함께 챙길 것' 끝 줄로 먼저 스크롤 → 그 자리가 입력칸
  void _onAddRequest() {
    final adderCtx = _sharedAdder.currentContext;
    if (adderCtx == null) return;
    unawaited(Scrollable.ensureVisible(adderCtx, alignment: 0.6, duration: reduceMotion(context) ? Duration.zero : Dur.base, curve: Ease.out)
        .whenComplete(() => _sharedAdder.currentState?.open()));
  }

  void _toggle(ChecklistItem item) {
    final now = AppClock.now();
    _selfAt = now;
    _selfItem[item.id] = now;
    item.done ? Haptics.selection() : Haptics.light();
    final actions = ref.read(actionsProvider);
    unawaited(actions.toggleCheck(ctx.tripId, item).then<void>((_) {}, onError: reportActionError));
    setState(() {});
  }

  void _delete(ChecklistItem item, {required bool swiped}) {
    if (swiped) _swiped.add(item.id);
    _selfItem[item.id] = AppClock.now();
    unawaited(deleteCheckItem(ProviderScope.containerOf(context, listen: false), ctx.tripId, item.id));
  }

  Future<bool> _add(String title, String scope) async {
    try {
      final id = await ref.read(actionsProvider).addCheckItem(ctx.tripId, title, scope);
      _selfItem[id] = AppClock.now();
      return true;
    } on Object catch (e) {
      reportActionError(e);
      return false;
    }
  }

  // ---------- 들고 남 · 번쩍 ----------

  void _syncPresence(List<ChecklistItem> items) {
    final prev = _prev;
    final now = {for (final i in items) i.id};
    if (prev != null) {
      final before = {for (final p in prev) p.id};
      int? anchor;
      for (final p in prev) {
        if (now.contains(p.id)) {
          anchor = p.id;
          continue;
        }
        if (_ghost.containsKey(p.id)) continue;
        _ghost[p.id] = (item: p, anchor: anchor);
        final instant = _swiped.contains(p.id) || !ctx.active || reduceMotion(context);
        final id = p.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Timer(instant ? Duration.zero : Dur.fast, () {
            if (!mounted || !_ghost.containsKey(id)) return;
            setState(() {
              _ghost.remove(id);
              _swiped.remove(id);
            });
          });
        });
      }
      for (final i in items) {
        if (!before.contains(i.id)) {
          if (_ghost.remove(i.id) != null || _swiped.remove(i.id)) {
            // 실패로 되살아남: 밀어 지운 Slidable 상태를 새로
            _gen[i.id] = (_gen[i.id] ?? 0) + 1;
          } else if (ctx.active) {
            _fresh.add(i.id);
          }
        }
      }
    }
    _prev = items;
    // 폴링으로 바뀐 행만 번쩍(내 손으로 바꾼 직후 5초는 제외)
    for (final i in items) {
      final sig = '${i.title}|${i.done}|${i.doneByName}|${i.assigneeId}|${i.assigneeName}';
      final old = _sig[i.id];
      _sig[i.id] = sig;
      if (old == null || old == sig) continue;
      final self = _selfItem[i.id];
      if (AppClock.within(self, const Duration(seconds: 5))) continue;
      _flash[i.id] = (_flash[i.id] ?? 0) + 1;
    }
  }

  /// 할 일 칩·?focus(mine·unassigned): 그 행들로 스크롤 + 번쩍(seq마다 한 번, 데이터가 있고 탭이 보일 때)
  void _maybeFocus(TripDetail d) {
    final f = ctx.focus;
    if (f == null || !ctx.active || _handledFocus == f.seq) return;
    if (f.target != TodoId.mine && f.target != TodoId.unassigned) return;
    _handledFocus = f.seq;
    final hit = [
      for (final i in d.checklist)
        if (i.scope == 'shared' && !i.done && (f.target == TodoId.mine ? i.assigneeId == ctx.me.id : i.assigneeId == null)) i.id,
    ];
    if (hit.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final first = _rowKeys[hit.first]?.currentContext;
      if (first != null) {
        unawaited(Scrollable.ensureVisible(first, alignment: 0.5, duration: reduceMotion(context) ? Duration.zero : Dur.base, curve: Ease.out));
      }
      setState(() {
        for (final id in hit) {
          _flash[id] = (_flash[id] ?? 0) + 1;
        }
      });
    });
  }

  /// 입력칸이 열려 있으면 키보드 위 16에 오게(ensureVisible 대신 직접 — 위 바·키보드를 둘 다 본다)
  void _keepAdderVisible() {
    final key = _sharedAdder.currentState?.isEditing == true ? _sharedAdder : (_personalAdder.currentState?.isEditing == true ? _personalAdder : null);
    final adder = key?.currentContext;
    if (adder == null) return;
    final rect = globalRectOf(adder);
    final scroll = Scrollable.maybeOf(adder);
    final port = globalRectOf(scroll?.context);
    final pos = scroll?.position;
    if (rect == null || port == null || pos == null) return;
    final view = MediaQueryData.fromView(View.of(context));
    final limit = math.min(port.bottom, view.size.height - view.viewInsets.bottom) - T.s4;
    if (rect.bottom <= limit) return;
    pos.jumpTo((pos.pixels + rect.bottom - limit).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(cachedProvider(ResKey.trip(ctx.tripId))).data as TripDetail?;
    if (d == null) {
      return SliverToBoxAdapter(
        child: DelayedSkeleton(
          loading: true,
          skeleton: const CheckSkeleton(),
          onSkeletonShown: () => _skeletonShown = true,
          child: const SizedBox.shrink(),
        ),
      );
    }
    if (!_decided) {
      _decided = true;
      _play = ctx.firstPlay && !_skeletonShown && !reduceMotion(context);
    }
    final items = d.checklist;
    _syncPresence(items);
    _maybeFocus(d);
    if (_editing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _keepAdderVisible();
      });
    }

    final done = items.where((i) => i.done).length;
    final assign = canAssign(d);
    final shared = assign ? _kShared : _kSharedSolo;
    final me = ctx.me;

    List<Widget> rowsFor(String scope) {
      final live = [for (final i in items) if (i.scope == scope) i];
      final out = <Widget>[];
      void ghostsAfter(int? anchor) {
        _ghost.forEach((id, g) {
          if (g.item.scope == scope && g.anchor == anchor) out.add(_row(g.item, me, d.members, assign, leaving: true));
        });
      }

      ghostsAfter(null);
      for (final i in live) {
        out.add(_row(i, me, d.members, assign));
        ghostsAfter(i.id);
      }
      return out;
    }

    final kb = MediaQuery.viewInsetsOf(context).bottom;
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: T.s4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: CheckSummary(done: done, total: items.length, startDate: d.trip.startDate, play: _play, selfAt: _selfAt),
          ),
          const SizedBox(height: T.s4),
          SectionHeader(shared.title, note: shared.note),
          ...rowsFor('shared'),
          CheckAdder(
            key: _sharedAdder,
            label: shared.add,
            onSubmit: (v) => _add(v, 'shared'),
            onEditingChanged: (on) => setState(() => _editing = on),
          ),
          const SizedBox(height: T.s4),
          SectionHeader(_kPersonal.title, note: _kPersonal.note),
          ...rowsFor('personal'),
          CheckAdder(
            key: _personalAdder,
            label: _kPersonal.add,
            onSubmit: (v) => _add(v, 'personal'),
            onEditingChanged: (on) => setState(() => _editing = on),
          ),
          const SizedBox(height: T.s4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: TButton(
              kAutoChecklistLabel,
              size: TButtonSize.m,
              tone: TButtonTone.secondary,
              icon: TI.listChecks,
              full: true,
              loading: _autoFilling,
              onPressed: _autoFill,
            ),
          ),
          // 입력칸이 열려 있으면 본문 끝 여백 = 키보드 + 16
          if (_editing) SizedBox(height: kb + T.s4),
        ],
      ),
    );
  }

  Widget _row(ChecklistItem item, User me, List<Member> members, bool assign, {bool leaving = false}) {
    final gen = _gen[item.id] ?? 0;
    return RowPresence(
      key: ValueKey('check-${item.id}-$gen'),
      grow: _fresh.contains(item.id),
      leaving: leaving,
      onGrown: () {
        if (!mounted) return;
        _fresh.remove(item.id);
        setState(() => _flash[item.id] = (_flash[item.id] ?? 0) + 1);
      },
      child: KeyedSubtree(
        key: _rowKeys.putIfAbsent(item.id, GlobalKey.new),
        child: CheckRow(
          item: item,
          me: me,
          canAssign: assign,
          members: members,
          flash: _flash[item.id] ?? 0,
          onToggle: () => _toggle(item),
          onMenu: () => unawaited(showItemMenu(context, ctx.tripId, item)),
          onAssignee: () => unawaited(showAssignee(context, ctx.tripId, item)),
          onRename: () => unawaited(promptItemName(context, ctx.tripId, item)),
          onDelete: ({required bool swiped}) => _delete(item, swiped: swiped),
        ),
      ),
    );
  }
}
