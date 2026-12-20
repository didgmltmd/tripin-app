// 여행 정보 시트(R4) 아래 줄에서 여는 시트 네 장.
// - showTripEdit(방장): 이름 + '날짜 미정 | 날짜 정하기'(가는 날·오는 날 칸 + 바퀴) + 속도. 바꾼 값만 PATCH /trips/:id.
// - showPrefsSheet: 서버가 준 취향 문항(제목 + 선택지 칩)마다 하나 고름(고른 칩을 다시 누르면 비움). 저장하면 이 여행과 내 취향에.
// - showConditionsSheet: 함께 가는 사람 요약 한 줄 → 가리는 음식·알레르기(여럿) → 하루에 걷기 → 현지 데이터 → 이름과 함께 보이기.
//   가리는 음식·알레르기가 있으면 동의 줄을 켜야 저장된다(서버 consent_required와 같은 규칙). [지우기] = 동의 철회.
// - showStayAreasSheet: 담은 장소 기준으로 묵기 좋은 동네(이유 · 평균 이동 분 · 숙소 찾기 링크). 제휴 링크가 있으면 서버 고지 문구.
// 받는 중에는 같은 높이의 자리, 못 받으면 그 자리에 오류 + 다시 시도. 저장은 버튼이 loading인 채 기다렸다가 닫는다(runAction).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/haptics.dart';
import '../../../platform/launcher.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/chips.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/date_range_field.dart';
import '../../../ui/widgets/field.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/segmented.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../util/clock.dart';
import '../../../util/format.dart' show paceInfo;
import '../../trip_new/draft.dart' show isoDay;
import '../facts/facts_logic.dart' show parseLocal;
import 'more_logic.dart';

// ---------------------------------------------------------------------------
// 공통
// ---------------------------------------------------------------------------

/// 받는 중 자리(같은 높이의 회색 칸 셋)
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const SkeletonScope(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [SkBox(h: 20, w: 160), SizedBox(height: T.s3), SkBox(h: 44), SizedBox(height: T.s5), SkBox(h: 20, w: 120), SizedBox(height: T.s3), SkBox(h: 44)],
          ),
        ),
      );
}

/// 문항 제목 + 칩 줄(여러 줄로 감김)
class _ChipGroup extends StatelessWidget {
  const _ChipGroup({super.key, required this.title, required this.chips});
  final String title;
  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: t.body2Strong.copyWith(color: c.text1))),
          const SizedBox(height: T.s2),
          Wrap(spacing: T.s2, runSpacing: T.s2, children: chips),
        ],
      ),
    );
  }
}

