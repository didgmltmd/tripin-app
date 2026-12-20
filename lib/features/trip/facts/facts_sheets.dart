// 항공편·숙소 시트 세 장(서버 PUT/DELETE /trips/:id/flights/me/:direction · POST/PATCH/DELETE /trips/:id/stays).
// - showTripFacts: '항공편·숙소'(fraction 0.8). 맨 위 [예약 확인 글 붙여넣기] 카드 → 내 항공편 두 줄(가는 편·오는 편) →
//   함께 가는 사람의 항공편(읽기만) → 숙소 줄들 + [숙소 추가] → 안내 한 줄. 줄을 누르면 아래 두 장이 그 위에 뜬다.
// - showFlightSheet: 공항 칩(이 여행 도시의 공항이 앞) + 날짜·시각 바퀴(현지 시각) + 편명(선택). 가는 편은 도착, 오는 편은 출발을 묻는다
//   — 일정이 쓰는 값이 그것이다. 넣어 둔 편이면 [지우기]가 함께 나온다.
// - showStaySheet: 이름 + 주소(선택) + '여행 내내 | 날짜 정하기'. 날짜 정하기면 체크인·체크아웃 칸 둘과 날짜 바퀴 하나(고른 칸을 돌림).
// 저장·지우기는 버튼이 loading인 채 기다렸다가 닫는다(§7.0). 실패는 토스트 + error 햅틱(runAction), 시트는 열린 채.
// 저장하면 actions가 일정을 무효화해 도착·출발·숙소에 맞춰 다시 짠다.
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/avatar.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/chips.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/date_range_field.dart';
import '../../../ui/widgets/date_wheel.dart';
import '../../../ui/widgets/field.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/segmented.dart';
import '../../../util/clock.dart';
import '../../trip_new/draft.dart' show isoDay;
import '../more/more_sheets.dart' show kStayAreasTitle, showStayAreasSheet;
import 'booking_sheet.dart';
import 'facts_logic.dart';

// ---------------------------------------------------------------------------
// 항공편·숙소(모아 보기)
// ---------------------------------------------------------------------------

const kFactsTitle = '항공편·숙소';
const kFactsFootnote = '넣어 둔 도착·출발 시각과 숙소에 맞춰 일정의 시작과 끝을 다시 짜요.';

Future<void> showTripFacts(BuildContext context, int tripId) {
  // 공항 표를 못 받아 비어 있으면 열 때 다시 받는다
  final container = ProviderScope.containerOf(context, listen: false);
  final airports = container.read(airportsProvider);
  if (airports.hasValue && airports.requireValue.isEmpty) container.invalidate(airportsProvider);
  return showAppSheet<void>(
    context,
    title: kFactsTitle,
    height: const SheetHeight.fraction(0.8),
    body: (context) => _FactsBody(tripId: tripId),
  );
}

/// 줄 앞 원(40) 안 아이콘
class _Lead extends StatelessWidget {
  const _Lead(this.icon);
  final String icon;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: TripinIcon(icon, size: 20, color: c.text2),
    );
  }
}

class _FactsBody extends ConsumerWidget {
  const _FactsBody({required this.tripId});
  final int tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final detail = ref.watch(tripProvider(tripId)).data;
    final me = ref.watch(sessionProvider).user?.id;
    final airports = ref.watch(airportsProvider).valueOrNull ?? const <String, Airport>{};
    if (detail == null) return const SizedBox(height: 240);

