// 공유 시트로 저장(`/save?url=…` — 인스타 릴스 → 공유 → 트리핀. iOS 공유 확장·안드로이드 공유 받기가 tripin://save?url= 로 앱을 연다).
// DM을 보내지 않고 바로 내 저장 목록에 넣는다(서버 POST /api/saves — 장소는 서버가 캡션을 읽어 뒤에서 찾는다).
// - 들어오자마자 저장: 기다림 점 + '릴스를 저장하는 중이에요'
// - 저장됨: '저장했어요'(이미 있으면 '이미 저장한 릴스예요') + '어느 여행에 담을까요?' 내 여행 줄(누르면 담고 그 여행으로)
//   + 바닥 [저장 목록 보기]. 이미 담긴 여행은 줄 끝에 '담김'.
// - 주소가 인스타 게시물이 아님·오프라인·서버 오류: 상태 화면 + [다시 시도](오류일 때) / [닫기]
// 로그아웃이면 딥링크가 먼저 로그인 시트를 띄운다(deep_links.dart — '/save'는 로그인이 필요한 주소).
import 'dart:async';

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/api/api_error.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/badge.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';
import '../../ui/widgets/top_bar.dart';

const kShareSavingText = '릴스를 저장하는 중이에요';
const kShareSavedTitle = '저장했어요';
const kShareAgainTitle = '이미 저장한 릴스예요';
const kShareSavedSub = '장소는 캡션을 읽고 곧 찾아 드려요.';
const kSharePickTrip = '어느 여행에 담을까요?';
const kShareListLabel = '저장 목록 보기';

/// 공유 저장 주소(딥링크 표에서 씀)
String saveSharePath(String text) => '/save?url=${Uri.encodeQueryComponent(text)}';

class SaveShareScreen extends ConsumerStatefulWidget {
  const SaveShareScreen({super.key, required this.text});

  /// 공유 시트가 넘긴 글(릴스 주소가 들어 있음)
  final String text;

  @override
  ConsumerState<SaveShareScreen> createState() => _SaveShareScreenState();
}

class _SaveShareScreenState extends ConsumerState<SaveShareScreen> {
  SharedSaveResult? _result;
  ApiError? _error;
  int? _adding; // 담는 중인 여행

  @override
  void initState() {
    super.initState();
    unawaited(_save());
  }

  Future<void> _save() async {
    setState(() {
      _error = null;
      _result = null;
    });
    try {
      final r = await ref.read(actionsProvider).saveSharedUrl(widget.text);
      if (!mounted) return;
      Haptics.success();
      setState(() => _result = r);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _close() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      GoRouter.of(context).go('/places?view=list');
    }
  }

  Future<void> _add(Trip t, SharedSaveResult r) async {
    if (_adding != null) return;
    setState(() => _adding = t.id);
    try {
      await ref.read(actionsProvider).addPlacesToTrip(t.id, [r.saveId], surface: 'pick_trip');
      if (!mounted) return;
      toast('${t.title}에 담았어요', tone: ToastTone.success);
      GoRouter.of(context).go('/trips/${t.id}');
    } on ApiError catch (e) {
      reportActionError(e);
      if (mounted) setState(() => _adding = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final top = TopBar.heightOf(context);
    final r = _result;
    final err = _error;
    final Widget body;
    if (err != null) {
      final bad = err.status == 400;
      body = Padding(
        padding: EdgeInsets.only(top: top),
        child: StatusView(
          title: bad ? '저장할 수 없는 주소예요' : '저장하지 못했어요',
          sub: bad ? '인스타그램 릴스나 게시물을 공유해 주세요.' : err.message,
          action: bad ? StatusAction('닫기', _close) : StatusAction('다시 시도', () => unawaited(_save())),
          mode: StatusMode.section,
        ),
      );
    } else if (r == null) {
      body = Padding(
        padding: EdgeInsets.only(top: top),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            WaitDots(color: c.text2),
            const SizedBox(height: T.s3),
            Semantics(liveRegion: true, child: Text(kShareSavingText, style: t.body2.copyWith(color: c.text2))),
          ],
        ),
      );
    } else {
      final trips = ref.watch(tripsProvider).data ?? const <Trip>[];
      body = ListView(
        padding: EdgeInsets.fromLTRB(0, top + T.s2, 0, T.contentBottom(context) + 80),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, liveRegion: true, child: Text(r.created ? kShareSavedTitle : kShareAgainTitle, style: t.title1.copyWith(color: c.text1))),
                const SizedBox(height: T.s1),
                Text(r.title.isEmpty ? kShareSavedSub : '${r.title} · $kShareSavedSub', style: t.body2.copyWith(color: c.text2), maxLines: 2),
              ],
            ),
          ),
          if (trips.isNotEmpty) ...[
            const SizedBox(height: T.s5),
            const SectionHeader(kSharePickTrip),
            for (final trip in trips)
              ListRow(
                key: ValueKey('share-trip-${trip.id}'),
                leading: const _Lead(),
                title: trip.title,
                meta: trip.city,
                trailing: _adding == trip.id
                    ? SizedBox(width: 40, child: Center(child: WaitDots(color: c.text2)))
                    : r.tripIds.contains(trip.id)
                        ? const TBadge('담김')
                        : TripinIcon(TI.plus, size: 20, color: c.text3),
                onTap: r.tripIds.contains(trip.id) || _adding != null ? null : () => unawaited(_add(trip, r)),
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
          Positioned(top: 0, left: 0, right: 0, child: TopBar(title: '릴스 저장', leading: TopLeading.close, onLeading: _close)),
          if (r != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: CtaBar(
                children: [
                  TButton(kShareListLabel, tone: TButtonTone.secondary, full: true, onPressed: () => GoRouter.of(context).go('/places?view=list')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Lead extends StatelessWidget {
  const _Lead();

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: TripinIcon(TI.tabTrips, size: 20, color: c.text2),
    );
  }
}
