// R4 여행 정보 · R5 함께하는 사람 · R6 여행 메뉴(명세 §7 R4·R5·R6, 웹 screens/trip/sheets/{trip-info,members,trip-menu}.tsx).
// - R4 showAppSheet(title '여행 정보', fixed 560): InfoRow 6줄(라벨 caption + 값 body2, 없으면 '정하지 않았어요') + 이 여행을 채우는 줄(여행 정보 수정(방장) · 항공편·숙소 · 내 여행 취향 · 함께 가는 사람 조건 · 묵을 동네 찾기).
// - R5 떠 있는 시트(fraction 0.75): 제목 '함께하는 사람 {n}명'(혼자 '아직 나 혼자예요') → MiniTicket → 멤버 행(Avatar 40 + 이름 + '나'·'방장')
//   — 열 때 있던 멤버만 60ms 간격 톡(한 번) → 안내 caption → SoonRow(kakao-share). 바닥 [초대 링크 보내기] → iOS 공유 시트
//   (sharePositionOrigin = 버튼 사각). 취소는 아무 표시 없음, 공유를 못 쓰면 복사 + 토스트 '초대 링크를 복사했어요' + light.
// - R6 PillMenu: 머리 = 여행 이름 → '여행 정보'(R4) → 항공편·숙소 → 경비 정산 → 따로 다니는 시간 → 동선 공유 → 준비 중 줄(방장이면 여행 삭제, 아니면 여행 나가기, 모르면 없음).
//   previewFrom을 주면(T3 티켓 꾹) 같은 줄을 PreviewMenu(티켓 미리보기)로. 방장 여부를 모르면 상세를 받은 뒤 연다(받기 실패 = 그 줄 없이).
// 모든 시트는 열 때 햅틱 없음(§8.4).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../copy/copy.dart' show kInviteCopiedText;
import '../../copy/soon.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../platform/share.dart';
import '../../ui/graphics/ticket/boarding_ticket.dart';
import '../../ui/graphics/ticket/mini_ticket.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/sheets/pill_menu.dart';
import '../../ui/sheets/preview_menu.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/badge.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/toast.dart';
import '../../util/clock.dart';
import '../../util/format.dart';
import 'facts/facts_sheets.dart' show showTripFacts;
import 'more/kakao_row.dart';
import 'more/money_sheet.dart' show kMoneyTitle, showMoneySheet;
import 'more/recap_sheet.dart' show kRecapTitle, showRecapSheet;
import 'more/more_sheets.dart';
import 'more/share_sheet.dart' show kShareTitle, showShareSheet;
import 'more/split_sheets.dart' show kSplitsTitle, showSplitsSheet;
import 'trip_header.dart' show kTicketTextScaleMax;

/// 여행 메뉴·여행 정보에서 항공편·숙소 시트를 여는 줄
const kFactsMenuLabel = '항공편·숙소';

// ---------------------------------------------------------------------------
// 공통: 캐시에서 여행 찾기
// ---------------------------------------------------------------------------

ProviderContainer _container(BuildContext context) => ProviderScope.containerOf(context, listen: false);

/// 상세(있으면) → 목록의 Trip → null
Trip? _peekTrip(ProviderContainer c, int tripId) {
  final cache = c.read(cacheProvider);
  final d = cache.peek<TripDetail>(ResKey.trip(tripId));
  if (d != null) return d.trip;
  final list = cache.peek<List<Trip>>(ResKey.trips);
  if (list == null) return null;
  for (final t in list) {
    if (t.id == tripId) return t;
  }
  return null;
}

// ---------------------------------------------------------------------------
// R4 여행 정보
// ---------------------------------------------------------------------------

/// R4 한 줄(아이콘 · 라벨 · 값)
typedef TripInfoLine = ({String icon, String label, String? value});

String? _clean(String? s) {
  final v = (s ?? '').trim();
  return v.isEmpty ? null : v;
}

