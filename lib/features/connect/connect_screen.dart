// F4 인스타 연결(명세 §7 F4 — 웹 screens/connect.tsx 문구·규칙). coveredCupertinoPage, 탭바 없음.
//  47  (←) TopBar(뒤로) — 오프라인 띠는 이 줄 아래
//  111 제목 title1('인스타 계정을 연결해요' / 들어올 때 연결이 있으면 '다른 인스타 계정을 연결해요')
//  153 안내 body2 text2(copy/connect_copy.dart): 계정을 알면 "'DM 보내러 가기'를 누르면 인스타가 열려요. @계정의 안내대로 하면 연결돼요"
//      + 아래 caption '안 열리면 아래 코드를 DM으로 보내도 돼요', 모르면 '{accountTo} 아래 코드를 DM으로 보내고, 안내대로 하면 연결돼요' 한 줄
//      — 지금(ig.me ?ref= 링크로 바로 연결)과 백엔드 #85 뒤(DM의 [연결하기]를 눌러야 연결) 둘 다에 맞음.
//      · '지금 {@아이디}이 연결돼 있어요'(연결 있을 때만)
//  223 'TRIP-' captionStrong text2 · 245 코드 칸 4(76) · 337 남은 시간 ProgressRoute + 'm:ss 남음' · 377 점 세 개 + '연결을 기다리고 있어요'
//  바닥 CtaBar: 계정을 알면 [코드 복사](보조) + [DM 보내러 가기](주), 모르면 [코드 복사] 하나. from=start면 아래 '나중에 할게요'(44).
// 코드 재사용(웹 그대로, 저장소만 prefs tripin.connectCode): 같은 사용자 + 남은 시간 60초 넘음 + 그리기 전에 상태 한 번 확인해 pending일 때만.
//   linked면 연결 완료, 그 밖이면 지우고 새로 발급. from=start인데 이미 연결이 있으면 코드를 만들지 않고 pop(→ /places).
// 2초 PollTask(+ 앱이 앞으로 오는 순간 즉시 — 폴러 setForeground): pending 그대로 / linked → 세션 다시 확인 → SM16 끝 → 완료 connected
//   / expired(또는 타이머 0) → 칸 흐림 + '코드 시간이 지났어요' + [새 코드 받기] + warning(보고 있을 때만), 폴링 멈춤
//   / invalid → 저장 지우고 같은 모양 '다른 곳에서 새 코드를 받았어요'.
// SM16: [DM 보내러 가기] = 복사(light) → 150ms에 인스타 열기, 종이비행기 24는 버튼에서 오른쪽 위 화면 밖으로(500ms, 꼬리 점선).
//   돌아와 linked: 비행기가 오른쪽 위에서 날아와 코드 칸 위에 앉음(500ms) → 칸이 오른쪽부터 빈 칸으로 접힘(80ms 간격)
//   → 그 자리 가운데 도장 96 쾅(heavy + 80ms success) → 600ms 뒤 완료 connected(도장이 같은 자리에서 이어짐).
// 인스타 되찾기(백엔드 #86): 상태가 linked + recovered면 서버가 이 기기 세션을 그 인스타의 예전 계정으로 옮긴 것 —
//   actions.adoptSession(세션 다시 확인 → 계정이 바뀌면 캐시·위치 찾기 비우고 보이는 자원 다시 받기) → 토스트 '예전 계정 ○○님으로 돌아왔어요'
//   + success → /places(완료 화면 없이 — 연결이 아니라 계정이 바뀐 것이라서).
// 찾기 모드(from=recover — 로그인 시트 '인스타로 찾기'): 제목·안내가 찾기 글, 주 버튼 [인스타 DM 열기] = 복사 → ref 없는 DM 열기
//   (서버 되찾기는 코드를 글로 보낼 때만 열림). ←·'나중에 할게요'는 from=start와 같음.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../copy/connect_copy.dart';
import '../../copy/copy.dart';
import '../../data/api/api_client.dart';
import '../../data/api/endpoints.dart';
import '../../data/models/models.dart' show User;
import '../../data/poll/poll_scope.dart';
import '../../copy/social_copy.dart' show kRecoveredGenericText, recoveredText;
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/launcher.dart';
import '../../platform/share.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/paper_plane.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/progress_route.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';
import '../../ui/widgets/top_bar.dart';
import '../../util/clock.dart';
import '../../util/format.dart';
import '../../util/prefs.dart';
import '../done/done_route.dart';
import '../done/done_scene.dart';
import '../entry/timeline.dart';
import '../place/open_link.dart' show cleanAccount, dmUrl;
import 'code_cells.dart';

