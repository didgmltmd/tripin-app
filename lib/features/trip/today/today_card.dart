// 여행 중 모드: 일정 탭 맨 위 '오늘' 카드(여행 날짜 안이고 오늘 날짜의 일정이 있을 때만).
// - 머리: '여행 중 · {n}일차' + 오른쪽 '{done}/{total}곳 다녀왔어요'
// - 다음 정류장 이름(title2) + 안내 한 줄(today_logic.nextStop) — 누르면 그 정류장 몰입 보기
// - [길찾기](지도 앱) · [다녀왔어요](방문 체크 → 다음 정류장으로)
// - 오늘 따로 다니는 구간마다 '{끝} {장소}에서 다시 만나요' + [알림 받기]/[알림 켜짐](15분 전 기기 알림)
// - 모두 체크했으면 '오늘 일정을 다 돌았어요' + (마지막 날이면) [여행 기록 영상 만들기]
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/haptics.dart';
import '../../../platform/launcher.dart' show openDirections;
import '../../../platform/meet_alarm.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/toast.dart';
import '../../../util/clock.dart';
import '../more/recap_sheet.dart' show showRecapSheet;
import 'today_logic.dart';

const kTodayDoneText = '오늘 일정을 다 돌았어요';
const kTodayVisitedLabel = '다녀왔어요';
const kTodayDirectionsLabel = '길찾기';
const kMeetAlarmOn = '알림 켜짐';
const kMeetAlarmOff = '알림 받기';

class TodayCard extends ConsumerStatefulWidget {
  const TodayCard({super.key, required this.tripId, required this.day, required this.dayIndex, required this.lastDay, required this.onOpenStop});

  final int tripId;
  final PlanDay day;
  final int dayIndex;

  /// 여행의 마지막 날인지(다 돌았으면 기록 영상 권유)
  final bool lastDay;

  /// 정류장 번호 → 그 정류장 몰입 보기
  final void Function(int stopIndex) onOpenStop;

  @override
  ConsumerState<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends ConsumerState<TodayCard> {
  Timer? _tick;
  final ValueNotifier<bool> _busy = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    // 안내 글('12분 뒤')이 시간이 지나도 맞게 1분마다 다시 그림
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    _busy.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    _busy.removeListener(_rebuild);
    _busy.dispose();
    super.dispose();
  }

  Future<void> _visit(PlanStop s) => runAction(
        context,
        () => ref.read(actionsProvider).setVisits(widget.tripId, {s.id: 'visited'}),
        success: '${s.name} 다녀왔어요',
        busy: _busy,
      );