    final mine = {for (final f in detail.flights) if (f.userId == me) f.direction: f};
    final nameOf = {for (final m in detail.members) m.id: m.nickname};
    final others = [for (final f in detail.flights) if (f.userId != me && f.dir != null && nameOf[f.userId] != null) f]
      ..sort((a, b) => a.userId != b.userId ? a.userId.compareTo(b.userId) : a.dir!.index.compareTo(b.dir!.index));
    final chevron = TripinIcon(TI.chevronRight, size: 20, color: c.text3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s1, T.gutter, T.s2),
          child: Pressable(
            onTap: () => showBookingSheet(context, tripId),
            scale: 0.98,
            semanticsLabel: '예약 확인 글 붙여넣기, 복사한 메일에서 항공편과 숙소를 찾아 넣어요',
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s3),
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(T.rLg)),
              child: Row(
                children: [
                  TripinIcon(TX.clipboard, size: 22, color: c.accentText),
                  const SizedBox(width: T.s3),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('예약 확인 글 붙여넣기', style: t.body2Strong.copyWith(color: c.text1)),
                          Text('복사한 메일에서 항공편·숙소를 찾아 넣어요', style: t.caption.copyWith(color: c.text2), maxLines: 2),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: T.s2),
                  TripinIcon(TI.chevronRight, size: 20, color: c.accentText),
                ],
              ),
            ),
          ),
        ),
        const SectionHeader('내 항공편'),
        for (final dir in FlightDir.values)
          ListRow(
            key: ValueKey('flight-${dir.name}'),
            leading: const _Lead(TX.plane),
            title: flightTitle(dir),
            meta: mine[dir.name] == null ? kFlightNone : flightLine(mine[dir.name]!, airports),
            trailing: chevron,
            semanticsLabel: '${flightTitle(dir)}, ${mine[dir.name] == null ? kFlightNone : flightLine(mine[dir.name]!, airports)}',
            onTap: () => showFlightSheet(context, tripId, dir),
          ),
        if (others.isNotEmpty) ...[
          const SectionHeader('함께 가는 사람'),
          for (final f in others)
            ListRow(
              key: ValueKey('flight-${f.userId}-${f.direction}'),
              leading: Avatar(nameOf[f.userId]!, size: 40),
              title: '${nameOf[f.userId]} · ${flightTitle(f.dir!)}',
              meta: flightLine(f, airports),
            ),
        ],
        SectionHeader('숙소', note: detail.stays.isEmpty ? null : '${detail.stays.length}곳'),
        for (final s in detail.stays)
          ListRow(
            key: ValueKey('stay-${s.id}'),
            leading: const _Lead(TI.catStay),
            title: s.name,
            meta: stayMeta(s),
            ugcTitle: true,
            trailing: canEditStay(s, me: me, isOwner: detail.trip.isOwner) ? chevron : null,
            semanticsLabel: '${s.name}, ${stayMeta(s)}',
            onTap: canEditStay(s, me: me, isOwner: detail.trip.isOwner) ? () => showStaySheet(context, tripId, stay: s) : null,
          ),
        MenuRow(TI.plus, '숙소 추가', onTap: () => showStaySheet(context, tripId)),
        MenuRow(TI.area, kStayAreasTitle, onTap: () => showStayAreasSheet(context, tripId)),
        Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s2),
          child: Text(kFactsFootnote, style: t.caption.copyWith(color: c.text2)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 항공편 한 편
// ---------------------------------------------------------------------------

Future<void> showFlightSheet(BuildContext context, int tripId, FlightDir dir) => showSheet<void>(
      context,
      height: const SheetHeight.content(),
      semanticsLabel: flightTitle(dir),
      builder: (context) => _FlightSheet(tripId: tripId, dir: dir),
    );

class _FlightSheet extends ConsumerStatefulWidget {
  const _FlightSheet({required this.tripId, required this.dir});
  final int tripId;
  final FlightDir dir;

  @override
  ConsumerState<_FlightSheet> createState() => _FlightSheetState();
}

class _FlightSheetState extends ConsumerState<_FlightSheet> {
  final TextEditingController _no = TextEditingController();
  final ValueNotifier<bool> _saving = ValueNotifier(false);
  final ValueNotifier<bool> _deleting = ValueNotifier(false);
  late DateTime _when;
  String? _airport;
  String? _noError;
  MemberFlight? _saved;

  bool get _arrive => widget.dir == FlightDir.arrive;

  @override
  void initState() {
    super.initState();
    final detail = ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId));
    final me = ref.read(sessionProvider).user?.id;
    for (final f in detail?.flights ?? const <MemberFlight>[]) {
      if (f.userId == me && f.direction == widget.dir.name) _saved = f;
    }
    _when = wheelFloor(initialFlightTime(detail?.trip ?? Trip(id: widget.tripId), widget.dir, _saved, AppClock.now()));
    _airport = (_arrive ? _saved?.arrAirport : _saved?.depAirport)?.toUpperCase();
    _no.text = _saved?.flightNo ?? '';
    _no.addListener(_onNo);
    _saving.addListener(_onBusy);
    _deleting.addListener(_onBusy);
  }

  void _onNo() {
    if (_noError != null) setState(() => _noError = null);
  }

  void _onBusy() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _no.dispose();
    _saving.dispose();
    _deleting.dispose();
    super.dispose();
  }

  bool get _busy => _saving.value || _deleting.value;

  Future<void> _save() async {
    if (_busy) return;
    final no = normFlightNo(_no.text);
    if (!flightNoOk(no)) {
      setState(() => _noError = '편명을 확인해 주세요(예: KE703)');
      return;
    }
    final local = isoLocal(_when);
    final had = _saved;
    final input = _arrive
        ? FlightInput(flightNo: no.isEmpty ? null : no, arrAirport: _airport, arrLocal: local, depAirport: had?.depAirport, depLocal: had?.depLocal)
        : FlightInput(flightNo: no.isEmpty ? null : no, depAirport: _airport, depLocal: local, arrAirport: had?.arrAirport, arrLocal: had?.arrLocal);
    final ok = await runAction(
      context,
      () => ref.read(actionsProvider).saveMyFlight(widget.tripId, widget.dir, input),
      success: '${flightTitle(widget.dir)}을 넣었어요',
      busy: _saving,
    );
    if (ok && mounted) SheetScope.close<void>(context);
  }

  Future<void> _delete() async {
    if (_busy) return;
    final ok = await runAction(
      context,
      () => ref.read(actionsProvider).deleteMyFlight(widget.tripId, widget.dir),
      success: '${flightTitle(widget.dir)}을 지웠어요',
      busy: _deleting,
    );
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final detail = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final all = ref.watch(airportsProvider).valueOrNull ?? const <String, Airport>{};
    final choices = airportChoices(all.values.toList(), detail?.trip.city ?? '');
    final what = _arrive ? '도착' : '출발';
    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: flightTitle(widget.dir)),
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: T.s3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    child: Text(
                      _arrive ? '여행지 공항에 도착하는 시각을 알려 주세요.' : '여행지 공항에서 출발하는 시각을 알려 주세요.',
                      style: t.body2.copyWith(color: c.text2),
                    ),
                  ),
                  if (choices.isNotEmpty) ...[
                    const SizedBox(height: T.s3),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                      child: Text('$what 공항', style: t.captionStrong.copyWith(color: c.text1)),
                    ),
                    ChipRow([
                      for (final a in choices)
                        TChip(
                          a.nameKo.isEmpty ? a.code : a.nameKo,
                          key: ValueKey('airport-${a.code}'),
                          selected: _airport == a.code,
                          onTap: _busy ? null : () => setState(() => _airport = _airport == a.code ? null : a.code),
                        ),
                    ]),
                  ],
                  const SizedBox(height: T.s2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    child: Text('$what 시각(현지)', style: t.captionStrong.copyWith(color: c.text1)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.s3),
                    child: IgnorePointer(
                      ignoring: _busy,
                      child: DateWheel(initial: _when, semanticsLabel: '$what 날짜와 시각', onChanged: (d) => _when = d),
                    ),
                  ),
                  const SizedBox(height: T.s2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                    child: TField(
                      label: '편명(선택)',
                      placeholder: '예: KE703',
                      controller: _no,
                      max: 8,
                      error: _noError,
                      locked: _busy,
                      submitKeepsKeyboard: true,
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          CtaBar(
            topLine: false,
            children: [
              if (_saved != null)
                TButton('지우기', tone: TButtonTone.danger, loading: _deleting.value, onPressed: _saving.value ? null : _delete),
              TButton('저장', full: _saved == null, loading: _saving.value, onPressed: _deleting.value ? null : _save),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 숙소 한 곳
// ---------------------------------------------------------------------------

Future<void> showStaySheet(BuildContext context, int tripId, {TripStay? stay}) => showSheet<void>(
      context,
      height: const SheetHeight.content(),
      semanticsLabel: stay == null ? '숙소 추가' : '숙소 고치기',
      builder: (context) => _StaySheet(tripId: tripId, stay: stay),
    );

class _StaySheet extends ConsumerStatefulWidget {
  const _StaySheet({required this.tripId, this.stay});
  final int tripId;
  final TripStay? stay;

  @override
  ConsumerState<_StaySheet> createState() => _StaySheetState();
}

class _StaySheetState extends ConsumerState<_StaySheet> {
  late final TextEditingController _name = TextEditingController(text: widget.stay?.name ?? '');
  late final TextEditingController _address = TextEditingController(text: widget.stay?.address ?? '');
  final ValueNotifier<bool> _saving = ValueNotifier(false);
  final ValueNotifier<bool> _deleting = ValueNotifier(false);
  late bool _dated;
  late DateTime _in;
  late DateTime _out;

  @override
  void initState() {
    super.initState();
    final s = widget.stay;
    final detail = ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId));
    final trip = detail?.trip;
    final now = AppClock.now();
    final a = parseLocal(s?.checkInDate), b = parseLocal(s?.checkOutDate);
    // 새 숙소: '여행 내내' 숙소가 이미 있으면 날짜 정하기에서 시작한다(여행 내내 숙소는 하나만 둘 수 있어 서버가 겹침으로 거절한다)
    final hasWhole = (detail?.stays ?? const <TripStay>[]).any((x) => x.everyone && x.checkInDate == null);
    _dated = s == null ? hasWhole : (a != null && b != null);
    _in = a ?? parseLocal(trip?.startDate) ?? DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    _out = b ?? parseLocal(trip?.endDate) ?? _in.add(const Duration(days: 1));
    if (!_out.isAfter(_in)) _out = _in.add(const Duration(days: 1));
    _name.addListener(_changed);
    _saving.addListener(_changed);
    _deleting.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _saving.dispose();
    _deleting.dispose();
    super.dispose();
  }

  bool get _busy => _saving.value || _deleting.value;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (_busy || name.isEmpty) return;
    final address = _address.text.trim();
    final input = StayInput(
      name: name,
      address: address.isEmpty ? null : address,
      checkInDate: _dated ? isoDay(_in) : null,
      checkOutDate: _dated ? isoDay(_out) : null,
    );
    final ok = await runAction(
      context,
      () => ref.read(actionsProvider).saveStay(widget.tripId, input, stayId: widget.stay?.id),
      success: widget.stay == null ? '숙소를 넣었어요' : '숙소를 고쳤어요',
      busy: _saving,
    );
    if (ok && mounted) SheetScope.close<void>(context);
  }

  Future<void> _delete() async {
    final s = widget.stay;
    if (_busy || s == null) return;
    final ok = await runAction(
      context,
      () => ref.read(actionsProvider).deleteStay(widget.tripId, s.id),
      success: '숙소를 지웠어요',
      busy: _deleting,
    );
    if (ok && mounted) SheetScope.close<void>(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.stay != null;
    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: editing ? '숙소 고치기' : '숙소 추가'),
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TField(
                    label: '숙소 이름',
                    placeholder: '예: 시부야 스트림 엑셀 호텔 도큐',
                    controller: _name,
                    max: 80,
                    autofocus: !editing,
                    locked: _busy,
                    action: TextInputAction.next,
                  ),
                  const SizedBox(height: T.s1),
                  TField(
                    label: '주소(선택)',
                    placeholder: '이름만으로 못 찾을 때 넣어 주세요',
                    controller: _address,
                    max: 200,
                    locked: _busy,
                    submitKeepsKeyboard: true,
                    onSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: T.s1),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Segmented(
                      const [SegmentItem(kStayWhole), SegmentItem('날짜 정하기')],
                      index: _dated ? 1 : 0,
                      onChanged: (i) {
                        if (!_busy) setState(() => _dated = i == 1);
                      },
                    ),
                  ),
                  AnimatedSize(
                    duration: reduceMotion(context) ? Duration.zero : Dur.fast,
                    curve: Ease.out,
                    alignment: Alignment.topCenter,
                    child: !_dated
                        ? const SizedBox(width: double.infinity)
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: T.s3),
                              DateRangeField(
                                start: _in,
                                end: _out,
                                enabled: !_busy,
                                onChanged: (a, b) => setState(() {
                                  _in = a;
                                  _out = b;
                                }),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
          CtaBar(
            topLine: false,
            children: [
              if (editing) TButton('지우기', tone: TButtonTone.danger, loading: _deleting.value, onPressed: _saving.value ? null : _delete),
              TButton(
                '저장',
                full: !editing,
                loading: _saving.value,
                onPressed: _deleting.value || _name.text.trim().isEmpty ? null : _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