export '../../copy/connect_copy.dart';

/// 서버 연결 코드 유효 시간(백엔드 CONNECT_CODE_TTL 10분) — 남은 시간 막대의 전체 길이
const int kConnectTtlMs = 10 * 60 * 1000;

/// 다시 쓸 수 있는 코드의 최소 남은 시간
const int kConnectReuseMs = 60 * 1000;

const String kConnectTitle = '인스타 계정을 연결해요';
const String kConnectTitleMore = '다른 인스타 계정을 연결해요';
const String kConnectWaiting = '연결을 기다리고 있어요';
const String kConnectExpired = '코드 시간이 지났어요';
const String kConnectInvalid = '다른 곳에서 새 코드를 받았어요';
const String kConnectIssueFail = '코드를 만들지 못했어요';
const String kConnectCopied = '코드를 복사했어요';
const String kConnectCopy = '코드 복사';
const String kConnectRenew = '새 코드 받기';
const String kConnectLater = '나중에 할게요';
const String kConnectPrefix = 'TRIP-';

/// '지금 @jiwoo.trip이 연결돼 있어요'(여럿이면 ' 외 n개')
String? connectLinkedLine(List<String?> usernames) {
  if (usernames.isEmpty) return null;
  final word = igName(usernames.first) + (usernames.length > 1 ? ' 외 ${usernames.length - 1}개' : '');
  return '지금 ${josa(word, JosaPair.iGa)} 연결돼 있어요';
}

/// 'm:ss 남음'
String connectLeftText(int ms) {
  final s = math.max(0, (ms / 1000).ceil());
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')} 남음';
}

enum ConnectPhase { pending, expired, invalid }

/// SM16 박자
abstract final class Sm16 {
  static const openDelay = Duration(milliseconds: 150), plane = Duration(milliseconds: 500), toDone = Duration(milliseconds: 600);
  static const double planeSize = 24;
}

