// 여행 기록 영상(여행 메뉴 '여행 기록 영상', 마지막 날 '오늘' 카드). 서버가 다녀온 곳(없으면 담은 곳)의 릴스 영상을
// 몇 초씩 이어 붙인 세로 mp4 하나를 만든다(소리 없음 — 릴스 음원은 남의 것이 많다).
// - 없음·실패: 설명 + '릴스 영상 {n}개로 만들어요 · 약 {초}초'(모자라면 '{최소}개 이상 담기면…') + 바닥 [영상 만들기]
// - 만드는 중: 9:16 자리 + 기다림 점 + '닫아도 계속 만들어요' — 3초마다 다시 받는다
// - 다 됨: 9:16 영상이 자동 반복 재생(소리 없음) + '{n}곳 · {초}초' + 바닥 [저장·공유하기](공유 시트 — 동영상 저장·인스타·카톡)
//   재료가 바뀌었으면(stale) [다시 만들기]도.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/api/api_error.dart';
import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/share.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/reel/reel_playback.dart';
import '../../../ui/reel/reel_video_store.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/cta_bar.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../ui/widgets/toast.dart';

const kRecapTitle = '여행 기록 영상';
const kRecapIntro = '다녀온 곳의 릴스를 몇 초씩 이어 붙여 영상 하나로 만들어요. 다녀온 곳 체크가 없으면 담은 곳으로 만들어요. 소리는 넣지 않아요.';
const kRecapMakingText = '영상을 만드는 중이에요';
const kRecapMakingSub = '1분쯤 걸려요. 닫아도 계속 만들어요.';
const kRecapMakeLabel = '영상 만들기';
const kRecapShareLabel = '저장·공유하기';
const kRecapRemakeLabel = '다시 만들기';

/// 만드는 중일 때 다시 받는 간격
const kRecapPoll = Duration(seconds: 3);

/// 한 영상에서 쓰는 초(서버 CLIP_SEC)와 최대 개수(서버 MAX_CLIPS) — 미리 보기 글자에만
const kRecapClipSec = 3;
const kRecapMaxClips = 12;

/// 만들기 전 안내 한 줄
String recapPlanText(RecapInfo r) {
  if (!r.canMake) return '릴스 영상이 ${r.minClips}개 이상 담기면 만들 수 있어요(지금 ${r.clips}개)';
  final n = math.min(r.clips, kRecapMaxClips);
  return '릴스 영상 $n개로 만들어요 · 약 ${n * kRecapClipSec}초';
}

/// 다 만든 영상 한 줄
String recapDoneText(RecapInfo r) {
  final sec = r.seconds;
  return ['${r.usedClips}곳', if (sec != null) '${sec.round()}초', '소리 없음'].join(' · ');
}

Future<void> showRecapSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.9),
      semanticsLabel: kRecapTitle,
      builder: (context) => _RecapSheet(tripId: tripId),
    );

