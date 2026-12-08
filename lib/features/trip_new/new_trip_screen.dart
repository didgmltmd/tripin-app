// F1 새 여행 4단계(명세 §7 F1 · §5.7 · SM13, 웹 screens/trip-new/index.tsx). 탭바 없음 · PillGrowRoute(루트 Navigator).
// 배치(390×844): 47 위 줄 56(단계 0 ×, 1~3 ← · 오른쪽 '1/4' caption tabular) → 103 루트 진행 60 → 163 만드는 중인 티켓 110
//   → 297 단계 제목 title1(아래 16) → 345 단계 본문(스크롤) → 730 CtaBar([다음] / [여행 만들기] L primary, 키보드 위).
// - 키보드가 없을 때 진행·티켓·제목은 고정, 본문만 스크롤. 키보드가 올라와 있는 동안은 진행·티켓·제목이 본문과 한 스크롤로
//   (SliverPersistentHeader pinned: !keyboardUp). 키보드가 내려가면 250ms Ease.out으로 맨 위로 돌아가 다시 고정.
// - 다음: 내용이 오른쪽 24에서 들어옴(Springs.enter) + 루트 진행(700ms)·비행기(450ms). 이전(← · 가장자리 · 뒤로): 왼쪽 24에서.
//   햅틱 없음(단계 이동). 움직임 줄이기: 단계 바꿈 150ms 페이드.
// - 닫기(단계 0 × · 가장자리 · 뒤로): 무엇이든 입력했으면 확인 시트 quit-new → [그만두기]면 연 사각으로 접힘. addSaveId로 열었고
//   단계 0에서 닫으면 onCancelAtFirst(P5를 다시 엶).
// - 만들기: 버튼 loading + 입력 잠금 → createTrip → (addSaveId) addPlacesToTrip → SM13(티켓이 가운데 y 220으로 내려오며 preview 222로
//   커지고 300ms에 그루터기 도장 — heavy + 80ms success) → 500ms에 showDone(created, ticketRect). 실패: 입력 그대로 + 토스트 + error.
//   오프라인이면 누르는 즉시 '인터넷 연결을 확인해 주세요'.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/sheets/confirm_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/icon_btn.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/toast.dart';
import '../../util/format.dart';
import '../../util/seeded.dart';
import '../done/done_route.dart';
import '../trip/trip_header.dart' show kTicketTextScaleMax;
import '../trips/trips_logic.dart' show tripToday;
import 'draft.dart';
import 'issuing_ticket.dart';
import 'steps/city_step.dart';
import 'steps/date_step.dart';
import 'steps/name_step.dart';
import 'steps/pace_step.dart';
import 'steps/route_progress.dart';

/// 머리 높이(진행 60 + 티켓 110 + 사이 24 + 제목 48)
const double kNewTripHeadH = kRouteProgressHeight + 110 + 24 + 48;

/// SM13 도착 자리(화면 가운데 y 220, preview 222)
const double kIssueTop = 220;

/// SM13 박자
const Duration kIssueGrow = Duration(milliseconds: 450);
const Duration kIssueStamp = Duration(milliseconds: 300);
const Duration kIssueHandoff = Duration(milliseconds: 500);

/// quit-new 확인(웹 QUIT)
const kQuitTitle = '만들던 여행을 그만둘까요?';
const kQuitSub = '입력한 내용은 저장되지 않아요.';

class NewTripScreen extends ConsumerStatefulWidget {
  const NewTripScreen({super.key, this.addSaveId, this.onCancelAtFirst, this.today});

  final int? addSaveId;
  final VoidCallback? onCancelAtFirst;

  /// 오늘(시험·골든용 — 없으면 지금)
  final DateTime? today;

  @override
  ConsumerState<NewTripScreen> createState() => NewTripScreenState();
}

