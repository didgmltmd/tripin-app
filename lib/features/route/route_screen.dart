// 공유 동선 보기(`/routes/:slug` — 공유 링크 tripin://r/<slug>, 일정 탭 '다른 여행자의 동선'에서 연다).
// - 위 바(← · 제목 '공유 동선' · 남의 동선이면 ⋯: 신고하기 · 이 사람 동선 숨기기)
// - 머리: 제목 title1 + '도쿄 · 3일 · 11곳 · 다녀온 동선 · 12명이 가져갔어요'
// - 날마다: '1일차 · 시부야 · 3.2km' 머리 + 정류장 줄(번호 원 · 이름 · 종류·머문 분·이동) — 릴스가 있으면 누르면 인스타로
// - 바닥 [내 여행에 가져오기](남의 동선만): 로그아웃이면 로그인 → 여행 고르기 시트(새 여행 · 같은 도시 여행이 앞) → 가져오기 →
//   그 여행으로 가며 토스트 '{n}곳을 담았어요'.
// - 쓸 수 없는 링크(끊김·잘못됨)는 상태 화면.
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api/api_error.dart';
import '../../data/api/endpoints.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/launcher.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/sheets/pill_menu.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/icon_btn.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';
import '../../ui/widgets/top_bar.dart';
import '../../util/format.dart' show catLabel;
import '../auth/require_login.dart';
import '../trip/more/more_logic.dart';

/// 공유 동선 주소
String sharedRoutePath(String slug, {int? recId}) => '/routes/${Uri.encodeComponent(slug)}${recId == null ? '' : '?rec=$recId'}';

String _cat(String c) => catLabel(PlaceCategory.parse(c));

class RouteScreen extends ConsumerWidget {
  const RouteScreen({super.key, required this.slug, this.recId});

  final String slug;

  /// 일정 탭 추천에서 왔으면 추천 기록 번호(가져올 때 함께 보냄)
  final int? recId;

  Future<void> _menu(BuildContext context, WidgetRef ref) => showPillMenu(
        context,
        entries: [
          MenuAction(TI.warning, '신고하기', () => _report(context, ref)),
          MenuAction(TI.lock, '이 사람 동선 숨기기', () async {
            await runAction(context, () => ref.read(apiProvider).blockRouteAuthor(slug), success: '이 사람의 동선을 더는 보여 드리지 않아요');
          }, danger: true),
        ],
      );

