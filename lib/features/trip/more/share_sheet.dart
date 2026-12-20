// 동선 공유(여행 메뉴 '동선 공유'): 지금 일정을 링크로 보내고, 받은 사람은 자기 여행에 가져갈 수 있다.
// - 공유가 없을 때(방장): 설명 + '다른 여행자도 찾아볼 수 있게 공개'(멤버 모두 동의해야 열림) + 바닥 [링크 만들기].
//   방장이 아니면 '방장이 아직 공유하지 않았어요'.
// - 공유가 있을 때: 주소 칸 + 상태 한 줄(링크만·공개 대기·공개, 가져간 사람 수) + [링크 보내기](공유 시트, 못 쓰면 복사).
//   방장: [지금 일정으로 다시 찍기] · [공개로 바꾸기]/[링크만으로 줄이기] · [공유 끊기](확인).
//   멤버이고 공개 동의를 기다리는 중이면: [동의해요] · [동의하지 않아요].
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/models.dart';
import '../../../data/providers.dart';
import '../../../platform/haptics.dart';
import '../../../platform/share.dart';
import '../../../ui/icons/tripin_icon.dart';
import '../../../ui/sheets/app_sheet.dart';
import '../../../ui/sheets/confirm_sheet.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/theme/tripin_colors.dart';
import '../../../ui/theme/tripin_text.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/pressable.dart';
import '../../../ui/widgets/run_action.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/status_view.dart';
import '../../../ui/widgets/toast.dart';
import '../../../platform/kakao.dart' show kakaoShareReady;
import 'kakao_row.dart';
import 'more_logic.dart';

const kShareTitle = '동선 공유';
const kShareIntro = '지금 일정을 링크로 보내요. 받은 사람은 장소와 동선을 보고 자기 여행에 가져갈 수 있어요. 개인 정보(이름·예약·경비)는 보내지 않아요.';
const kSharePublicLabel = '다른 여행자도 찾아볼 수 있게 공개';
const kSharePublicSub = '함께 가는 멤버가 모두 동의해야 공개돼요';

Future<void> showShareSheet(BuildContext context, int tripId) => showAppSheet<void>(
      context,
      title: kShareTitle,
      height: const SheetHeight.fraction(0.7),
      scrollBody: false,
      body: (context) => _ShareBody(tripId: tripId),
    );

class _ShareBody extends ConsumerStatefulWidget {
  const _ShareBody({required this.tripId});
  final int tripId;

  @override
  ConsumerState<_ShareBody> createState() => _ShareBodyState();
}

class _ShareBodyState extends ConsumerState<_ShareBody> {
  bool _public = false;
  final GlobalKey _sendKey = GlobalKey(debugLabel: 'routeSend');
  final ValueNotifier<bool> _busy = ValueNotifier(false);
  String? _working; // 지금 기다리는 버튼

  @override
  void initState() {
    super.initState();
    _busy.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _busy.dispose();
    super.dispose();
  }

  Future<void> _run(String which, Future<void> Function() fn, {String? success}) async {
    setState(() => _working = which);
    await runAction(context, fn, success: success, busy: _busy);
    if (mounted) setState(() => _working = null);
  }