class _RecapSheet extends ConsumerStatefulWidget {
  const _RecapSheet({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_RecapSheet> createState() => _RecapSheetState();
}

class _RecapSheetState extends ConsumerState<_RecapSheet> {
  Timer? _poll;
  ReelPlayback? _playback;
  String? _playing;
  bool _starting = false;
  bool _sharing = false;
  final GlobalKey _shareKey = GlobalKey(debugLabel: 'recapShare');

  @override
  void dispose() {
    _poll?.cancel();
    _playback?.removeListener(_onPlayback);
    _playback?.dispose();
    super.dispose();
  }

  void _onPlayback() {
    if (mounted) setState(() {});
  }

  /// 만드는 중이면 kRecapPoll마다 다시 받고, 아니면 멈춘다(빌드 뒤에 정함)
  void _syncPoll(bool making) {
    if (making) {
      _poll ??= Timer.periodic(kRecapPoll, (_) {
        if (mounted) ref.invalidate(recapProvider(widget.tripId));
      });
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _syncPlayback(String? url) {
    if (url == _playing) return;
    _playback?.removeListener(_onPlayback);
    _playback?.dispose();
    _playback = null;
    _playing = url;
    if (url == null) return;
    final p = ReelPlayback(url)..addListener(_onPlayback);
    p.setVisible(true);
    _playback = p;
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await ref.read(actionsProvider).startRecap(widget.tripId);
    } on ApiError catch (e) {
      reportActionError(e);
    }
    if (mounted) setState(() => _starting = false);
  }

  Rect? _rect() {
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _share(String url) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final file = await ReelVideoStore.file(url);
      final d = ref.read(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
      final status = await shareFile(path: file.path, mimeType: 'video/mp4', subject: d?.trip.title ?? kRecapTitle, origin: _rect());
      if (status == null) toast('공유 시트를 열지 못했어요', tone: ToastTone.error);
    } on Object {
      toast('영상을 받지 못했어요. 잠시 뒤 다시 해 주세요', tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = ref.watch(recapProvider(widget.tripId));
    final r = res.valueOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncPoll(r?.making ?? false);
    });
    _syncPlayback(r != null && r.ready ? r.videoUrl : null);

    final Widget body;
    Widget? footer;
    if (r == null) {
      body = res.hasError
          ? ErrorView(res.error!, retry: () => ref.invalidate(recapProvider(widget.tripId)))
          : const SkeletonScope(child: Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: Column(children: [SkBox(h: 48), SizedBox(height: T.s4), SkBox(h: 320)])));
    } else {
      body = _Body(info: r, playback: _playback);
      final making = r.making || _starting;
      footer = CtaBar(
        children: [
          if (r.ready) ...[
            // 재료가 바뀌었으면 왼쪽에 [다시 만들기](CtaBar가 둘을 나란히 놓는다)
            if (r.stale)
              TButton(kRecapRemakeLabel, tone: TButtonTone.secondary, full: true, loading: _starting, onPressed: making ? null : () => unawaited(_start())),
            KeyedSubtree(
              key: _shareKey,
              child: TButton(kRecapShareLabel, icon: TI.share, full: true, loading: _sharing, onPressed: _sharing ? null : () => unawaited(_share(r.videoUrl!))),
            ),
          ] else
            TButton(
              kRecapMakeLabel,
              icon: TI.reel,
              full: true,
              loading: making,
              onPressed: making || !r.canMake ? null : () => unawaited(_start()),
            ),
        ],
      );
    }
    return AppSheetBody(title: kRecapTitle, scrollBody: false, body: (_) => body, footer: footer);
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.info, required this.playback});
  final RecapInfo info;
  final ReelPlayback? playback;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final player = playback?.player;
    final Widget frame;
    if (info.ready) {
      frame = player == null
          ? Center(child: WaitDots(color: c.onViewer2))
          : ReelVideoView(player);
    } else if (info.making) {
      frame = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          WaitDots(color: c.onViewer2),
          const SizedBox(height: T.s3),
          Text(kRecapMakingText, style: t.body2Strong.copyWith(color: c.onViewer2)),
          const SizedBox(height: T.s1),
          Text(kRecapMakingSub, style: t.caption.copyWith(color: c.onViewer2), textAlign: TextAlign.center),
        ],
      );
    } else {
      frame = Center(child: TripinIcon(TI.reel, size: 40, color: c.onViewer2));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            info.ready ? recapDoneText(info) : kRecapIntro,
            style: t.body2.copyWith(color: c.text2),
            maxLines: 3,
          ),
          const SizedBox(height: T.s4),
          // 9:16 상자: 남은 높이에 맞춰 가운데
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: Semantics(
                  label: info.ready ? '$kRecapTitle, ${recapDoneText(info)}' : kRecapTitle,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(T.rReel),
                    child: Container(key: const ValueKey('recap-frame'), color: c.viewerBg, child: frame),
                  ),
                ),
              ),
            ),
          ),
          if (!info.ready && !info.making) ...[
            const SizedBox(height: T.s3),
            Semantics(
              liveRegion: true,
              child: Text(
                info.status == 'failed' ? '지난번에 만들지 못했어요. 다시 해 볼까요? · ${recapPlanText(info)}' : recapPlanText(info),
                style: TripinText.tabular(t.caption.copyWith(color: info.canMake ? c.text2 : c.text3)),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: T.s3),
        ],
      ),
    );
  }
}