/// 켜고 끄는 줄: 체크 원 24 + 글자(body2) + 보조(caption). 최소 56.
class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, this.sub, required this.on, required this.onChanged, this.enabled = true});
  final String label;
  final String? sub;
  final bool on;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Semantics(
      container: true,
      checked: on,
      enabled: enabled,
      label: [label, ?sub].join(', '),
      excludeSemantics: true,
      child: Pressable(
        onTap: enabled ? () => onChanged(!on) : null,
        scale: 0.98,
        tapHaptic: Haptic.selection,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s2),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: on ? c.ink : kClear,
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? c.ink : c.lineStrong, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: on ? TripinIcon(TI.check, size: 16, color: c.onInk) : null,
                ),
                const SizedBox(width: T.s3),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: t.body2.copyWith(color: c.text1)),
                      if (sub != null) Text(sub!, style: t.caption.copyWith(color: c.text2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 여행 정보 수정(방장)
// ---------------------------------------------------------------------------

const kTripEditTitle = '여행 정보 수정';

Future<void> showTripEdit(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.content(),
      semanticsLabel: kTripEditTitle,
      builder: (context) => _TripEdit(tripId: tripId),
    );

class _TripEdit extends ConsumerStatefulWidget {
  const _TripEdit({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_TripEdit> createState() => _TripEditState();
}

class _TripEditState extends ConsumerState<_TripEdit> {
  late final Trip _before;
  late final TextEditingController _title;
  final ValueNotifier<bool> _saving = ValueNotifier(false);
  late bool _dated;
  late DateTime _start;
  late DateTime _end;
  late String _pace;

  @override
  void initState() {
    super.initState();
    _before = ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId))?.trip ?? Trip(id: widget.tripId);
    _title = TextEditingController(text: _before.title);
    final now = AppClock.now();
    final a = parseLocal(_before.startDate), b = parseLocal(_before.endDate);
    _dated = a != null;
    _start = a ?? DateTime(now.year, now.month, now.day).add(const Duration(days: 30));
    _end = b ?? _start.add(const Duration(days: 2));
    if (_end.isBefore(_start)) _end = _start;
    _pace = kPaceOptions.contains(_before.pace) ? _before.pace! : 'normal';
    _title.addListener(_changed);
    _saving.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _title.dispose();
    _saving.dispose();
    super.dispose();
  }

  Map<String, Object?> get _changes => tripChanges(
        _before,
        title: _title.text,
        startDate: _dated ? isoDay(_start) : null,
        endDate: _dated ? isoDay(_end) : null,
        pace: _before.pace == null && _pace == 'normal' ? null : _pace,
      );

  Future<void> _save() async {
    final changes = _changes;
    if (changes.isEmpty || _saving.value) return;
    final ok = await runAction(context, () => ref.read(actionsProvider).updateTrip(widget.tripId, changes), success: '여행 정보를 고쳤어요', busy: _saving);
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving.value;
    return PopScope(
      canPop: !busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: kTripEditTitle),
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TField(label: '여행 이름', controller: _title, max: 40, locked: busy),
                  const SizedBox(height: T.s1),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Segmented(
                      const [SegmentItem('날짜 미정'), SegmentItem('날짜 정하기')],
                      index: _dated ? 1 : 0,
                      onChanged: (i) {
                        if (!busy) setState(() => _dated = i == 1);
                      },
                    ),
                  ),
                  AnimatedSize(
                    duration: reduceMotion(context) ? Duration.zero : Dur.fast,
                    curve: Ease.out,
                    alignment: Alignment.topCenter,
                    child: !_dated
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: T.s3),
                            child: DateRangeField(
                              start: _start,
                              end: _end,
                              startLabel: '가는 날',
                              endLabel: '오는 날',
                              minGapDays: 0,
                              enabled: !busy,
                              onChanged: (a, b) => setState(() {
                                _start = a;
                                _end = b;
                              }),
                            ),
                          ),
                  ),
                  const SizedBox(height: T.s4),
                  Text('여행 속도', style: TripinText.of(context).captionStrong.copyWith(color: TripinColors.of(context).text1)),
                  const SizedBox(height: T.s2),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Segmented(
                      [for (final p in kPaceOptions) SegmentItem(paceInfo(p).label)],
                      index: kPaceOptions.indexOf(_pace),
                      onChanged: (i) {
                        if (!busy) setState(() => _pace = kPaceOptions[i]);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          CtaBar(
            topLine: false,
            children: [TButton('저장', full: true, loading: busy, onPressed: _changes.isEmpty ? null : _save)],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 내 여행 취향
// ---------------------------------------------------------------------------

const kPrefsTitle = '내 여행 취향';
const kPrefsNote = '일정을 짜고 장소를 고를 때 써요. 다음 여행에도 이 답으로 시작해요.';

Future<void> showPrefsSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.85),
      semanticsLabel: kPrefsTitle,
      builder: (context) => _Prefs(tripId: tripId),
    );

class _Prefs extends ConsumerStatefulWidget {
  const _Prefs({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_Prefs> createState() => _PrefsState();
}

class _PrefsState extends ConsumerState<_Prefs> {
  Map<String, String?>? _base;
  final Map<String, String?> _edit = {};
  final ValueNotifier<bool> _saving = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _saving.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _saving.dispose();
    super.dispose();
  }

  String? _value(String id) => _edit.containsKey(id) ? _edit[id] : _base?[id];

  Map<String, String?> get _changes => {
        for (final e in _edit.entries)
          if (e.value != _base?[e.key]) e.key: e.value,
      };

  Future<void> _save() async {
    final changes = _changes;
    if (changes.isEmpty) return;
    final ok = await runAction(context, () => ref.read(actionsProvider).saveTripPrefs(widget.tripId, changes), success: '취향을 저장했어요', busy: _saving);
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final qs = ref.watch(prefQuestionsProvider);
    final mine = ref.watch(tripPrefsProvider(widget.tripId));
    final err = qs.error ?? mine.error;
    final ready = qs.hasValue && mine.hasValue;
    if (ready) _base ??= mine.requireValue.answers;
    final Widget body;
    if (err != null && !ready) {
      body = ErrorView(err, retry: () {
        ref.invalidate(prefQuestionsProvider);
        ref.invalidate(tripPrefsProvider(widget.tripId));
      });
    } else if (!ready) {
      body = const _Loading();
    } else {
      body = SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: T.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: Text(kPrefsNote, style: t.body2.copyWith(color: c.text2)),
            ),
            for (final q in qs.requireValue)
              _ChipGroup(
                key: ValueKey('pref-${q.id}'),
                title: q.title,
                chips: [
                  for (final o in q.options)
                    TChip(
                      o.hint == null ? o.label : '${o.label} · ${o.hint}',
                      selected: _value(q.id) == o.value,
                      onTap: _saving.value ? null : () => setState(() => _edit[q.id] = _value(q.id) == o.value ? null : o.value),
                    ),
                ],
              ),
          ],
        ),
      );
    }
    return PopScope(
      canPop: !_saving.value,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: kPrefsTitle),
          Expanded(child: body),
          CtaBar(topLine: false, children: [TButton('저장', full: true, loading: _saving.value, onPressed: _changes.isEmpty ? null : _save)]),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 함께 가는 사람 조건
// ---------------------------------------------------------------------------

const kConditionsTitle = '함께 가는 사람 조건';
const kConditionsConsent = '가리는 음식·알레르기는 일정과 준비물에만 쓰는 데 동의해요';
const kConditionsConsentSub = '민감한 정보예요. 언제든 지울 수 있어요.';

Future<void> showConditionsSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.9),
      semanticsLabel: kConditionsTitle,
      builder: (context) => _Conditions(tripId: tripId),
    );

