// 예약 확인 글 붙여넣기(POST /trips/:id/bookings/parse → GET …/parse/:parseId를 1초마다).
// 한 장(fraction 0.8) 안에서 네 모습이 같은 자리에서 바뀐다 — 시트 높이는 그대로다:
//   paste   안내 + [붙여넣기](클립보드에서 읽음) → 붙여 넣은 글 미리보기(6줄) + 글자 수 + [다시 붙여넣기] · 바닥 [읽기]
//   reading 단계 네 줄(개인정보 가리기 → 항공편·숙소 찾기 → 한 번 더 확인하기 → 찾은 값 검사하기): 끝난 줄은 체크, 지금 줄은 진하게
//   result  찾은 항공편·숙소 줄(체크 원 — 기본 켬, 꼭 필요한 값이 없으면 끔·누를 수 없음) · 바닥 ['n개 넣기']
//   empty   '항공편이나 숙소를 찾지 못했어요' + [다시 붙여넣기] (읽기 실패도 같은 자리)
// 글은 서버가 저장하지 않는다(10분 동안 메모리에만). 넣기는 고른 줄마다 항공편 PUT · 숙소 POST — 일부가 실패하면 실패한 수를 알린다.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/api/api_error.dart';
import '../../../data/api/endpoints.dart';
import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/haptics.dart';
import '../../../platform/share.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/motion/motion.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/rows.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/toast.dart';
import 'facts_logic.dart';

const kBookingTitle = '예약 확인 글 붙여넣기';
const kBookingPrivacy = '붙여 넣은 글은 저장하지 않아요. 이름·전화번호 같은 개인정보는 가린 뒤에 읽어요.';
const kBookingEmptyClipboard = '복사한 글이 없어요. 예약 메일이나 문자를 복사한 뒤 다시 눌러 주세요.';

/// 진행을 묻는 간격
const kBookingPoll = Duration(seconds: 1);

Future<void> showBookingSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.8),
      semanticsLabel: kBookingTitle,
      builder: (context) => _BookingSheet(tripId: tripId),
    );

enum _Phase { paste, reading, result }

class _BookingSheet extends ConsumerStatefulWidget {
  const _BookingSheet({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends ConsumerState<_BookingSheet> {
  _Phase _phase = _Phase.paste;
  String? _text;
  String? _note; // 붙여넣기 아래 안내(빈 클립보드·너무 짧음·읽기 실패)
  bool _pasting = false;
  BookingParse? _parse;
  Timer? _timer;
  bool _asking = false;
  final Set<int> _offFlights = {};
  final Set<int> _offStays = {};
  final ValueNotifier<bool> _saving = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _saving.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _saving.dispose();
    super.dispose();
  }

  Trip get _trip =>
      ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId))?.trip ?? Trip(id: widget.tripId);

  Map<String, Airport> get _airports => ref.read(airportsProvider).valueOrNull ?? const {};

  // ---------- 붙여넣기 ----------

  Future<void> _paste() async {
    if (_pasting) return;
    _pasting = true;
    final got = await pasteText();
    _pasting = false;
    if (!mounted) return;
    setState(() {
      if (got == null) {
        _note = kBookingEmptyClipboard;
      } else {
        _text = got.trim();
        _note = null;
      }
    });
  }

  bool get _longEnough => (_text ?? '').replaceAll(RegExp(r'\s+'), ' ').length >= kBookingMinChars;

  // ---------- 읽기 ----------

  Future<void> _read() async {
    final text = _text;
    if (text == null || !_longEnough || _phase == _Phase.reading) return;
    setState(() {
      _phase = _Phase.reading;
      _parse = null;
      _note = null;
    });
    try {
      final started = await ref.read(apiProvider).startBookingParse(widget.tripId, text);
      if (!mounted) return;
      _watch(started);
    } on ApiError catch (e) {
      if (!mounted) return;
      // 내 앞선 읽기가 아직 돌고 있으면 그 읽기를 이어서 본다
      final running = e.data['parseId'];
      if (e.data['code'] == 'busy' && running is String && running.isNotEmpty) {
        _watch(BookingParse(parseId: running));
        return;
      }
      _backToPaste(isQuietError(e) ? null : errorText(e));
    }
  }