/// R4 여섯 줄(웹 trip-info.tsx lines 그대로)
List<TripInfoLine> tripInfoLines(Trip trip) {
  final pace = _clean(trip.pace) != null ? paceInfo(trip.pace) : null;
  final tastes = trip.tastes.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  return [
    (icon: TI.area, label: '도시', value: _clean(trip.city)),
    (icon: TI.calendar, label: '날짜', value: trip.startDate != null ? dateRange(trip.startDate, trip.endDate, weekday: true) : null),
    (icon: TI.pace, label: '속도', value: pace != null ? '${pace.label} · 하루 ${pace.perDay}곳' : null),
    (icon: TI.catStay, label: '숙소', value: _clean(trip.lodging)),
    (icon: TI.heart, label: '관심사', value: tastes.isEmpty ? null : tastes.join(', ')),
    (icon: TI.price, label: '식비', value: _clean(trip.budget)),
  ];
}

/// '정하지 않았어요'
const kTripInfoNone = '정하지 않았어요';

/// R4 여행 정보(fixed 560)
Future<void> showTripInfo(BuildContext context, int tripId) => showAppSheet<void>(
      context,
      title: '여행 정보',
      height: const SheetHeight.fixed(560),
      body: (context) => _TripInfoBody(tripId: tripId),
    );