  Future<void> _toggleAlarm(({int splitId, DateTime at, String meetAt, String place}) a, bool on) async {
    final prefs = ref.read(prefsProvider);
    final id = meetAlarmId(a.splitId);
    if (on) {
      await meetAlarms.cancel(id);
      prefs.setMeetAlarm(a.splitId, null);
      if (mounted) setState(() {});
      toast('알림을 껐어요');
      return;
    }
    final text = meetAlarmText(a.meetAt, a.place);
    final ok = await meetAlarms.schedule((id: id, at: a.at, title: text.title, body: text.body));
    if (!mounted) return;
    if (!ok) {
      toast('알림을 켜지 못했어요. 설정에서 트리핀 알림을 켜 주세요', tone: ToastTone.error);
      return;
    }
    Haptics.light();
    prefs.setMeetAlarm(a.splitId, a.at.millisecondsSinceEpoch);
    setState(() {});
    toast('${a.meetAt} ${kMeetAlarmLead.inMinutes}분 전에 알려 드릴게요', tone: ToastTone.success);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final d = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final myVisits = {for (final p in d?.places ?? const <TripPlace>[]) p.tripPlaceId: p.myVisit};
    final now = AppClock.now();
    final next = nextStop(widget.day, myVisits, now);
    final progress = dayProgress(widget.day, myVisits);
    final alarms = meetAlarmsFor(widget.day, now);
    final prefs = ref.watch(prefsProvider);
    final busy = _busy.value;

    return Container(
      key: const ValueKey('today-card'),
      margin: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s3),
      padding: const EdgeInsets.fromLTRB(T.s4, T.s3, T.s4, T.s4),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TripinIcon(TI.route, size: 16, color: c.accentText),
              const SizedBox(width: T.s1),
              Text('$kTodayLabel · ${widget.dayIndex + 1}일차', style: t.captionStrong.copyWith(color: c.accentText)),
              const Spacer(),
              Text(
                '${progress.total}곳 중 ${progress.done}곳 다녀왔어요',
                style: TripinText.tabular(t.caption.copyWith(color: c.text2)),
              ),
            ],
          ),
          const SizedBox(height: T.s2),
          if (next == null) ...[
            Semantics(liveRegion: true, child: Text(kTodayDoneText, style: t.title2.copyWith(color: c.text1))),
            if (widget.lastDay) ...[
              const SizedBox(height: T.s3),
              TButton(
                '여행 기록 영상 만들기',
                size: TButtonSize.m,
                icon: TI.reel,
                full: true,
                onPressed: () => unawaited(showRecapSheet(context, widget.tripId)),
              ),
            ],
          ] else ...[
            Semantics(
              button: true,
              label: '${next.stop.name}, ${next.text}',
              excludeSemantics: true,
              child: Pressable(
                onTap: () => widget.onOpenStop(next.index),
                scale: 0.98,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(next.stop.name, style: t.title2.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: T.s1),
                    Text(
                      next.text,
                      style: TripinText.tabular(t.body2.copyWith(color: next.kind == NextKind.overdue ? c.text2 : c.text1)),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: T.s3),
            Row(
              children: [
                Expanded(
                  child: TButton(
                    kTodayDirectionsLabel,
                    size: TButtonSize.m,
                    tone: TButtonTone.secondary,
                    icon: TI.directions,
                    full: true,
                    onPressed: () => unawaited(openDirections(directionsTo(next.stop))),
                  ),
                ),
                const SizedBox(width: T.s2),
                Expanded(
                  child: TButton(
                    kTodayVisitedLabel,
                    size: TButtonSize.m,
                    icon: TI.checkCircle,
                    full: true,
                    loading: busy,
                    onPressed: busy ? null : () => unawaited(_visit(next.stop)),
                  ),
                ),
              ],
            ),
          ],
          for (final a in alarms) ...[
            const SizedBox(height: T.s3),
            Container(height: 1, color: c.line),
            const SizedBox(height: T.s2),
            _MeetRow(
              key: ValueKey('meet-${a.splitId}'),
              time: '${a.meetAt}에 다시 만나요',
              place: a.place,
              on: prefs.meetAlarmAt(a.splitId) == a.at.millisecondsSinceEpoch,
              onTap: (on) => unawaited(_toggleAlarm(a, on)),
            ),
          ],
        ],
      ),
    );
  }
}

/// '17:00에 다시 만나요' + 아래 만날 곳(없으면 한 줄) · 오른쪽 [알림 받기]
class _MeetRow extends StatelessWidget {
  const _MeetRow({super.key, required this.time, required this.place, required this.on, required this.onTap});
  final String time;
  final String place;
  final bool on;
  final void Function(bool on) onTap;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Row(
      children: [
        TripinIcon(TI.users, size: 16, color: c.text2),
        const SizedBox(width: T.s2),
        Expanded(
          child: Semantics(
            label: place.isEmpty ? time : '$time, $place',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(time, style: TripinText.tabular(t.body2.copyWith(color: c.text1)), maxLines: 1),
                if (place.isNotEmpty) Text(place, style: t.caption.copyWith(color: c.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
        const SizedBox(width: T.s2),
        TButton(
          on ? kMeetAlarmOn : kMeetAlarmOff,
          size: TButtonSize.s,
          tone: on ? TButtonTone.primary : TButtonTone.secondary,
          icon: TI.bell,
          onPressed: () => onTap(on),
        ),
      ],
    );
  }
}