  Future<void> _report(BuildContext context, WidgetRef ref) => showPillMenu(
        context,
        entries: [
          const MenuHeader('신고하는 이유'),
          for (final r in kReportReasons)
            MenuAction(TI.info, reportReasonLabel(r), () async {
              await runAction(context, () => ref.read(apiProvider).reportRoute(slug, r), success: '신고했어요. 살펴볼게요');
            }),
        ],
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final res = ref.watch(sharedRouteProvider(slug));
    final route = res.valueOrNull?.route;
    final top = TopBar.heightOf(context);
    final Widget body;
    if (res.hasError && !res.hasValue) {
      body = Padding(
        padding: EdgeInsets.only(top: top),
        child: ErrorView(res.error!, retry: () => ref.invalidate(sharedRouteProvider(slug)), mode: StatusMode.section),
      );
    } else if (!res.hasValue) {
      body = Padding(
        padding: EdgeInsets.fromLTRB(T.gutter, top + T.s4, T.gutter, 0),
        child: const SkeletonScope(child: Column(children: [SkBox(h: 32, w: 220), SizedBox(height: T.s3), SkBox(h: 18, w: 180), SizedBox(height: T.s6), SkBox(h: 64), SizedBox(height: T.s2), SkBox(h: 64)])),
      );
    } else if (route == null) {
      body = Padding(
        padding: EdgeInsets.only(top: top),
        child: StatusView(
          title: res.requireValue.status == 'revoked' ? '공유가 끊긴 동선이에요' : '열 수 없는 링크예요',
          sub: '보낸 사람에게 새 링크를 받아 주세요.',
          mode: StatusMode.section,
        ),
      );
    } else {
      body = ListView(
        padding: EdgeInsets.fromLTRB(0, top + T.s2, 0, T.contentBottom(context)),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(route.title, style: t.title1.copyWith(color: c.text1))),
                const SizedBox(height: T.s1),
                Text(sharedRouteMeta(route), style: t.body2.copyWith(color: c.text2)),
              ],
            ),
          ),
          for (final d in route.days) ...[
            const SizedBox(height: T.s3),
            SectionHeader(sharedDayTitle(d)),
            for (var i = 0; i < d.stops.length; i++)
              ListRow(
                key: ValueKey('route-stop-${d.index}-$i'),
                leading: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text('${i + 1}', style: TripinText.tabular(t.captionStrong.copyWith(color: c.onInk))),
                ),
                title: d.stops[i].name,
                ugcTitle: true,
                meta: sharedStopMeta(d.stops[i], _cat),
                minHeight: 60,
                trailing: d.stops[i].reelUrl == null ? null : TripinIcon(TI.reel, size: 20, color: c.text3),
                onTap: d.stops[i].reelUrl == null ? null : () => openInstagram(d.stops[i].reelUrl!),
              ),
          ],
        ],
      );
    }
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(child: body),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: TopBar(
              title: '공유 동선',
              actions: [
                if (route != null && !route.isMine && ref.watch(sessionProvider.select((s) => s.signedIn)))
                  TIconButton(TI.more, label: '동선 메뉴', onPressed: () => _menu(context, ref)),
              ],
            ),
          ),
          if (route != null && !route.isMine)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: CtaBar(children: [TButton('내 여행에 가져오기', icon: TI.download, full: true, onPressed: () => _clone(context, ref, route))]),
            ),
        ],
      ),
    );
  }

  Future<void> _clone(BuildContext context, WidgetRef ref, SharedRoute route) async {
    if (!ref.read(sessionProvider).signedIn) {
      final u = await requireLogin(context, LoginReason.view);
      if (u == null || !context.mounted) return;
    }
    await showAppSheet<void>(
      context,
      title: '어느 여행에 담을까요?',
      height: const SheetHeight.fraction(0.6),
      scrollBody: false,
      body: (context) => _ClonePick(slug: slug, recId: recId, city: route.city),
    );
  }
}

/// 가져올 여행 고르기: [새 여행으로] + 내 여행(같은 도시가 앞)
class _ClonePick extends ConsumerStatefulWidget {
  const _ClonePick({required this.slug, required this.recId, required this.city});
  final String slug;
  final int? recId;
  final String city;

  @override
  ConsumerState<_ClonePick> createState() => _ClonePickState();
}

class _ClonePickState extends ConsumerState<_ClonePick> {
  int? _working; // 0 = 새 여행

  Future<void> _go(int? tripId) async {
    if (_working != null) return;
    setState(() => _working = tripId ?? 0);
    ({int tripId, int added, int skipped})? r;
    try {
      r = await ref.read(actionsProvider).cloneRoute(widget.slug, tripId: tripId, recId: widget.recId);
    } on ApiError catch (e) {
      reportActionError(e);
    }
    if (!mounted) return;
    setState(() => _working = null);
    final done = r;
    if (done == null) return;
    toast(done.added == 0 ? '이미 담긴 곳이에요' : '${done.added}곳을 담았어요', tone: ToastTone.success);
    closeAllSheets(context);
    GoRouter.of(context).go('/trips/${done.tripId}');
  }

  @override
  Widget build(BuildContext context) {
    final trips = [...?ref.watch(tripsProvider).data]..sort((a, b) => (b.city == widget.city ? 1 : 0) - (a.city == widget.city ? 1 : 0));
    return ListView(
      padding: const EdgeInsets.only(bottom: T.s4),
      children: [
        ListRow(
          key: const ValueKey('clone-new'),
          leading: const _Lead(TI.plus),
          title: '새 여행으로 가져오기',
          meta: '날짜는 나중에 정해요',
          trailing: _working == 0 ? const _Wait() : null,
          onTap: () => _go(null),
        ),
        for (final t in trips)
          ListRow(
            key: ValueKey('clone-${t.id}'),
            leading: const _Lead(TI.tabTrips),
            title: t.title,
            meta: t.city,
            trailing: _working == t.id ? const _Wait() : null,
            onTap: () => _go(t.id),
          ),
      ],
    );
  }
}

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

class _Wait extends StatelessWidget {
  const _Wait();

  @override
  Widget build(BuildContext context) => SizedBox(width: 40, child: Center(child: WaitDots(color: TripinColors.of(context).text2)));
}