class _TripInfoBody extends ConsumerWidget {
  const _TripInfoBody({required this.tripId});
  final int tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final detail = ref.watch(cachedProvider(ResKey.trip(tripId))).data as TripDetail?;
    final list = ref.watch(cachedTripsProvider);
    Trip? trip = detail?.trip;
    if (trip == null && list != null) {
      for (final x in list) {
        if (x.id == tripId) trip = x;
      }
    }
    final lines = tripInfoLines(trip ?? Trip(id: tripId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s1),
            child: Semantics(
              container: true,
              label: '${l.label}, ${l.value ?? kTripInfoNone}',
              excludeSemantics: true,
              child: InfoRow(
                l.icon,
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: T.s1),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.label, style: t.caption.copyWith(color: c.text2)),
                      Text(
                        l.value ?? kTripInfoNone,
                        style: t.body2.copyWith(color: l.value == null ? c.text2 : c.text1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // 이 여행을 더 채우는 줄(각 시트가 이 시트 위에 뜬다). 여행 정보 수정은 방장만.
        RowGroup(
          padding: const EdgeInsets.only(top: T.s2),
          children: [
            if (detail?.trip.isOwner ?? false) MenuRow(TI.edit, kTripEditTitle, onTap: () => showTripEdit(context, tripId)),
            MenuRow(TX.plane, kFactsMenuLabel, onTap: () => showTripFacts(context, tripId)),
            MenuRow(TI.heart, kPrefsTitle, onTap: () => showPrefsSheet(context, tripId)),
            MenuRow(TI.users, kConditionsTitle, onTap: () => showConditionsSheet(context, tripId)),
            MenuRow(TI.area, kStayAreasTitle, onTap: () => showStayAreasSheet(context, tripId)),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// R5 함께하는 사람
// ---------------------------------------------------------------------------

/// 제목: '함께하는 사람 {n}명'(1명 이하면 '아직 나 혼자예요') — 웹 membersTitle
String membersTitle(int n) => n <= 1 ? '아직 나 혼자예요' : '함께하는 사람 $n명';

/// 공유 글(§1.5): '{여행 이름} 같이 계획해요\n{inviteUrl}'
String inviteShareText(String title, String url) => '$title 같이 계획해요\n$url';

// 공유·복사는 공용 platform/share.dart(shareText·copyText — 시험은 debugTextSharer를 바꿔 끼움, I 통합)

/// R5 함께하는 사람(fraction 0.75)
Future<void> showMembersSheet(BuildContext context, int tripId) => showSheet<void>(
      context,
      height: const SheetHeight.fraction(0.75),
      semanticsLabel: '함께하는 사람',
      builder: (context) => _MembersSheet(tripId: tripId),
    );

class _MembersSheet extends ConsumerStatefulWidget {
  const _MembersSheet({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends ConsumerState<_MembersSheet> with SingleTickerProviderStateMixin {
  final GlobalKey _sendKey = GlobalKey(debugLabel: 'inviteSend');
  AnimationController? _pop;
  Set<int> _popIds = const {};
  bool _sending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pop != null) return;
    final d = ref.read(cacheProvider).peek<TripDetail>(ResKey.trip(widget.tripId));
    final members = d?.members ?? const <Member>[];
    // 시트를 열 때 있던 멤버만 톡톡(연 뒤 폴링으로 온 멤버는 그 자리에 바로)
    if (!reduceMotion(context) && members.isNotEmpty) {
      _popIds = {for (final m in members) m.id};
      _pop = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 80) + Stagger.of(members.length, step: const Duration(milliseconds: 60)) + const Duration(milliseconds: 500),
      )..forward();
    } else {
      _pop = AnimationController(vsync: this, value: 1);
    }
  }

  @override
  void dispose() {
    _pop?.dispose();
    super.dispose();
  }

  static final _popCurve = SpringCurve(Springs.pop);

  double _scaleOf(int i) {
    final c = _pop!;
    if (c.value >= 1) return 1;
    final total = c.duration!.inMicroseconds;
    final start = 80000 + 60000 * i;
    final now = c.value * total;
    if (now <= start) return 0.4;
    final p = ((now - start) / _popCurve.duration.inMicroseconds).clamp(0.0, 1.0);
    return 0.4 + 0.6 * _popCurve.transform(p);
  }

  Rect? _rectOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _send(TripDetail d) async {
    if (_sending || d.inviteUrl.isEmpty) return;
    _sending = true;
    try {
      final status = await shareText(
        text: inviteShareText(d.trip.title, d.inviteUrl),
        subject: d.trip.title,
        origin: _rectOf(_sendKey),
      );
      if (status == ShareResultStatus.success || status == ShareResultStatus.dismissed) return; // 취소면 아무 표시 없음
      // 복사는 기다리지 않는다(막혀도 조용히 — 앱 클립보드는 늘 쓸 수 있음, 웹의 읽기 전용 주소 칸은 앱에 없음)
      unawaited(copyText(d.inviteUrl));
      Haptics.light();
      toast(kInviteCopiedText, tone: ToastTone.success);
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final d = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final me = ref.watch(sessionProvider).user;
    final members = d?.members ?? const <Member>[];
    final trip = d?.trip ?? _peekTrip(_container(context), widget.tripId);
    return AppSheetBody(
      title: membersTitle(members.length),
      body: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (trip != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(T.gutter, T.s1, T.gutter, T.s3),
              child: MediaQuery.withClampedTextScaling(maxScaleFactor: kTicketTextScaleMax, child: MiniTicket(trip: trip, today: AppClock.now())),
            ),
          Semantics(
            container: true,
            label: '함께하는 사람',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < members.length; i++)
                  _MemberRow(
                    member: members[i],
                    me: members[i].id == me?.id,
                    scale: _popIds.contains(members[i].id) ? _pop : null,
                    scaleOf: () => _scaleOf(i),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s2),
            child: Text('링크를 받은 친구는 투표와 준비물 체크를 같이 할 수 있어요.', style: t.caption.copyWith(color: c.text2)),
          ),
          KakaoShareRow(
            card: d == null || d.inviteUrl.isEmpty
                ? null
                : (title: '${d.trip.title} 같이 계획해요', description: '링크로 들어오면 장소에 투표하고 준비물을 같이 챙길 수 있어요.', url: d.inviteUrl, button: '여행에 참여하기'),
          ),
        ],
      ),
      footer: CtaBar(
        topLine: false,
        children: [
          KeyedSubtree(
            key: _sendKey,
            child: TButton(
              '초대 링크 보내기',
              icon: TI.share,
              full: true,
              onPressed: d == null || d.inviteUrl.isEmpty ? null : () => _send(d),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.me, required this.scale, required this.scaleOf});
  final Member member;
  final bool me;
  final Animation<double>? scale;
  final double Function() scaleOf;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final owner = member.role == 'owner';
    Widget avatar = Avatar(member.nickname, size: 40);
    final a = scale;
    if (a != null) {
      avatar = AnimatedBuilder(
        animation: a,
        builder: (context, child) {
          final k = scaleOf();
          // 아바타 한 개(작은 서브트리)라 Opacity로 충분(웹 AvatarStack play와 같은 모양)
          return Opacity(opacity: ((k - 0.4) / 0.3).clamp(0.0, 1.0), child: Transform.scale(scale: k, child: child));
        },
        child: avatar,
      );
    }
    final tags = [if (me) '나', if (owner) '방장'];
    return Semantics(
      container: true,
      label: [member.nickname, ...tags].join(', '),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s2),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: T.s3),
              Expanded(child: Text(member.nickname, style: t.body1.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
              for (final tag in tags) ...[const SizedBox(width: T.s1), TBadge(tag)],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// R6 여행 메뉴
// ---------------------------------------------------------------------------

/// R6 줄: '여행 정보' + 준비 중 줄(방장 여부에 따라)
List<MenuEntry> tripMenuEntries(BuildContext context, int tripId, {required String title, required bool? isOwner}) => [
      if (title.trim().isNotEmpty) MenuHeader(title),
      MenuAction(TI.info, '여행 정보', () => showTripInfo(context, tripId)),
      MenuAction(TX.plane, kFactsMenuLabel, () => showTripFacts(context, tripId)),
      MenuAction(TI.wallet, kMoneyTitle, () => showMoneySheet(context, tripId)),
      MenuAction(TI.split, kSplitsTitle, () => showSplitsSheet(context, tripId)),
      MenuAction(TI.share, kShareTitle, () => showShareSheet(context, tripId)),
      MenuAction(TI.reel, kRecapTitle, () => showRecapSheet(context, tripId)),
      for (final id in tripMenuSoon(isOwner)) MenuSoon(id),
    ];

/// 받는 중인 여행(다시 꾹 눌러도 메뉴가 두 번 열리지 않게)
int? _menuPending;

/// R6 여행 메뉴(PillMenu): 머리 = 여행 이름 → '여행 정보'(R4) → 준비 중 줄들.
/// previewFrom이 있으면(T3 티켓 꾹) 티켓 미리보기와 같은 줄을 PreviewMenu로 연다(카드 누름 = 그 여행 열기).
Future<void> showTripMenu(BuildContext context, int tripId, {Rect? previewFrom}) async {
  final container = _container(context);
  final cache = container.read(cacheProvider);
  var detail = cache.peek<TripDetail>(ResKey.trip(tripId));
  if (detail == null) {
    // 방장 여부는 상세에만 있다 — 받은 뒤 연다(받기 실패면 그 줄 없이)
    if (_menuPending == tripId) return;
    _menuPending = tripId;
    try {
      detail = await cache.load<TripDetail>(ResKey.trip(tripId)).timeout(const Duration(seconds: 8));
    } on Object {
      detail = null;
    } finally {
      if (_menuPending == tripId) _menuPending = null;
    }
    if (!context.mounted) return;
  }
  final trip = detail?.trip ?? _peekTrip(container, tripId) ?? Trip(id: tripId);
  final entries = tripMenuEntries(context, tripId, title: trip.title, isOwner: detail?.trip.isOwner);
  final from = previewFrom;
  if (from == null) return showPillMenu(context, entries: entries);
  final router = GoRouter.maybeOf(context);
  return showPreviewMenu(
    context,
    from: from,
    entries: entries,
    preview: TripTicketPreview(
      trip: trip,
      // 상세의 Trip에는 장소·인원 수가 없다 — 상세 목록 길이(있으면) 또는 목록의 값
      foot: detail != null
          ? '장소 ${detail.places.length}곳 · ${detail.members.length}명'
          : '장소 ${trip.placeCount ?? 0}곳 · ${trip.memberCount ?? 1}명',
    ),
    onPreviewTap: router == null ? null : () => router.go('/trips/$tripId'),
  );
}

/// 미리보기 카드 안 티켓(목록 티켓 그대로, 카드 상자 아래에 맞춤)
class TripTicketPreview extends StatelessWidget {
  const TripTicketPreview({super.key, required this.trip, required this.foot});
  final Trip trip;
  final String foot;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 350,
            child: MediaQuery.withClampedTextScaling(maxScaleFactor: kTicketTextScaleMax, child: BoardingTicket(
              variant: TicketVariant.list,
              city: trip.city,
              title: trip.title,
              startDate: trip.startDate,
              endDate: trip.endDate,
              foot: foot,
              today: AppClock.now(),
            )),
          ),
        ),
      );
}

/// (시험용) 받는 중 표시 비우기
@visibleForTesting
void debugResetTripMenu() => _menuPending = null;

/// 상세가 없을 때 쓸 수 있도록 미리 받는다(T3 티켓을 누르기 시작할 때 — 꾹이 끝나기 전에 방장 여부가 오게)
void prefetchTripMenu(BuildContext context, int tripId) {
  final cache = _container(context).read(cacheProvider);
  if (cache.peek<TripDetail>(ResKey.trip(tripId)) != null) return;
  unawaited(cache.load<TripDetail>(ResKey.trip(tripId)).then<void>((_) {}, onError: (Object _) {}));
}