class NewTripScreenState extends ConsumerState<NewTripScreen> with TickerProviderStateMixin {
  int _step = 0;
  int _dir = 0; // 1 다음 · -1 이전 · 0 첫 진입
  Draft _draft = const Draft();
  final ValueNotifier<bool> _busy = ValueNotifier(false);
  bool _closing = false;
  bool _created = false;

  final TextEditingController _cityCtl = TextEditingController();
  final TextEditingController _lodgingCtl = TextEditingController();
  final TextEditingController _titleCtl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final GlobalKey _ticketKey = GlobalKey(debugLabel: 'issuingTicket');
  bool _kbUp = false;

  /// 마법사 첫 진입(1단계 타일 차례 등장·지금 핀 떨어짐) — 열 때마다 처음 들어옴
  static const bool _enter = true;

  // SM13
  late final AnimationController _issue;
  ({Rect from, Rect to, Trip trip, String? addedName, bool? addFailed})? _issuing;
  static final _soft = SpringCurve(Springs.soft);

  DateTime get _today => widget.today ?? tripToday();

  /// (시험용) 지금 단계
  int get step => _step;

  /// (시험용) 지금 초안
  Draft get draft => _draft;

  @override
  void initState() {
    super.initState();
    _issue = AnimationController(vsync: this, duration: kIssueHandoff);
  }

