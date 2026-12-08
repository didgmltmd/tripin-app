// F3 릴스 옮기기(명세 §7 F3 — 웹 screens/link.tsx 순서·문구). FlowPage, 탭바 없음.
// 맨 위 닫기 줄 = F2와 같은 TopBar(close, 바탕 투명) → 보낸 릴스 부채꼴(ReelPoster s 3장, 가운데 104×185, 양옆 −8°·+8° 회전·아래 12,
// 첫 진입에 아래에서 한 장씩 120ms 간격 Springs.enter) → 프로필 줄 → 제목 → 보조 → SectionHeader '임시 보관함' →
// ListRow(ReelThumb m + 제목 + 메타) → 바닥 CtaBar. 부채꼴·행 누름 → V1 readonly.
// [옮기기] → (로그아웃이면 requireLogin(link)) → 버튼 loading + 목록 잠금 → claimLink → 성공(success 햅틱): 부채꼴 카드(최대 3)가
// 차례로(80ms) 0.3배로 작아지며 화면 왼쪽 아래(알약의 '장소' 탭 자리: x 16 + 71, y = 알약 가운데)로 호를 그리며 날아감(450ms, FlightHost)
// → showDone(linked, base: '/places'). 400 {status} → 그 상태 화면(X linkExpired·linkUsed·linkInvalid). 그 밖 실패: 토스트 + error.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/status_copy.dart';
import '../../data/api/api_error.dart';
import '../../data/api/endpoints.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/reel/reel_thumb.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/top_bar.dart';
import '../../util/format.dart';
import '../auth/require_login.dart';
import '../done/done_route.dart';
import '../entry/timeline.dart';
import '../join/join_screen.dart' show closeFlow;
import '../status/status_screen.dart';
import '../viewer/open_viewer.dart';

const String kLinkProfileSub = '인스타 DM으로 보낸 릴스';
const String kLinkScreenSub = '한 번 연결하면 다음부터는 DM만 보내도 바로 저장돼요.';
const String kLinkSection = '임시 보관함';

String linkTitle(int n) => n > 0 ? '보낸 릴스 $n개를 내 장소로 옮길까요?' : '인스타 계정을 연결할까요?';

/// [옮기기] 글자(웹 그대로 — 닉네임 + '님 ' + …)
String linkAction({required String? nickname, required int n}) =>
    nickname != null ? '$nickname님 ${n > 0 ? '계정으로 옮기기' : '계정에 연결하기'}' : (n > 0 ? '로그인하고 옮기기' : '로그인하고 연결하기');

String linkRowMeta(Save s) => s.place.status == PlaceStatus.analyzing ? '장소 찾는 중' : cardMeta(s);

StatusKind? linkStatusKind(String status) => switch (status) {
  'expired' => StatusKind.linkExpired,
  'used' => StatusKind.linkUsed,
  'invalid' => StatusKind.linkInvalid,
  _ => null,
};

/// 부채꼴: 가운데 카드 104×185, 양옆 −8°·+8°, 아래 12, 가로 간격 64
abstract final class LinkFan {
  static const Size card = Size(104, 185);
  static const double step = 64, tilt = 8, sag = 12;
  static const double height = 185 + 12 + 16;
  static const Duration stagger = Duration(milliseconds: 120);

  /// 옮기기 비행: 450ms, 80ms 간격, 0.3배
  static const Duration fly = Duration(milliseconds: 450), flyStagger = Duration(milliseconds: 80);
  static const double flyScale = 0.3;
}

class LinkScreen extends ConsumerStatefulWidget {
  const LinkScreen({super.key, required this.token});

  /// 링크 토큰(`/link?t=`)
  final String token;