class _Conditions extends ConsumerStatefulWidget {
  const _Conditions({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_Conditions> createState() => _ConditionsState();
}

class _ConditionsState extends ConsumerState<_Conditions> {
  bool _init = false;
  bool _had = false;
  Set<String> _diet = {};
  Set<String> _allergies = {};
  int? _walk;
  String _esim = 'unknown';
  bool _share = false;
  bool _consent = false;
  final ValueNotifier<bool> _saving = ValueNotifier(false);
  final ValueNotifier<bool> _deleting = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    void l() {
      if (mounted) setState(() {});
    }

    _saving.addListener(l);
    _deleting.addListener(l);
  }

  @override
  void dispose() {
    _saving.dispose();
    _deleting.dispose();
    super.dispose();
  }

  void _load(ConditionsView v) {
    if (_init) return;
    _init = true;
    final m = v.mine;
    _had = m != null;
    if (m == null) return;
    _diet = {...m.diet};
    _allergies = {...m.allergies};
    _walk = m.walkLimitKm;
    _esim = m.esim;
    _share = m.shareNames;
    _consent = m.sensitive; // 이미 저장했다면 동의한 것
  }

  MemberConditions get _value =>
      MemberConditions(diet: [..._diet], allergies: [..._allergies], walkLimitKm: _walk, esim: _esim, shareNames: _share);

  bool get _busy => _saving.value || _deleting.value;

  bool get _canSave => !_busy && (!_value.sensitive || _consent);

  Future<void> _save() async {
    if (!_canSave) return;
    final ok = await runAction(
      context,
      () => ref.read(actionsProvider).saveMyConditions(widget.tripId, _value, consent: _consent),
      success: '조건을 저장했어요',
      busy: _saving,
    );
    if (ok && mounted) SheetScope.close<void>(context);
  }

  Future<void> _delete() async {
    if (_busy) return;
    final ok = await runAction(context, () => ref.read(actionsProvider).saveMyConditions(widget.tripId, null), success: '내 조건을 지웠어요', busy: _deleting);
    if (ok && mounted) SheetScope.close<void>(context);
  }

  void _toggle(Set<String> set, String v) => setState(() => set.contains(v) ? set.remove(v) : set.add(v));

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final res = ref.watch(conditionsProvider(widget.tripId));
    final Widget body;
    if (res.hasValue) {
      final v = res.requireValue;
      _load(v);
      final summary = conditionsSummary(v);
      body = SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: T.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: T.gutter),
              child: Text('내 답은 숫자로만 묶어 보여요. 일정의 걷는 거리와 준비물에 반영해요.', style: t.body2.copyWith(color: c.text2)),
            ),
            if (summary != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, 0),
                child: Container(
                  padding: const EdgeInsets.all(T.s3),
                  decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rMd)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 1), child: TripinIcon(TI.users, size: 18, color: c.text2)),
                      const SizedBox(width: T.s2),
                      Expanded(child: Text(summary, style: t.caption.copyWith(color: c.text1))),
                    ],
                  ),
                ),
              ),
            _ChipGroup(
              title: '가리는 음식',
              chips: [for (final d in kDietOptions) TChip(dietLabel(d), selected: _diet.contains(d), onTap: _busy ? null : () => _toggle(_diet, d))],
            ),
            _ChipGroup(
              title: '알레르기',
              chips: [for (final a in kAllergyOptions) TChip(allergyLabel(a), selected: _allergies.contains(a), onTap: _busy ? null : () => _toggle(_allergies, a))],
            ),
            _ChipGroup(
              title: '하루에 걸을 수 있는 거리',
              chips: [
                for (final k in kWalkOptions)
                  TChip('${k}km까지', selected: _walk == k, onTap: _busy ? null : () => setState(() => _walk = _walk == k ? null : k)),
                TChip('상관없어요', selected: _walk == null, onTap: _busy ? null : () => setState(() => _walk = null)),
              ],
            ),
            _ChipGroup(
              title: '현지 데이터(eSIM·로밍)',
              chips: [for (final e in kEsimOptions) TChip(esimLabel(e), selected: _esim == e, onTap: _busy ? null : () => setState(() => _esim = e))],
            ),
            const SizedBox(height: T.s2),
            _CheckRow(
              label: '내 이름과 함께 보이기',
              sub: '끄면 멤버들은 숫자 요약만 봐요',
              on: _share,
              enabled: !_busy,
              onChanged: (on) => setState(() => _share = on),
            ),
          ],
        ),
      );
    } else if (res.hasError) {
      body = ErrorView(res.error!, retry: () => ref.invalidate(conditionsProvider(widget.tripId)));
    } else {
      body = const _Loading();
    }
    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: kConditionsTitle),
          Expanded(child: body),
          // 동의 줄은 저장 버튼 바로 위에 붙인다(가리는 음식·알레르기를 고르면 나타남 — 스크롤 아래에 숨어 저장이 왜 꺼졌는지 모르는 일이 없게)
          AnimatedSize(
            duration: reduceMotion(context) ? Duration.zero : Dur.fast,
            curve: Ease.out,
            alignment: Alignment.bottomCenter,
            child: res.hasValue && _value.sensitive
                ? _CheckRow(label: kConditionsConsent, sub: kConditionsConsentSub, on: _consent, enabled: !_busy, onChanged: (on) => setState(() => _consent = on))
                : const SizedBox(width: double.infinity),
          ),
          CtaBar(
            topLine: false,
            children: [
              if (_had) TButton('지우기', tone: TButtonTone.danger, loading: _deleting.value, onPressed: _saving.value ? null : _delete),
              TButton('저장', full: !_had, loading: _saving.value, onPressed: res.hasValue && _canSave ? _save : null),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 묵을 동네
// ---------------------------------------------------------------------------

const kStayAreasTitle = '묵을 동네 찾기';

Future<void> showStayAreasSheet(BuildContext context, int tripId) => showAppSheet<void>(
      context,
      title: kStayAreasTitle,
      height: const SheetHeight.fraction(0.85),
      scrollBody: false,
      body: (context) => _StayAreasBody(tripId: tripId),
    );

class _StayAreasBody extends ConsumerWidget {
  const _StayAreasBody({required this.tripId});
  final int tripId;

  Widget _links(List<StayLink> links) => Wrap(
        spacing: T.s2,
        runSpacing: T.s2,
        children: [
          for (final l in links)
            TButton(l.label, size: TButtonSize.s, tone: TButtonTone.secondary, icon: TI.externalIcon, onPressed: () => openWebPage(l.url)),
        ],
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final res = ref.watch(stayAreasProvider(tripId));
    if (res.hasError && !res.hasValue) return ErrorView(res.error!, retry: () => ref.invalidate(stayAreasProvider(tripId)));
    if (!res.hasValue) return const _Loading();
    final s = res.requireValue;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: T.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Text(
              s.areas.isEmpty ? stayAreasEmpty(s) : '담은 장소에 오가기 좋은 동네예요.',
              style: t.body2.copyWith(color: s.areas.isEmpty ? c.text1 : c.text2),
            ),
          ),
          for (var i = 0; i < s.areas.length; i++)
            Padding(
              key: ValueKey('area-${s.areas[i].key}'),
              padding: const EdgeInsets.fromLTRB(T.gutter, T.s4, T.gutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('${i + 1}', style: TripinText.tabular(t.title2.copyWith(color: c.accentText))),
                      const SizedBox(width: T.s2),
                      Text(s.areas[i].name, style: t.title2.copyWith(color: c.text1)),
                      const SizedBox(width: T.s2),
                      Expanded(child: JaText(s.areas[i].nameLocal, style: t.caption.copyWith(color: c.text2))),
                    ],
                  ),
                  const SizedBox(height: T.s1),
                  Text(stayAreaMeta(s.areas[i]), style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
                  Text(s.areas[i].reason, style: t.body2.copyWith(color: c.text1)),
                  if (s.areas[i].links.isNotEmpty) ...[const SizedBox(height: T.s2), _links(s.areas[i].links)],
                ],
              ),
            ),
          if (s.areas.isEmpty && s.cityLinks.isNotEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(T.gutter, T.s4, T.gutter, 0), child: _links(s.cityLinks)),
          if (s.disclosure != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(T.gutter, T.s5, T.gutter, 0),
              child: Text(s.disclosure!, style: t.micro.copyWith(color: c.text2)),
            ),
        ],
      ),
    );
  }
}