class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key, this.fromStart = false, this.recover = false});

  /// 가입 직후(`/connect?from=start`·`from=recover`) — ←·가장자리 = /places
  final bool fromStart;

  /// 찾기 모드(`/connect?from=recover`): 코드를 글로 보내 예전 계정을 되찾는 안내
  final bool recover;

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> with TickerProviderStateMixin {
  ConnectCodeMemo? _code;
  Object? _error;
  ConnectPhase _phase = ConnectPhase.pending;
  int _now = AppClock.nowMs();
  int _attempt = 0;
  bool _copyFailed = false;
  bool _finished = false;
  bool _skip = false;
  bool _roll = false;
  bool _stamp = false;
  late final List<String?> _initialLinks;
  Timer? _tick;
  Timer? _haptic;
  final _press = ValueNotifier<int>(0);
  final _cellsKey = GlobalKey();
  final _dmKey = GlobalKey();
  final _stampKey = GlobalKey();
  late final AnimationController _fold;

  @override
  void initState() {
    super.initState();
    _fold = timelineController(this, CodeCellsLayout.foldTotal);
    final s = ref.read(sessionProvider);
    _initialLinks = [for (final l in s.links) l.username];
    // 가입 직후인데 이미 연결이 있으면 코드를 만들지 않고 돌아감(→ /places)
    if (widget.fromStart && s.links.isNotEmpty) {
      _skip = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _leave();
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _roll = !reduceMotion(context);
      unawaited(_obtain());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _haptic?.cancel();
    _press.dispose();
    _fold.dispose();
    super.dispose();
  }

  Prefs get _prefs => ref.read(prefsProvider);
  ApiClient get _api => ref.read(apiProvider);

  /// ←·가장자리·'나중에 할게요'
  void _leave() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/places');
    }
  }

  /// 쓸 코드를 얻는다: 남은 코드를 확인해 다시 쓰거나, 새로 발급해 남긴다.
  Future<void> _obtain() async {
    final attempt = _attempt;
    final userId = ref.read(sessionProvider).user?.id;
    if (userId == null) return;
    setState(() {
      _error = null;
      _code = null;
      _phase = ConnectPhase.pending;
    });
    try {
      final saved = _prefs.connectCode;
      if (saved != null && saved.userId == userId && saved.expiresAt - AppClock.nowMs() > kConnectReuseMs) {
        try {
          final st = await _api.connectStatus(saved.code, auth: ApiAuth.none);
          if (!mounted || attempt != _attempt) return;
          if (st.status == 'pending') {
            _show(saved);
            return;
          }
          if (st.status == 'linked') {
            _prefs.connectCode = null;
            await _finishLinked(st.username, withCells: false, recovered: st.recovered, recoveredUserId: st.recoveredUserId);
            return;
          }
        } on ApiError catch (e) {
          // 오프라인이면 새로 만들 수도 없으니 그대로 알린다. 그 밖(401·서버)은 새로 발급해 본다
          if (isApiError(e, ApiCode.offline)) rethrow;
        }
      }
      if (saved != null) _prefs.connectCode = null;
      final r = await _api.issueConnectCode();
      if (!mounted || attempt != _attempt) return;
      final memo = ConnectCodeMemo(userId: userId, code: r.code, expiresAt: r.expiresAt, account: r.account, deepLink: r.deepLink);
      _prefs.connectCode = memo;
      _show(memo);
    } on ApiError catch (e) {
      if (!mounted || attempt != _attempt || isQuietError(e)) return;
      setState(() => _error = e);
    }
  }

  void _show(ConnectCodeMemo memo) {
    setState(() {
      _code = memo;
      _phase = ConnectPhase.pending;
      _now = AppClock.nowMs();
    });
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    if (!mounted) return;
    final code = _code;
    if (code == null || _phase != ConnectPhase.pending || _finished) {
      _tick?.cancel();
      return;
    }
    final now = AppClock.nowMs();
    setState(() => _now = now);
    if (code.expiresAt <= now) _closeCode(ConnectPhase.expired);
  }

  /// 만료·무효: 같은 자리에서 흐려지고 폴링 멈춤. 만료는 보고 있을 때만 warning.
  void _closeCode(ConnectPhase phase) {
    if (_phase != ConnectPhase.pending) return;
    _prefs.connectCode = null;
    _tick?.cancel();
    setState(() => _phase = phase);
    final visible = TickerMode.valuesOf(context).enabled && WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused;
    if (phase == ConnectPhase.expired && visible) Haptics.warning();
  }

  Future<void> _poll(CancelToken cancel) async {
    final code = _code;
    if (code == null || _finished || _phase != ConnectPhase.pending) return;
    final st = await _api.connectStatus(code.code, cancel: cancel, auth: ApiAuth.none);
    if (!mounted || _finished || !identical(code, _code)) return;
    switch (st.status) {
      case 'linked':
        _prefs.connectCode = null;
        await _finishLinked(st.username, withCells: true, recovered: st.recovered, recoveredUserId: st.recoveredUserId);
      case 'expired':
        _closeCode(ConnectPhase.expired);
      case 'invalid':
        _closeCode(ConnectPhase.invalid);
    }
  }

  void _renew() {
    _prefs.connectCode = null;
    _attempt++;
    setState(() {
      _copyFailed = false;
      _roll = !reduceMotion(context);
    });
    unawaited(_obtain());
  }

  /// 코드 복사(칸 눌림 + 토스트 + light). 막히면 칸 글자를 고를 수 있게.
  Future<bool> _copy() async {
    final code = _code;
    if (code == null) return false;
    if (!await copyText(code.code)) {
      if (mounted) setState(() => _copyFailed = true);
      return false;
    }
    if (!mounted) return false;
    setState(() => _copyFailed = false);
    _press.value++;
    Haptics.light();
    toast(kConnectCopied, tone: ToastTone.success);
    return true;
  }

  /// [DM 보내러 가기]: 복사 → 150ms에 인스타 열기(종이비행기는 그와 함께 버튼에서 오른쪽 위 화면 밖으로)
  Future<void> _sendDm() async {
    final code = _code;
    if (code == null) return;
    await _copy();
    if (!mounted) return;
    _planeOut();
    // 찾기 모드: ref 없는 DM(코드를 글로 보내야 되찾기가 열림). 보통: 서버가 준 ig.me ?ref= 링크
    final account = cleanAccount(code.account);
    final link = widget.recover ? (account == null ? null : dmUrl(account)) : code.deepLink;
    if (link == null) return;
    await Future<void>.delayed(Sm16.openDelay);
    await openInstagram(link); // 못 열면 '인스타를 열지 못했어요'(공용 launcher)
  }

  Offset _local(FlightHostState host, Offset g) {
    final box = host.context.findRenderObject();
    return box is RenderBox && box.attached ? box.globalToLocal(g) : g;
  }

  Rect? _rectOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// 종이비행기가 버튼 가운데에서 오른쪽 위 화면 밖으로(500ms Ease.inOut, 꼬리 점선)
  void _planeOut() {
    final host = FlightHost.current;
    final from = _rectOf(_dmKey)?.center;
    if (host == null || from == null || reduceMotion(context)) return;
    final size = MediaQuery.sizeOf(context);
    final a = _local(host, from);
    final b = _local(host, Offset(size.width + 40, -40));
    final mid = Offset((a.dx + b.dx) / 2 + 40, (a.dy + b.dy) / 2 + 60);
    unawaited(
      host.launch(
        Flight(
          kind: 'plane',
          duration: Sm16.plane,
          builder: (context, t) => Positioned.fill(
            child: PaperPlane(points: [a, mid, b], progress: t, size: Sm16.planeSize, trail: true),
          ),
        ),
      ),
    );
  }

  /// 돌아와 linked: 비행기가 오른쪽 위에서 날아와 코드 칸 위에 앉음(500ms)
  Future<void> _planeIn() async {
    final host = FlightHost.current;
    final cells = _rectOf(_cellsKey);
    if (host == null || cells == null || reduceMotion(context)) return;
    final size = MediaQuery.sizeOf(context);
    final a = _local(host, Offset(size.width + 40, cells.top - 120));
    final b = _local(host, Offset(cells.center.dx, cells.top - 14));
    final mid = Offset((a.dx + b.dx) / 2, a.dy - 30);
    await host.launch(
      Flight(
        kind: 'plane',
        duration: Sm16.plane,
        builder: (context, t) => Positioned.fill(
          child: PaperPlane(points: [a, mid, b], progress: t, size: Sm16.planeSize, trail: true),
        ),
      ),
    );
  }

  /// 연결 완료: 세션 다시 확인 → SM16 끝(비행기 → 칸 접힘 → 도장) → 600ms 뒤 완료 connected
  Future<void> _finishLinked(String? username, {required bool withCells, bool recovered = false, int? recoveredUserId}) async {
    if (_finished) return;
    _finished = true;
    _linkedName = username;
    _tick?.cancel();
    // 세션 다시 확인(되찾기면 계정이 바뀜 → 옛 계정 캐시를 비우고 보이는 자원을 예전 계정 것으로 다시 받음)
    await ref.read(actionsProvider).adoptSession();
    unawaited(ref.read(cacheProvider).invalidate(ResKey.saves));
    if (!mounted) return;
    if (recovered) {
      // 다시 확인한 세션이 정말 되찾은 계정인지 대조(확인이 실패하면 아직 새 빈 계정 이름이 남아 있다) — 다르면 한 번 더, 그래도 다르면 이름 없이
      User? me() => ref.read(sessionProvider).user;
      if (recoveredUserId != null && me()?.id != recoveredUserId) await ref.read(actionsProvider).adoptSession();
      if (!mounted) return;
      final u = me();
      final sure = recoveredUserId != null && u != null && u.id == recoveredUserId;
      toast(sure ? recoveredText(u.nickname) : kRecoveredGenericText, tone: ToastTone.success);
      Haptics.success();
      GoRouter.of(context).go('/places');
      return;
    }
    if (withCells && _code != null) {
      await _planeIn();
      if (!mounted) return;
      if (!reduceMotion(context)) setState(() => _planeSat = true);
      if (reduceMotion(context)) {
        _fold.value = 1;
      } else {
        await _fold.forward(from: 0);
      }
      if (!mounted) return;
      final touched = Completer<void>();
      setState(() => _stamp = true);
      _stampTouched = () {
        if (mounted) setState(() => _stampHit = true);
        _haptic = stampHaptics();
        if (!touched.isCompleted) touched.complete();
      };
      if (reduceMotion(context)) {
        _stampTouched?.call();
      }
      await touched.future.timeout(const Duration(seconds: 1), onTimeout: () {});
      await Future<void>.delayed(Sm16.toDone);
      if (!mounted) return;
      // 도장은 칸 줄 가운데 96 — 칸 줄 사각에서 정한다
      final cells = _rectOf(_cellsKey);
      DoneHandoff.stampRect = _rectOf(_stampKey) ?? (cells == null ? null : Rect.fromCenter(center: cells.center, width: 96, height: 96));
    }
    if (!mounted) return;
    unawaited(showDone(context, DoneState.connected(username: username), base: '/places'));
  }

  /// 칸 줄 폭(칸 4 + 사이 3) — 'TRIP-'을 칸 왼쪽 끝에 맞출 때
  double _cellsWidth(BuildContext context) {
    final content = MediaQuery.sizeOf(context).width - T.gutter * 2;
    final w = math.min(CodeCellsLayout.maxCell, (content - CodeCellsLayout.gap * 3) / 4);
    return w * 4 + CodeCellsLayout.gap * 3;
  }

  VoidCallback? _stampTouched;
  String? _linkedName;
  bool _planeSat = false;
  bool _stampHit = false;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    if (_skip) return Scaffold(backgroundColor: c.bg);
    final s = ref.watch(sessionProvider);
    final code = _code;
    final off = _phase != ConnectPhase.pending;
    final account = code != null ? code.account : s.account;
    // 서비스 계정을 앎 = 서버가 ig.me 링크를 줌 → [DM 보내러 가기](주) + 그 안내
    final dmReady = account != null && account.isNotEmpty;
    final linked = connectLinkedLine(_initialLinks);
    final chars = code == null ? const <String>[] : code.code.replaceFirst(RegExp('^TRIP-', caseSensitive: false), '').split('').take(4).toList();
    // 남은 시간(서버 TTL 10분을 넘겨 보이지 않게)
    final left = off || code == null ? 0 : math.min(kConnectTtlMs, code.expiresAt - _now);

    Widget codeBlock;
    if (_error != null && code == null) {
      codeBlock = SizedBox(
        height: CodeCellsLayout.height + 16 + 24,
        child: ErrorView(_error!, retry: _renew, mode: StatusMode.inline, inlineTitle: kConnectIssueFail),
      );
    } else if (code == null) {
      codeBlock = SkeletonScope(
        child: Column(
          children: [
            const SkCodeCells(),
            const SizedBox(height: T.s4),
            SizedBox(height: 24, child: Center(child: SkLine(t.caption))),
          ],
        ),
      );
    } else {
      codeBlock = Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              KeyedSubtree(
                key: _cellsKey,
                child: CodeCells(
                  key: ValueKey(code.code),
                  chars: chars,
                  roll: _roll,
                  off: off,
                  selectable: _copyFailed && !off,
                  onTap: off || _finished ? null : _copy,
                  fold: _fold,
                  press: _press,
                ),
              ),
              // 앉은 종이비행기(도장이 닿을 때까지)
              if (_planeSat && !_stampHit)
                const Positioned(
                  left: 0,
                  right: 0,
                  top: -34,
                  height: 30,
                  child: IgnorePointer(
                    child: Center(
                      child: SizedBox(
                        width: 60,
                        height: 30,
                        child: PaperPlane(points: [Offset(4, 6), Offset(34, 20)], size: Sm16.planeSize),
                      ),
                    ),
                  ),
                ),
              // 도장 96: 칸 줄 가운데에 겹쳐(자리를 차지하지 않음 — 아래 줄이 움직이지 않게)
              if (_stamp)
                Positioned.fill(
                  child: OverflowBox(
                    minWidth: 0,
                    minHeight: 0,
                    maxWidth: 96,
                    maxHeight: 96,
                    child: SizedBox(
                      key: _stampKey,
                      width: 96,
                      height: 96,
                      child: PassportStamp(
                        text: igName(_linkedName),
                        mark: StampMark.logo,
                        size: 96,
                        play: !reduceMotion(context),
                        seed: 3,
                        semanticsLabel: '연결 완료',
                        onStamp: reduceMotion(context) ? null : () => _stampTouched?.call(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: T.s4),
          SizedBox(
            height: 24,
            child: Row(
              children: [
                Expanded(
                  child: ProgressRoute(value: (left / kConnectTtlMs).clamp(0.0, 1.0), label: '코드 남은 시간', valueText: connectLeftText(left)),
                ),
                const SizedBox(width: T.s3),
                Text(connectLeftText(left), style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
              ],
            ),
          ),
        ],
      );
    }

    final status = code == null || _error != null
        ? null
        : switch (_phase) {
            ConnectPhase.expired => kConnectExpired,
            ConnectPhase.invalid => kConnectInvalid,
            ConnectPhase.pending => null,
          };
    final statusRow = SizedBox(
      height: 24,
      // 연결 연출 중(SM16)에는 대기 줄을 비움(자리는 그대로)
      child: (code == null && _error == null) || _finished
          ? const SizedBox.shrink()
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: status != null
                  ? [Text(status, style: t.caption.copyWith(color: c.text2))]
                  : _error != null && code == null
                  ? const []
                  : [
                      // 위에 시트·메뉴가 떠 있으면 점 깜빡임을 멈춤(덮인 화면의 움직임 0 — 프레임을 쓰지 않음)
                      TickerMode(
                        enabled: ModalRoute.of(context)?.isCurrent ?? true,
                        child: WaitDots(color: c.text2),
                      ),
                      const SizedBox(width: T.s2),
                      Text(kConnectWaiting, style: t.caption.copyWith(color: c.text2)),
                    ],
            ),
    );

    final List<Widget> buttons;
    if (off) {
      buttons = [TButton(kConnectRenew, full: true, onPressed: _renew)];
    } else if (dmReady) {
      buttons = [
        ctaRow(
          secondary: TButton(kConnectCopy, tone: TButtonTone.secondary, icon: TI.copy, onPressed: code == null ? null : _copy),
          primary: KeyedSubtree(
            key: _dmKey,
            child: TButton(widget.recover ? kConnectOpenDm : kConnectDm, full: true, icon: TI.send, onPressed: code == null ? null : _sendDm),
          ),
        ),
      ];
    } else {
      buttons = [
        KeyedSubtree(
          key: _dmKey,
          child: TButton(kConnectCopy, full: true, icon: TI.copy, onPressed: code == null ? null : _copy),
        ),
      ];
    }

    return PollTask(
      run: _poll,
      every: PollEvery.connect,
      name: 'connect-code',
      enabled: code != null && _phase == ConnectPhase.pending && !_finished,
      child: Scaffold(
        backgroundColor: c.bg,
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            TopBar(onLeading: _leave),
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(T.gutter, T.s2, T.gutter, T.s6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        widget.recover ? kConnectRecoverTitle : (_initialLinks.isNotEmpty ? kConnectTitleMore : kConnectTitle),
                        style: t.title1.copyWith(color: c.text1),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // 안내(지금 동작·#85 뒤 동작 둘 다에 맞는 글 — copy/connect_copy.dart). [DM 보내러 가기]가 있을 때만 '안 열리면' 보조 줄
                    Text(
                      TripinText.keepAll(
                        widget.recover
                            ? (dmReady ? connectRecoverGuide(account) : connectRecoverGuideCodeOnly(account))
                            : (dmReady ? connectGuide(account) : connectGuideCodeOnly(account)),
                      ),
                      style: t.body2.copyWith(color: c.text2),
                    ),
                    if (dmReady || widget.recover) ...[
                      const SizedBox(height: 6),
                      Text(
                        TripinText.keepAll(widget.recover ? kConnectRecoverNote : kConnectGuideFallback),
                        style: t.caption.copyWith(color: c.text2),
                      ),
                    ],
                    if (linked != null) ...[const SizedBox(height: 6), Text(linked, style: t.caption.copyWith(color: c.text2))],
                    const SizedBox(height: 20),
                    // 'TRIP-'은 칸 줄 왼쪽 끝에 맞춤(칸 줄은 가운데)
                    Center(
                      child: SizedBox(
                        width: _cellsWidth(context),
                        child: Row(
                          children: [
                            ExcludeSemantics(
                              child: Text(kConnectPrefix, style: t.captionStrong.copyWith(color: c.text2)),
                            ),
                            const Spacer(),
                            if (_copyFailed && !off)
                              Flexible(
                                child: Text(
                                  kLongPressCopyText,
                                  style: t.caption.copyWith(color: c.text2),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    codeBlock,
                    const SizedBox(height: T.s4),
                    statusRow,
                  ],
                ),
              ),
            ),
            // 연결 연출 중에는 모양은 그대로 두고 누름만 막음(꺼짐 회색으로 바뀌어 눈에 걸리지 않게)
            IgnorePointer(
              ignoring: _finished,
              child: CtaBar(
                after: widget.fromStart ? TTextButton(kConnectLater, strong: false, onPressed: _leave) : null,
                children: buttons,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