  Rect? _rect() {
    final box = _sendKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _send(RouteShare s, String title) async {
    final status = await shareText(text: shareRouteText(title, s.url), subject: title, origin: _rect());
    if (status == ShareResultStatus.success || status == ShareResultStatus.dismissed) return;
    await copyText(s.url);
    Haptics.light();
    toast('공유 링크를 복사했어요', tone: ToastTone.success);
  }

  Future<void> _revoke(RouteShare s) => showConfirmSheet(
        context,
        title: '공유를 끊을까요?',
        sub: '이미 받은 사람도 이 링크로 더는 볼 수 없어요. 가져간 일정은 그대로예요.',
        confirm: '끊기',
        danger: true,
        onConfirm: () async {
          await ref.read(actionsProvider).revokeShare(widget.tripId, s.slug);
          toast('공유를 끊었어요', tone: ToastTone.success);
        },
      );

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final detail = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final owner = detail?.trip.isOwner ?? false;
    final title = detail?.trip.title ?? '';
    final res = ref.watch(shareProvider(widget.tripId));
    if (!res.hasValue) {
      if (res.hasError) return ErrorView(res.error!, retry: () => ref.invalidate(shareProvider(widget.tripId)));
      return const SkeletonScope(
        child: Padding(padding: EdgeInsets.symmetric(horizontal: T.gutter), child: Column(children: [SkBox(h: 60), SizedBox(height: T.s4), SkBox(h: 56)])),
      );
    }
    final s = res.requireValue;
    final busy = _busy.value;
    final actions = actionsOf(ref);
    final children = <Widget>[
      Text(kShareIntro, style: t.body2.copyWith(color: c.text2)),
      const SizedBox(height: T.s4),
    ];
    if (s == null) {
      if (!owner) {
        children.add(Text('방장이 아직 공유하지 않았어요.', style: t.body2.copyWith(color: c.text1)));
      } else {
        children.addAll([
          Semantics(
            container: true,
            checked: _public,
            label: '$kSharePublicLabel, $kSharePublicSub',
            excludeSemantics: true,
            child: Pressable(
              onTap: busy ? null : () => setState(() => _public = !_public),
              tapHaptic: Haptic.selection,
              scale: 0.98,
              child: Row(
                children: [
                  _Check(on: _public),
                  const SizedBox(width: T.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kSharePublicLabel, style: t.body2.copyWith(color: c.text1)),
                        Text(kSharePublicSub, style: t.caption.copyWith(color: c.text2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: T.s5),
          TButton(
            '링크 만들기',
            icon: TI.link,
            full: true,
            loading: _working == 'create',
            onPressed: busy ? null : () => _run('create', () async => actions.shareRoute(widget.tripId, public: _public), success: '공유 링크를 만들었어요'),
          ),
        ]);
      }
    } else {
      children.addAll([
        Container(
          padding: const EdgeInsets.symmetric(horizontal: T.s4, vertical: T.s3),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(T.rLg)),
          child: Row(
            children: [
              TripinIcon(TI.link, size: 18, color: c.text2),
              const SizedBox(width: T.s2),
              Expanded(child: Text(s.url, style: t.caption.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
        const SizedBox(height: T.s2),
        Semantics(
          liveRegion: true,
          child: Text(
            [shareStatusText(s), if (s.cloneCount != null) '${s.cloneCount}명이 가져갔어요'].join(' · '),
            style: t.caption.copyWith(color: s.isPublic ? c.accentText : c.text2),
          ),
        ),
        const SizedBox(height: T.s4),
        KeyedSubtree(key: _sendKey, child: TButton('링크 보내기', icon: TI.share, full: true, onPressed: () => _send(s, title))),
        // 카카오 앱 키가 든 빌드에서만 버튼이 생긴다(이 시트에는 원래 준비 중 줄이 없었다)
        if (kakaoShareReady) ...[
          const SizedBox(height: T.s2),
          KakaoShareButton(card: (title: '$title 동선이에요', description: '날마다 갈 곳과 동선을 보고 내 여행에 가져갈 수 있어요.', url: s.url, button: '동선 보기')),
        ],
        if (!owner && s.myConsent == 'pending') ...[
          const SizedBox(height: T.s5),
          Text('방장이 이 동선을 다른 여행자에게도 공개하려고 해요. 동의할까요?', style: t.body2.copyWith(color: c.text1)),
          const SizedBox(height: T.s3),
          Row(
            children: [
              Expanded(
                child: TButton('동의하지 않아요', tone: TButtonTone.secondary, full: true, loading: _working == 'no', onPressed: busy ? null : () => _run('no', () => actions.consentShare(widget.tripId, false))),
              ),
              const SizedBox(width: T.s2),
              Expanded(
                child: TButton('동의해요', full: true, loading: _working == 'yes', onPressed: busy ? null : () => _run('yes', () => actions.consentShare(widget.tripId, true), success: '동의했어요')),
              ),
            ],
          ),
        ],
        if (owner) ...[
          const SizedBox(height: T.s3),
          TButton(
            '지금 일정으로 다시 찍기',
            tone: TButtonTone.secondary,
            full: true,
            loading: _working == 'again',
            onPressed: busy ? null : () => _run('again', () async => actions.shareRoute(widget.tripId, public: s.wantsPublic), success: '지금 일정으로 바꿨어요'),
          ),
          const SizedBox(height: T.s2),
          s.wantsPublic || s.isPublic
              ? TButton('링크만으로 줄이기', tone: TButtonTone.secondary, full: true, loading: _working == 'lower', onPressed: busy ? null : () => _run('lower', () => actions.lowerShare(widget.tripId, s.slug), success: '링크를 받은 사람만 봐요'))
              : TButton('공개로 바꾸기', tone: TButtonTone.secondary, full: true, loading: _working == 'public', onPressed: busy ? null : () => _run('public', () async => actions.shareRoute(widget.tripId, public: true), success: '멤버 동의를 받으면 공개돼요')),
          const SizedBox(height: T.s2),
          TButton('공유 끊기', tone: TButtonTone.tertiary, full: true, onPressed: busy ? null : () => _revoke(s)),
        ],
      ]);
    }
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(T.gutter, 0, T.gutter, T.s4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

TripinActions actionsOf(WidgetRef ref) => ref.read(actionsProvider);

class _Check extends StatelessWidget {
  const _Check({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: on ? c.ink : kClear,
        shape: BoxShape.circle,
        border: Border.all(color: on ? c.ink : c.lineStrong, width: 1.5),
      ),
      alignment: Alignment.center,
      child: on ? TripinIcon(TI.check, size: 16, color: c.onInk) : null,
    );
  }
}