  void _watch(BookingParse p) {
    setState(() => _parse = p);
    _timer?.cancel();
    _timer = Timer.periodic(kBookingPoll, (_) => _ask());
  }

  Future<void> _ask() async {
    final id = _parse?.parseId;
    if (_asking || id == null) return;
    _asking = true;
    try {
      final p = await ref.read(apiProvider).getBookingParse(widget.tripId, id);
      if (!mounted || _phase != _Phase.reading) return;
      if (p.running) {
        setState(() => _parse = p);
        return;
      }
      _timer?.cancel();
      if (p.failed) {
        _backToPaste('읽지 못했어요. 다시 해 주세요.');
        return;
      }
      Haptics.light();
      setState(() {
        _parse = p;
        _phase = _Phase.result;
        _offFlights.clear();
        _offStays.clear();
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      // 잠깐 끊긴 것은 다음 회차가 다시 묻는다. 결과가 사라졌으면(404) 처음으로.
      if (e.code == ApiCode.notFound) {
        _timer?.cancel();
        _backToPaste('읽은 결과가 사라졌어요. 다시 해 주세요.');
      }
    } finally {
      _asking = false;
    }
  }

  void _backToPaste(String? note) {
    _timer?.cancel();
    if (note != null) Haptics.error();
    setState(() {
      _phase = _Phase.paste;
      _parse = null;
      _note = note;
    });
  }

  // ---------- 고르기·넣기 ----------

  List<({int i, BookingFlight f, FlightDir dir, bool ready})> get _flights {
    final p = _parse;
    if (p == null) return const [];
    final out = <({int i, BookingFlight f, FlightDir dir, bool ready})>[];
    final taken = <FlightDir>{};
    for (var i = 0; i < p.flights.length; i++) {
      var dir = guessDir(p.flights[i], _airports, _trip, i);
      // 같은 방향이 두 번 나오면(직항 왕복이 아닌 글) 둘째는 남은 방향으로
      if (taken.contains(dir) && taken.length < FlightDir.values.length) {
        dir = FlightDir.values.firstWhere((d) => !taken.contains(d));
      }
      final ready = !taken.contains(dir) && bookingFlightReady(p.flights[i], dir);
      taken.add(dir);
      out.add((i: i, f: p.flights[i], dir: dir, ready: ready));
    }
    return out;
  }

  int get _picked =>
      _flights.where((x) => x.ready && !_offFlights.contains(x.i)).length +
      [for (var i = 0; i < (_parse?.stays.length ?? 0); i++) i].where((i) => bookingStayReady(_parse!.stays[i]) && !_offStays.contains(i)).length;

  Future<void> _put() async {
    final p = _parse;
    if (p == null || _saving.value || _picked == 0) return;
    final actions = ref.read(actionsProvider);
    var flights = 0, stays = 0, failed = 0;
    Object? lastError;
    _saving.value = true;
    for (final x in _flights) {
      if (!x.ready || _offFlights.contains(x.i)) continue;
      try {
        await actions.saveMyFlight(widget.tripId, x.dir, flightInputOf(x.f));
        flights++;
      } on ApiError catch (e) {
        failed++;
        lastError = e;
      }
    }
    for (var i = 0; i < p.stays.length; i++) {
      if (!bookingStayReady(p.stays[i]) || _offStays.contains(i)) continue;
      try {
        await actions.saveStay(widget.tripId, stayInputOf(p.stays[i]));
        stays++;
      } on ApiError catch (e) {
        failed++;
        lastError = e;
      }
    }
    if (!mounted) return;
    _saving.value = false;
    if (flights + stays == 0) {
      reportActionError(lastError ?? const ApiError(0, ApiCode.server, kServerText));
      return;
    }
    Haptics.success();
    toast(
      failed == 0 ? bookingSavedText(flights, stays) : '${bookingSavedText(flights, stays)} · $failed개는 넣지 못했어요',
      tone: failed == 0 ? ToastTone.success : ToastTone.info,
    );
    SheetScope.close<void>(context);
  }

  // ---------- 그리기 ----------

  @override
  Widget build(BuildContext context) {
    // 공항 표를 구독해 둔다(이 시트를 바로 열었을 때도 받고, 오면 다시 그린다 — 줄 글자와 방향 추측이 표를 쓴다)
    ref.watch(airportsProvider);
    final Widget body = switch (_phase) {
      _Phase.paste => _pasteBody(context),
      _Phase.reading => _readingBody(context),
      _Phase.result => _resultBody(context),
    };
    final found = (_parse?.flights.length ?? 0) + (_parse?.stays.length ?? 0);
    final Widget cta = switch (_phase) {
      _Phase.paste => TButton('읽기', full: true, onPressed: _longEnough ? _read : null),
      _Phase.reading => const TButton('읽는 중', full: true, loading: true),
      _Phase.result => found == 0
          ? TButton('다시 붙여넣기', full: true, tone: TButtonTone.secondary, onPressed: () => _backToPaste(null))
          : TButton('$_picked개 넣기', full: true, loading: _saving.value, onPressed: _picked == 0 ? null : _put),
    };
    return PopScope(
      canPop: !_saving.value,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: kBookingTitle),
          Expanded(
            child: AnimatedSwitcher(
              duration: reduceMotion(context) ? Duration.zero : Dur.fast,
              // 본문은 위에서부터 채운다(기본 배치는 가운데 정렬이라 짧은 본문이 아래로 내려앉는다)
              layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
              child: KeyedSubtree(key: ValueKey(_phase), child: body),
            ),
          ),
          // 단계마다 새 버튼(앞 단계 버튼의 눌림 움직임이 다음 단계 버튼에 남지 않게)
          CtaBar(topLine: false, children: [KeyedSubtree(key: ValueKey('cta-${_phase.name}-${found == 0}'), child: cta)]),
        ],
      ),
    );
  }

  Widget _pasteBody(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final text = _text;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('항공권·숙소 예약 확인 메일이나 문자를 복사해 오세요. 편명과 시각, 숙소 이름과 날짜를 찾아 드려요.', style: t.body2.copyWith(color: c.text2)),
          const SizedBox(height: T.s4),
          if (text == null)
            TButton('붙여넣기', icon: TX.clipboard, tone: TButtonTone.secondary, full: true, onPressed: _paste)
          else ...[
            Container(
              padding: const EdgeInsets.all(T.s4),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
              child: Text(text, style: t.caption.copyWith(color: c.text1), maxLines: 6, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(height: T.s1),
            Row(
              children: [
                Expanded(child: Text('${text.length}자', style: TripinText.tabular(t.micro.copyWith(color: c.text2)))),
                TTextButton('다시 붙여넣기', onPressed: _paste),
              ],
            ),
          ],
          if (_note != null || (text != null && !_longEnough)) ...[
            const SizedBox(height: T.s2),
            Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(padding: const EdgeInsets.only(top: 1), child: TripinIcon(TI.info, size: 16, color: c.accentText)),
                  const SizedBox(width: T.s2),
                  Expanded(
                    child: Text(_note ?? '글이 너무 짧아요. 예약 확인 글 전체를 복사해 주세요.', style: t.caption.copyWith(color: c.text1)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: T.s5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: TripinIcon(TI.lock, size: 16, color: c.text3)),
              const SizedBox(width: T.s2),
              Expanded(child: Text(kBookingPrivacy, style: t.caption.copyWith(color: c.text2))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _readingBody(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final p = _parse;
    final now = p == null ? 0 : bookingStep(p);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: Semantics(
        liveRegion: true,
        label: '읽는 중, ${kBookingSteps[now.clamp(0, kBookingSteps.length - 1)]}',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < kBookingSteps.length; i++)
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: i < now
                            ? TripinIcon(TI.checkCircle, size: 22, color: c.success)
                            : Center(
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(color: i == now ? c.ink : c.lineStrong, shape: BoxShape.circle),
                                ),
                              ),
                      ),
                      const SizedBox(width: T.s3),
                      Expanded(
                        child: Text(
                          i == 2 && now == 2 && (p?.aiRun ?? 0) > 0 ? '${kBookingSteps[i]} (${p!.aiRun}/3)' : kBookingSteps[i],
                          style: (i == now ? t.body2Strong : t.body2).copyWith(color: i <= now ? c.text1 : c.text3),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: T.s3),
              Text('보통 10초 안에 끝나요.', style: t.caption.copyWith(color: c.text2)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resultBody(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final p = _parse!;
    final flights = _flights;
    if (flights.isEmpty && p.stays.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: T.gutter),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TripinIcon(TI.info, size: 32, color: c.text3),
            const SizedBox(height: T.s3),
            Text('항공편이나 숙소를 찾지 못했어요', style: t.body1.copyWith(color: c.text1), textAlign: TextAlign.center),
            const SizedBox(height: T.s1),
            Text('예약 확인 글이 맞는지 보고 전체를 복사해 주세요.', style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center),
          ],
        ),
      );
    }
    String? warn(List<String> codes) {
      final out = [for (final w in codes) ?bookingWarning(w)];
      return out.isEmpty ? null : out.join(' · ');
    }

    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: T.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Text('찾은 값이 맞는지 보고 넣을 것만 골라 주세요.', style: t.body2.copyWith(color: c.text2)),
          ),
          if (flights.isNotEmpty) const SectionHeader('항공편'),
          for (final x in flights)
            _PickRow(
              key: ValueKey('pick-flight-${x.i}'),
              title: flightTitle(x.dir),
              line: bookingFlightLine(x.f, x.dir, _airports),
              note: x.ready ? warn(x.f.warnings) : '시각을 읽지 못했어요. 항공편 줄에서 직접 넣어 주세요.',
              on: x.ready && !_offFlights.contains(x.i),
              enabled: x.ready && !_saving.value,
              onTap: () => setState(() => _offFlights.contains(x.i) ? _offFlights.remove(x.i) : _offFlights.add(x.i)),
            ),
          if (p.stays.isNotEmpty) const SectionHeader('숙소'),
          for (var i = 0; i < p.stays.length; i++)
            _PickRow(
              key: ValueKey('pick-stay-$i'),
              title: p.stays[i].name ?? '이름을 읽지 못했어요',
              line: bookingStayLine(p.stays[i]),
              note: bookingStayReady(p.stays[i]) ? warn(p.stays[i].warnings) : '숙소 줄에서 직접 넣어 주세요.',
              on: bookingStayReady(p.stays[i]) && !_offStays.contains(i),
              enabled: bookingStayReady(p.stays[i]) && !_saving.value,
              onTap: () => setState(() => _offStays.contains(i) ? _offStays.remove(i) : _offStays.add(i)),
            ),
        ],
      ),
    );
  }
}

/// 고르는 줄: 체크 원 24 + 제목 body1 + 값 caption(+ 경고 caption accentText). 최소 64.
class _PickRow extends StatelessWidget {
  const _PickRow({super.key, required this.title, required this.line, this.note, required this.on, required this.enabled, required this.onTap});
  final String title;
  final String line;
  final String? note;
  final bool on;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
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
                  JaText(title, style: t.body1.copyWith(color: enabled || on ? c.text1 : c.text2), maxLines: 2),
                  Text(line, style: TripinText.tabular(t.caption.copyWith(color: c.text2)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (note != null) Text(note!, style: t.caption.copyWith(color: c.accentText), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      checked: on,
      enabled: enabled,
      label: [title, line, ?note].join(', '),
      excludeSemantics: true,
      child: enabled ? Pressable(onTap: onTap, scale: 0.98, tapHaptic: Haptic.selection, child: row) : row,
    );
  }
}