  @override
  void dispose() {
    _busy.dispose();
    _cityCtl.dispose();
    _lodgingCtl.dispose();
    _titleCtl.dispose();
    _scroll.dispose();
    _issue.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final up = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (up != _kbUp) {
      final wasUp = _kbUp;
      _kbUp = up;
      if (wasUp && !up && _scroll.hasClients) {
        // 키보드가 내려가면 맨 위(진행·티켓이 다 보이는 자리)로 돌아가 다시 고정
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll.hasClients) return;
          if (reduceMotion(context)) {
            _scroll.jumpTo(0);
          } else {
            _scroll.animateTo(0, duration: Dur.base, curve: Ease.out);
          }
        });
      }
    }
  }

  void _update(Draft d) => setState(() => _draft = d);

  bool get _valid => switch (_step) {
        0 => _draft.city.isNotEmpty,
        1 => _draft.datesOk,
        2 => true,
        _ => _draft.shownTitle.trim().isNotEmpty,
      };

  void _go(int next) {
    if (next < 0 || next >= kNewTripSteps) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _dir = next > _step ? 1 : -1;
      _step = next;
    });
    if (next == 3 && !_draft.titleTouched) _titleCtl.text = _draft.defaultTitle;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    if (_busy.value || _issuing != null) return;
    if (!_valid) return;
    if (_step == kNewTripSteps - 1) {
      unawaited(_create());
      return;
    }
    _go(_step + 1);
  }

  void _skipDates() {
    _update(_draft.copyWith(startDate: null, endDate: null));
    _go(2);
  }

  /// 닫기·뒤로(PopScope가 막았을 때)
  Future<void> _onBlockedPop() async {
    if (_busy.value || _issuing != null) return;
    if (_step > 0) {
      _go(_step - 1);
      return;
    }
    final quit = await showConfirmSheet(context, title: kQuitTitle, sub: kQuitSub, confirm: '그만두기', cancel: '계속 만들기', danger: true);
    if (!quit || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _create() async {
    if (_busy.value || _issuing != null) return;
    final offline = ref.read(offlineProvider).value;
    if (offline) {
      toast(kOfflineText, tone: ToastTone.error);
      Haptics.error();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final actions = ref.read(actionsProvider);
    final draft = _draft;
    int? id;
    final ok = await runAction(context, () async {
      id = await actions.createTrip(draft.toTripDraft());
    }, busy: _busy, successHaptic: null);
    if (!ok || id == null || !mounted) return;
    final tripId = id!;
    // 담기(addSaveId): 0곳이면(이미 빠졌거나 남의 저장) 담지 못한 것으로 본다
    var placed = 0;
    String? addedName;
    bool? addFailed;
    final addId = widget.addSaveId;
    if (addId != null) {
      addedName = _addSave()?.title;
      try {
        placed = await actions.addPlacesToTrip(tripId, [addId]);
        addFailed = placed <= 0;
      } on ApiError {
        addFailed = true;
      }
      if (!mounted) return;
    }
    _created = true;
    _startIssue(draft.toTrip(tripId, placeCount: placed), addedName: addedName, addFailed: addFailed);
  }

  Save? _addSave() {
    final id = widget.addSaveId;
    if (id == null) return null;
    final list = ref.read(cacheProvider).peek<List<Save>>(ResKey.saves);
    if (list == null) return null;
    for (final s in list) {
      if (s.id == id) return s;
    }
    return null;
  }

  // ---------- SM13 ----------

  void _startIssue(Trip trip, {String? addedName, bool? addFailed}) {
    final size = MediaQuery.sizeOf(context);
    final box = _ticketKey.currentContext?.findRenderObject() as RenderBox?;
    final from = box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : Rect.fromLTWH(T.gutter, 163, size.width - 2 * T.gutter, 110);
    final to = Rect.fromLTWH(T.gutter, kIssueTop, size.width - 2 * T.gutter, ticketHeight(TicketVariant.preview));
    setState(() => _issuing = (from: from, to: to, trip: trip, addedName: addedName, addFailed: addFailed));
    final reduce = reduceMotion(context);
    if (reduce) {
      _issue.value = 1;
      _stampHaptics();
      _handoff();
      return;
    }
    _issue.forward(from: 0).whenCompleteOrCancel(_handoff);
  }

  void _stampHaptics() {
    Haptics.heavy();
    Timer(const Duration(milliseconds: 80), Haptics.success);
  }

  bool _handedOff = false;

  void _handoff() {
    final i = _issuing;
    if (i == null || _handedOff || !mounted) return;
    _handedOff = true;
    unawaited(showDone(
      context,
      DoneState.created(tripId: i.trip.id, trip: i.trip, addedName: i.addedName, addFailed: i.addFailed, ticketRect: i.to),
      base: '/trips/${i.trip.id}',
    ));
  }

  /// 지금 시각의 티켓 사각(SM13 진행)
  Rect _issueRect(double v) {
    final i = _issuing!;
    final ms = v * kIssueHandoff.inMilliseconds;
    final p = _soft.transform((ms / kIssueGrow.inMilliseconds).clamp(0.0, 1.0));
    return Rect.lerp(i.from, i.to, p)!;
  }

  // ---------- 그리기 ----------

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final mq = MediaQuery.of(context);
    final top = mq.padding.top;
    final addSave = widget.addSaveId == null ? null : _findSave(ref.watch(savesProvider).data);
    final issuing = _issuing != null;
    final canPop = _step == 0 && !_draft.dirty && !_busy.value && !issuing;

    final topRow = SizedBox(
      height: top + T.topBar,
      child: Padding(
        padding: EdgeInsets.only(top: top, left: 6, right: T.gutter),
        child: Row(
          children: [
            if (_step == 0)
              TIconButton(TI.close, label: '닫기', onPressed: () => Navigator.maybePop(context))
            else
              TIconButton(TI.back, label: '뒤로', onPressed: () => _go(_step - 1)),
            const Spacer(),
            ExcludeSemantics(
              child: Text('${_step + 1}/$kNewTripSteps', style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
            ),
          ],
        ),
      ),
    );

    final head = Container(
      color: c.bg,
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RouteProgress(step: _step, enter: _enter && _dir == 0),
          Visibility(
            visible: !issuing,
            maintainSize: true,
            maintainState: true,
            maintainAnimation: true,
            child: KeyedSubtree(
              key: _ticketKey,
              child: MediaQuery.withClampedTextScaling(maxScaleFactor: kTicketTextScaleMax, child: IssuingTicket(draft: _draft, step: _step, today: _today)),
            ),
          ),
          const SizedBox(height: T.s6),
          SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.topLeft,
              child: Semantics(
                header: true,
                child: Text(kStepTitles[_step], style: t.title1.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
        ],
      ),
    );

    final body = _StepIn(
      key: ValueKey('step-$_step'),
      dir: _dir,
      child: _stepBody(addSave),
    );

    final scroll = CustomScrollView(
      controller: _scroll,
      physics: const ClampingScrollPhysics(),
      slivers: [
        SliverPersistentHeader(pinned: !_kbUp, delegate: _Head(head, kNewTripHeadH + _extraHead(context))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s6),
          sliver: SliverToBoxAdapter(child: body),
        ),
      ],
    );

    final cta = ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, _) => CtaBar(
        avoidKeyboard: true,
        children: [
          TButton(
            _step == kNewTripSteps - 1 ? '여행 만들기' : '다음',
            full: true,
            loading: busy,
            onPressed: _valid && !issuing ? _next : null,
          ),
        ],
      ),
    );

    Widget page = Column(
      children: [
        topRow,
        Expanded(child: scroll),
        cta,
      ],
    );
    page = ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, child) => AbsorbPointer(absorbing: busy || issuing, child: child),
      child: page,
    );
    if (issuing) {
      // SM13: 나머지는 150ms에 사라지고 티켓만 남는다
      page = FadeTransition(
        opacity: CurvedAnimation(parent: ReverseAnimation(_issue), curve: const Interval(0.7, 1)),
        child: page,
      );
    }

    // 토스트는 바닥 버튼(CtaBar) 위 8에서(알약이 없는 화면 — 오류 토스트가 [여행 만들기]를 덮지 않게)
    final ctaBase = mq.viewInsets.bottom > 0 ? mq.viewInsets.bottom : mq.padding.bottom;
    return ToastAnchor(
      bottom: ctaBase + T.s3 + T.hL + T.s3 + 1 + T.s2,
      child: PopScope(
      canPop: canPop || _closing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          if (!_created) widget.onCancelAtFirst?.call();
          return;
        }
        unawaited(_onBlockedPop());
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: c.bg,
        body: Stack(
          children: [
            Positioned.fill(child: page),
            if (issuing) _issueLayer(context),
          ],
        ),
      ),
    ),
    );
  }

  /// 글자가 커지면 티켓·제목이 늘어난 만큼 머리도
  double _extraHead(BuildContext context) {
    final s = MediaQuery.textScalerOf(context).scale(16) / 16;
    return s <= 1 ? 0 : (s - 1) * 60;
  }

  Save? _findSave(List<Save>? list) {
    if (list == null) return null;
    for (final s in list) {
      if (s.id == widget.addSaveId) return s;
    }
    return null;
  }

  Widget _stepBody(Save? addSave) => switch (_step) {
        0 => CityStep(
            draft: _draft,
            cityCtl: _cityCtl,
            enter: _enter && _dir == 0,
            onPick: (city) {
              _cityCtl.clear();
              _update(_draft.copyWith(cityTile: city, cityText: ''));
            },
            onText: (v) => _update(_draft.copyWith(cityText: v, cityTile: null)),
            onSubmit: _next,
          ),
        1 => DateStep(
            start: _draft.startDate,
            end: _draft.endDate,
            today: _today,
            onChanged: (s, e) => _update(_draft.copyWith(startDate: s, endDate: e)),
            onSkip: _skipDates,
          ),
        2 => PaceStep(
            pace: _draft.pace,
            onPace: (p) => _update(_draft.copyWith(pace: p)),
            lodgingCtl: _lodgingCtl,
            onLodging: (v) => _update(_draft.copyWith(lodging: v)),
            onSubmit: _next,
          ),
        _ => NameStep(
            draft: _draft,
            titleCtl: _titleCtl,
            addSave: addSave,
            onTitle: (v) => _update(_draft.copyWith(title: v, titleTouched: true)),
            onSubmit: _next,
            onTaste: (x, on) => _update(_draft.copyWith(tastes: on ? [..._draft.tastes.where((y) => y != x), x] : _draft.tastes.where((y) => y != x).toList())),
            onBudget: (b) => _update(_draft.copyWith(budget: b)),
          ),
      };

  /// SM13 층: 만드는 중인 티켓이 가운데로 내려오며 preview 222로 커짐(띠가 위로 자라 나옴) → 300ms 도장
  Widget _issueLayer(BuildContext context) {
    final i = _issuing!;
    final trip = i.trip;
    final reduce = reduceMotion(context);
    final preview = BoardingTicket(
      variant: TicketVariant.preview,
      city: trip.city,
      title: trip.title,
      startDate: trip.startDate,
      endDate: trip.endDate,
      foot: previewFoot(trip.pace, trip.lodging),
      today: _today,
      stubFoot: PassportStamp(
        text: cityCode(trip.city),
        date: stampDay(_today),
        size: 64,
        play: !reduce,
        delay: kIssueStamp - const Duration(milliseconds: 120),
        seed: hashSeed(trip.title),
        onStamp: _stampHaptics,
      ),
    );
    // 처음 150ms는 만드는 중인 티켓이 사라지고 preview가 나타나는 크로스페이드
    final Animation<double> show = reduce
        ? const AlwaysStoppedAnimation(1)
        : CurvedAnimation(parent: _issue, curve: Interval(0, 150 / kIssueHandoff.inMilliseconds));
    final previewBox = FadeTransition(opacity: show, child: MediaQuery.withClampedTextScaling(maxScaleFactor: kTicketTextScaleMax, child: preview));
    final issuingBox = FadeTransition(opacity: ReverseAnimation(show), child: IssuingTicket(draft: _draft, step: _step, today: _today));
    return AnimatedBuilder(
      animation: _issue,
      builder: (context, _) {
        final v = _issue.value;
        final r = _issueRect(v);
        final x = show.value;
        return Positioned.fromRect(
          rect: r,
          child: IgnorePointer(
            child: ClipRect(
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    left: 0,
                    bottom: 0,
                    width: i.to.width,
                    height: math.max(i.to.height, r.height),
                    child: previewBox,
                  ),
                  if (x < 1)
                    Positioned(
                      left: 0,
                      top: 0,
                      width: i.from.width,
                      height: i.from.height,
                      child: issuingBox,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 진행·티켓·제목 머리(키보드가 없을 때 고정)
class _Head extends SliverPersistentHeaderDelegate {
  _Head(this.child, this.height);
  final Widget child;
  final double height;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      SizedBox(height: height, child: OverflowBox(alignment: Alignment.topCenter, maxHeight: double.infinity, child: child));

  @override
  bool shouldRebuild(_Head old) => old.child != child || old.height != height;
}

/// 단계 바꿈: 오른쪽(다음)·왼쪽(이전) 24에서 들어옴(Springs.enter, x·투명도). 움직임 줄이기: 150ms 페이드.
class _StepIn extends StatefulWidget {
  const _StepIn({super.key, required this.dir, required this.child});
  final int dir;
  final Widget child;

  @override
  State<_StepIn> createState() => _StepInState();
}

class _StepInState extends State<_StepIn> with SingleTickerProviderStateMixin {
  static final _curve = SpringCurve(Springs.enter);
  AnimationController? _c;
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || widget.dir == 0) return;
    _reduce = reduceMotion(context);
    _c = AnimationController(vsync: this, duration: _reduce ? Dur.fast : _curve.duration)..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    if (_reduce) return FadeTransition(opacity: c, child: widget.child);
    final fade = CurvedAnimation(parent: c, curve: Interval(0, (200 / _curve.duration.inMilliseconds).clamp(0.0, 1.0)));
    return AnimatedBuilder(
      animation: c,
      builder: (context, child) => Transform.translate(offset: Offset(Move.x * widget.dir * (1 - _curve.transform(c.value)), 0), child: child),
      child: FadeTransition(opacity: fade, child: widget.child),
    );
  }
}