  @override
  ConsumerState<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends ConsumerState<LinkScreen> {
  LinkInfo? _data;
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  bool _skeleton = false;
  bool? _play;

  /// claim이 400 {status}로 끝나 바뀐 상태 화면
  StatusKind? _closed;

  /// 날아간 카드(자리에서 숨김)
  bool _flying = false;
  final List<GlobalKey> _cardKeys = [GlobalKey(), GlobalKey(), GlobalKey()];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (widget.token.isEmpty) {
      setState(() {
        _data = const LinkInvalid();
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiProvider).getLink(widget.token);
      if (!mounted) return;
      setState(() {
        _data = r;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted || isQuietError(e)) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _open(List<Save> saves, int i, GlobalKey? key) {
    if (_busy) return;
    final box = key?.currentContext?.findRenderObject();
    final rect = box is RenderBox && box.attached && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    unawaited(
      openViewer(
        context,
        readonlyViewerContext(saves: saves),
        initialIndex: i,
        sourceRect: rect,
      ),
    );
  }

  Future<void> _claim(LinkValid valid) async {
    if (_busy) return;
    if (ref.read(sessionProvider).user == null) {
      final u = await requireLogin(context, LoginReason.link);
      if (u == null || !mounted) return;
    }
    setState(() => _busy = true);
    ClaimResult r;
    try {
      r = await ref.read(actionsProvider).claimLink(widget.token);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      reportActionError(e);
      return;
    }
    if (!mounted) return;
    final ClaimOk ok;
    switch (r) {
      case ClaimFail(:final status):
        setState(() {
          _busy = false;
          _closed = linkStatusKind(status);
        });
        return;
      case ClaimOk():
        ok = r;
    }
    Haptics.success();
    await _flyAway(math.min(valid.saves.length, 3));
    if (!mounted) return;
    unawaited(
      showDone(
        context,
        DoneState.linked(username: ok.username ?? valid.username, moved: ok.moved, saveIds: [for (final s in valid.saves.take(6)) s.id]),
        base: '/places',
      ),
    );
  }

  /// 부채꼴 카드가 차례로 작아지며 '장소' 탭 자리로 날아감
  Future<void> _flyAway(int n) async {
    final host = FlightHost.current;
    final data = _data;
    if (host == null || n == 0 || data is! LinkValid || reduceMotion(context)) return;
    final hostBox = host.context.findRenderObject();
    Rect local(Rect r) => hostBox is RenderBox && hostBox.attached ? hostBox.globalToLocal(r.topLeft) & r.size : r;
    final pill = T.pillRect(context);
    final target = local(Rect.fromCenter(center: Offset(16 + 71, pill.center.dy), width: 0, height: 0)).center;
    final flights = <Future<void>>[];
    final rects = <int, Rect>{};
    for (var i = 0; i < n; i++) {
      final box = _cardKeys[i].currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) rects[i] = local(box.localToGlobal(Offset.zero) & box.size);
    }
    if (rects.isEmpty) return;
    setState(() => _flying = true);
    final order = rects.keys.toList();
    for (var k = 0; k < order.length; k++) {
      final i = order[k];
      final from = rects[i]!;
      final save = data.saves[i];
      final angle = _fanAngle(i, n) * math.pi / 180;
      final delay = LinkFan.flyStagger * k;
      Future<void> launch() {
        if (!mounted) return Future<void>.value();
        return host.launch(
          Flight(
            kind: 'link-card-$i',
            duration: LinkFan.fly,
            builder: (context, t) {
              final e = Ease.inOut.transform(t);
              final a = from.center;
              final cx = (a.dx + target.dx) / 2 - 40;
              final cy = math.min(a.dy, target.dy) - 40;
              final u = 1 - e;
              final p = Offset(u * u * a.dx + 2 * u * e * cx + e * e * target.dx, u * u * a.dy + 2 * u * e * cy + e * e * target.dy);
              final s = 1 - (1 - LinkFan.flyScale) * e;
              final o = t < 0.8 ? 1.0 : (1 - (t - 0.8) / 0.2);
              return Positioned(
                left: p.dx - from.width / 2,
                top: p.dy - from.height / 2,
                width: from.width,
                height: from.height,
                child: Opacity(
                  opacity: o.clamp(0.0, 1.0),
                  child: Transform.rotate(
                    angle: angle * (1 - e),
                    child: Transform.scale(
                      scale: s,
                      child: ReelPoster(save: save, size: ReelSize.s),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      }

      flights.add(k == 0 ? launch() : Future<void>.delayed(delay, launch));
    }
    await Future.wait(flights);
  }

  static double _fanAngle(int i, int n) {
    if (n <= 1) return 0;
    final k = i - (n - 1) / 2;
    return k / ((n - 1) / 2) * LinkFan.tilt;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final user = ref.watch(sessionProvider.select((s) => s.user));
    final loggedIn = user != null;
    final data = _data;
    final err = _error;
    if (_closed case final k?) return StatusScreen(kind: k);
    if (err != null && data == null) {
      return StatusScreen(kind: isApiError(err, ApiCode.offline) ? StatusKind.offline : StatusKind.server, onRetry: _load);
    }
    if (data is LinkClosed) return StatusScreen(kind: linkStatusKind(data.status) ?? StatusKind.linkInvalid);
    if (data is LinkInvalid) return const StatusScreen(kind: StatusKind.linkInvalid);
    final valid = data is LinkValid ? data : null;
    if (valid != null && _play == null) _play = !_skeleton && !reduceMotion(context);
    final play = _play ?? false;
    final saves = valid?.saves ?? const <Save>[];
    final n = saves.length;
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          TopBar(
            leading: TopLeading.close,
            backgroundOpacity: 0,
            onLeading: () => closeFlow(context, loggedIn: loggedIn),
          ),
          Expanded(
            child: DelayedSkeleton(
              loading: _loading && valid == null,
              onSkeletonShown: () => _skeleton = true,
              skeleton: const _LinkSkeleton(),
              child: valid == null
                  ? const SizedBox.shrink()
                  : IgnorePointer(
                      ignoring: _busy,
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: T.s6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (n > 0)
                              Semantics(
                                label: '보낸 릴스 $n개',
                                image: true,
                                child: SizedBox(
                                  height: LinkFan.height,
                                  child: _ReelFan(
                                    saves: saves.take(3).toList(),
                                    keys: _cardKeys,
                                    play: play,
                                    hidden: _flying,
                                    onTap: (i) => _open(saves, i, _cardKeys[i]),
                                  ),
                                ),
                              ),
                            const SizedBox(height: T.s4),
                            RiseIn(
                              play: play,
                              delay: const Duration(milliseconds: 120),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                                child: Row(
                                  children: [
                                    IgAvatar(username: valid.username, size: 48),
                                    const SizedBox(width: T.s3),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            igName(valid.username),
                                            style: t.body1.copyWith(color: c.text1, fontWeight: FontWeight.w700),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(kLinkProfileSub, style: t.caption.copyWith(color: c.text2)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: T.s5),
                            RiseIn(
                              play: play,
                              delay: const Duration(milliseconds: 180),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                                child: Semantics(
                                  header: true,
                                  child: Text(TripinText.keepAll(linkTitle(n)), style: t.title1.copyWith(color: c.text1)),
                                ),
                              ),
                            ),
                            const SizedBox(height: T.s2),
                            RiseIn(
                              play: play,
                              delay: const Duration(milliseconds: 240),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: T.gutter),
                                child: Text(TripinText.keepAll(kLinkScreenSub), style: t.body2.copyWith(color: c.text2)),
                              ),
                            ),
                            if (n > 0) ...[
                              const SizedBox(height: T.s6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SectionHeader(kLinkSection),
                                  for (var i = 0; i < n; i++)
                                    ListRow(
                                      leading: ReelThumb(save: saves[i], size: ThumbSize.m),
                                      title: saves[i].title,
                                      meta: linkRowMeta(saves[i]),
                                      ugcTitle: true,
                                      trailing: TripinIcon(TI.chevronRight, size: 20, color: c.text3),
                                      onTap: () => _open(saves, i, null),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          CtaBar(
            children: [
              TButton(
                linkAction(nickname: user?.nickname, n: n),
                full: true,
                loading: _busy,
                onPressed: valid == null ? null : () => _claim(valid),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 보낸 릴스 부채꼴(최대 3장, 가운데가 맨 앞). 첫 진입에 아래에서 한 장씩 펼쳐짐.
class _ReelFan extends StatefulWidget {
  const _ReelFan({required this.saves, required this.keys, required this.play, required this.hidden, required this.onTap});
  final List<Save> saves;
  final List<GlobalKey> keys;
  final bool play;
  final bool hidden;
  final ValueChanged<int> onTap;

  @override
  State<_ReelFan> createState() => _ReelFanState();
}

class _ReelFanState extends State<_ReelFan> with SingleTickerProviderStateMixin {
  static final _enter = SpringCurve(Springs.enter);
  late final AnimationController _c = timelineController(this, LinkFan.stagger * 2 + _enter.duration, value: widget.play ? 0 : 1);

  @override
  void initState() {
    super.initState();
    if (widget.play) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.saves.length;
    // 가운데가 맨 앞: 바깥부터 그림
    final order = [for (var i = 0; i < n; i++) i]..sort((a, b) => (b - (n - 1) / 2).abs().compareTo((a - (n - 1) / 2).abs()));
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final line = Timeline(_c.value, _c.duration!.inMilliseconds.toDouble());
        return Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            for (final i in order)
              Builder(
                builder: (context) {
                  final k = n <= 1 ? 0.0 : i - (n - 1) / 2;
                  final d = LinkFan.stagger.inMilliseconds * i.toDouble();
                  final p = line.spring(d, _enter);
                  final o = line.seg(d, 150);
                  final angle = (n <= 1 ? 0.0 : k / ((n - 1) / 2) * LinkFan.tilt) * math.pi / 180;
                  return Positioned(
                    top: 0,
                    child: Opacity(
                      opacity: widget.hidden ? 0 : o,
                      child: Transform.translate(
                        offset: Offset(k * LinkFan.step * p, (k.abs() * LinkFan.sag) * p + 80 * (1 - p)),
                        child: Transform.rotate(
                          angle: angle * p,
                          child: Pressable(
                            onTap: () => widget.onTap(i),
                            semanticsLabel: widget.saves[i].title,
                            child: KeyedSubtree(
                              key: widget.keys[i],
                              child: ReelPoster(save: widget.saves[i], size: ReelSize.s),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _LinkSkeleton extends StatelessWidget {
  const _LinkSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return SkeletonScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: LinkFan.height + T.s4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Row(
              children: [
                const SkBox(w: 48, h: 48, r: T.rFull),
                const SizedBox(width: T.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [SkLine(t.body1, widthFactor: 0.4), SkLine(t.caption, widthFactor: 0.5)],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: T.s5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Column(children: [SkLine(t.title1, widthFactor: 0.9), SkLine(t.title1, widthFactor: 0.6)]),
          ),
          const SizedBox(height: T.s6),
          const SkRows(3, thumb: true),
        ],
      ),
    );
  }
}
