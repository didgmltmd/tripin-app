// 공용 UI 부품 위젯 시험(명세 §6.1 — 부품마다 1개 이상). 햅틱은 Haptics.debugRecord로 잰다.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/copy/status_copy.dart';
import 'package:tripin/data/api/api_error.dart';
import 'package:tripin/data/models/models.dart';
import 'package:tripin/platform/haptics.dart';
import 'package:tripin/ui/icons/tripin_icon.dart';
import 'package:tripin/ui/theme/tokens.dart';
import 'package:tripin/ui/widgets/avatar.dart';
import 'package:tripin/ui/widgets/badge.dart';
import 'package:tripin/ui/widgets/buttons.dart';
import 'package:tripin/ui/widgets/chips.dart';
import 'package:tripin/ui/widgets/cta_bar.dart';
import 'package:tripin/ui/widgets/disclosure.dart';
import 'package:tripin/ui/widgets/field.dart';
import 'package:tripin/ui/widgets/icon_btn.dart';
import 'package:tripin/ui/widgets/large_title.dart';
import 'package:tripin/ui/widgets/offline_band.dart';
import 'package:tripin/ui/widgets/pin_refresh.dart';
import 'package:tripin/ui/widgets/pressable.dart';
import 'package:tripin/ui/widgets/progress_route.dart';
import 'package:tripin/ui/widgets/rows.dart';
import 'package:tripin/ui/widgets/segmented.dart';
import 'package:tripin/ui/widgets/skeleton.dart';
import 'package:tripin/ui/widgets/status_view.dart';
import 'package:tripin/ui/widgets/toast.dart';
import 'package:tripin/ui/widgets/top_bar.dart';
import 'package:tripin/ui/widgets/vote_control.dart';

import '../support/golden.dart';

Future<void> _pump(WidgetTester tester, Widget w, {bool dark = false, double textScale = 1, bool reduce = false}) async {
  setPhone(tester);
  await tester.pumpWidget(goldenApp(w, dark: dark, textScale: textScale, reduceMotion: reduce));
  await tester.pump();
}

void main() {
  testWidgets('Pressable — 누르면 줄고 떼면 돌아옴, 꾹 350ms, 비활성은 반응 없음, 탭 햅틱은 준 곳만', (tester) async {
    final rec = recordHaptics(tester);
    var taps = 0, longs = 0;
    await _pump(
      tester,
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Pressable(key: const Key('a'), onTap: () => taps++, onLongPress: () => longs++, tapHaptic: Haptic.selection, child: const SizedBox(width: 80, height: 44)),
          Pressable(key: const Key('b'), onTap: () => taps++, enabled: false, child: const SizedBox(width: 80, height: 44)),
        ]),
      ),
    );
    final g = await tester.startGesture(tester.getCenter(find.byKey(const Key('a'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final scale = tester.widget<Transform>(find.descendant(of: find.byKey(const Key('a')), matching: find.byType(Transform)).first).transform.storage[0];
    expect(scale, closeTo(0.97, 0.01));
    await g.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(rec, [Haptic.selection]);
    await tester.longPressAt(tester.getCenter(find.byKey(const Key('a'))));
    await tester.pumpAndSettle();
    expect(longs, 1);
    await tester.tap(find.byKey(const Key('b')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('TButton — 로딩이어도 폭·높이 그대로, L 56 · M 44 · S 누름 44', (tester) async {
    Widget row(bool loading) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TButton('여행 만들기', key: const Key('l'), loading: loading, onPressed: () {}),
            TButton('저장', key: const Key('m'), size: TButtonSize.m, onPressed: () {}),
            TButton('맞아요', key: const Key('s'), size: TButtonSize.s, onPressed: () {}),
          ]),
        );
    await _pump(tester, row(false));
    final before = tester.getSize(find.byKey(const Key('l')));
    expect(before.height, 56);
    expect(tester.getSize(find.byKey(const Key('m'))).height, 44);
    expect(tester.getSize(find.byKey(const Key('s'))).height, 44);
    await tester.pumpWidget(goldenApp(row(true)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(find.byKey(const Key('l'))), before);
    expect(find.byType(WaitDots), findsOneWidget);
  });

  testWidgets('TIconButton·TTextButton — 접근 이름, 누름 상자 44', (tester) async {
    final h = tester.ensureSemantics();
    var n = 0;
    await _pump(tester, Center(child: Row(mainAxisSize: MainAxisSize.min, children: [TIconButton(TI.more, label: '더보기', onPressed: () => n++), TTextButton('나중에 할게요', onPressed: () => n++)])));
    expect(find.bySemanticsLabel('더보기'), findsOneWidget);
    expect(tester.getSize(find.byType(TIconButton)).height, greaterThanOrEqualTo(44));
    await tester.tap(find.byType(TIconButton));
    await tester.tap(find.text('나중에 할게요'));
    await tester.pumpAndSettle();
    expect(n, 2);
    h.dispose();
  });

  testWidgets('TChip·ChipRow — 고르면 selection 햅틱, 줄의 가로 끌기 시작 x ≥ kBackEdge', (tester) async {
    final rec = recordHaptics(tester);
    var sel = -1;
    await _pump(tester, ChipRow([for (var i = 0; i < 8; i++) TChip('종류 $i', count: i, onTap: () => sel = i)]));
    expect(tester.getSize(find.byType(ChipRow)).height, 52);
    expect(tester.getTopLeft(find.byType(TChip).first).dx, greaterThanOrEqualTo(kBackEdge));
    await tester.tap(find.text('종류 1'));
    await tester.pumpAndSettle();
    expect(sel, 1);
    expect(rec, [Haptic.selection]);
  });

  testWidgets('Segmented·TabStrip — 탭 역할·선택·이름, 바꾸면 selection 햅틱 + 미끄러짐', (tester) async {
    final h = tester.ensureSemantics();
    final rec = recordHaptics(tester);
    var seg = 0, tab = 0;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, set) => Column(children: [
          Segmented(const [SegmentItem('목록', icon: TI.list), SegmentItem('지도', icon: TI.map)], index: seg, onChanged: (i) => set(() => seg = i)),
          TabStrip(const [TabItem('장소', count: 9), TabItem('일정'), TabItem('준비물')], index: tab, onChanged: (i) => set(() => tab = i)),
        ]),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('목록, 2개 중 1번째'));
    expect(node.getSemanticsData().role, SemanticsRole.tab);
    expect(node.getSemanticsData().flagsCollection.isSelected.toString(), contains('isTrue'));
    await tester.tap(find.text('지도'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(seg, 1);
    await tester.pumpAndSettle();
    await tester.tap(find.text('일정'));
    await tester.pumpAndSettle();
    expect(tab, 1);
    expect(rec, [Haptic.selection, Haptic.selection]);
    expect(find.bySemanticsLabel('장소 9, 3개 중 1번째'), findsOneWidget);
    h.dispose();
  });

  testWidgets('행 묶음 — ListRow·InfoRow·MenuRow·SoonRow·SectionHeader·JaText', (tester) async {
    final h = tester.ensureSemantics();
    final rec = recordHaptics(tester);
    var n = 0;
    await _pump(
      tester,
      ListView(children: [
        ListRow(title: '규카츠 모토무라', meta: '식당 · 시부야', onTap: () => n++),
        const InfoRow(TI.address, Text('도쿄도 시부야구')),
        MenuRow(TI.trash, '여행에서 빼기', danger: true, onTap: () => n++),
        const SoonRow(SoonId.saveDelete),
        const SectionHeader('함께하는 사람', note: '3명'),
        const JaText('牛かつもと村'),
      ]),
    );
    expect(tester.getSize(find.byType(ListRow)).height, greaterThanOrEqualTo(64));
    expect(tester.getSize(find.byType(MenuRow)).height, 52);
    expect(tester.getSize(find.byType(SoonRow)).height, 52);
    expect(tester.getSize(find.byType(SectionHeader)).height, 44);
    expect(find.bySemanticsLabel('저장 삭제, 준비 중'), findsOneWidget);
    await tester.tap(find.byType(SoonRow), warnIfMissed: false);
    await tester.tap(find.text('규카츠 모토무라'));
    await tester.tap(find.text('여행에서 빼기'));
    await tester.pumpAndSettle();
    expect(n, 2);
    expect(rec, isEmpty, reason: '준비 중 줄·행 누름은 햅틱 없음');
    final ja = tester.widget<Text>(find.text('牛かつもと村'));
    expect(ja.style?.locale, const Locale('ja', 'JP'));
    h.dispose();
  });

  testWidgets('TField — 글자 수 표시, 오류가 오면 흔들림 + error 햅틱 + 테두리', (tester) async {
    final rec = recordHaptics(tester);
    String? err;
    late StateSetter set;
    await _pump(
      tester,
      Padding(
        padding: const EdgeInsets.all(20),
        child: StatefulBuilder(builder: (context, s) {
          set = s;
          return TField(label: '닉네임', placeholder: '여행 친구들이 볼 이름', max: 20, error: err);
        }),
      ),
    );
    expect(find.text('0/20'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '지우');
    await tester.pump();
    expect(find.text('2/20'), findsOneWidget);
    set(() => err = '이미 쓰는 닉네임이에요');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final dx = tester.widget<Transform>(find.descendant(of: find.byType(TField), matching: find.byType(Transform)).first).transform.getTranslation().x;
    expect(dx, isNot(0));
    await tester.pumpAndSettle();
    expect(find.text('이미 쓰는 닉네임이에요'), findsOneWidget);
    expect(rec, [Haptic.error]);
  });

  testWidgets('Avatar·AvatarStack·IgAvatar·TBadge', (tester) async {
    final h = tester.ensureSemantics();
    await _pump(
      tester,
      const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Avatar('지우', size: 48),
          AvatarStack(['지우', '민준', '서연', '하준', '도윤', '예준']),
          IgAvatar(username: '@jiwoo'),
          TBadge('D-38', tone: BadgeTone.accent),
        ]),
      ),
    );
    expect(find.text('지'), findsWidgets);
    expect(find.text('+2'), findsOneWidget);
    expect(find.bySemanticsLabel('지우, 민준, 서연, 하준, 도윤, 예준'), findsOneWidget);
    expect(find.text('J'), findsOneWidget);
    expect(tester.getSize(find.byType(TBadge)).height, 24);
    h.dispose();
  });

  testWidgets('Skeleton — DelayedSkeleton 200ms 규칙(그 전 빈칸 → 스켈레톤 → 내용 바로)', (tester) async {
    var shown = false;
    Widget w(bool loading) => SkeletonScope(
          child: DelayedSkeleton(
            loading: loading,
            onSkeletonShown: () => shown = true,
            skeleton: const Column(children: [SkBox(h: 40), SkRows(2), SkCodeCells(), SizedBox(height: 300, child: SkReelGrid(2))]),
            child: const Text('내용'),
          ),
        );
    await _pump(tester, w(true));
    expect(find.byType(SkBox), findsNothing);
    await tester.pump(const Duration(milliseconds: 199));
    expect(find.byType(SkBox), findsNothing);
    await tester.pump(const Duration(milliseconds: 2));
    expect(find.byType(SkBox), findsWidgets);
    expect(shown, isTrue);
    await tester.pumpWidget(goldenApp(w(false)));
    await tester.pump();
    expect(find.text('내용'), findsOneWidget);
    expect(find.byType(SkBox), findsNothing);
  });

  testWidgets('StatusView·StatusPreset·ErrorView — 문구·장면·행동', (tester) async {
    var retried = 0;
    await _pump(
      tester,
      Column(children: [
        Expanded(child: StatusPreset(StatusKind.server, action: StatusAction('다시 시도', () => retried++), scenePlay: false)),
        ErrorView(const ApiError(0, ApiCode.offline, '오프라인'), retry: () => retried++, minHeight: 120),
      ]),
    );
    expect(find.text('잠시 문제가 생겼어요'), findsOneWidget);
    expect(find.text('인터넷 연결이 끊겼어요'), findsOneWidget);
    expect(tester.getSize(find.byType(ErrorView)).height, greaterThanOrEqualTo(120));
    await tester.tap(find.text('다시 시도').first);
    await tester.tap(find.text('다시 시도').last);
    await tester.pump();
    expect(retried, 2);
  });

  testWidgets('CtaBar — 위 선·아래 안전 영역(떠 있는 시트 안에서는 빼기)·after 줄 44', (tester) async {
    await _pump(
      tester,
      Column(children: [
        const Spacer(),
        CtaBar(key: const Key('page'), after: TTextButton('나중에 할게요', onPressed: () {}), children: [TButton('DM 보내러 가기', onPressed: () {})]),
        InFloatingSheet(child: CtaBar(key: const Key('sheet'), children: [TButton('저장', onPressed: () {})])),
      ]),
    );
    // page: 12 + 56 + 44(after) + 12 + 34(안전 영역) + 1(선)
    expect(tester.getSize(find.byKey(const Key('page'))).height, 12 + 56 + 44 + 12 + 34 + 1);
    expect(tester.getSize(find.byKey(const Key('sheet'))).height, 12 + 56 + 12 + 1);
  });

  testWidgets('Disclosure — 머리 52, 펼침·접힘', (tester) async {
    await _pump(tester, const Disclosure('자세히 보기', child: SizedBox(height: 80, child: Text('내용'))));
    expect(tester.getSize(find.byType(Disclosure)).height, 52);
    await tester.tap(find.text('자세히 보기'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Disclosure)).height, 52 + 80);
  });

  testWidgets('ProgressRoute — 값이 바뀌면 450ms 동안 이어 감, 이름·값 읽음', (tester) async {
    final h = tester.ensureSemantics();
    var v = 0.2;
    late StateSetter set;
    await _pump(tester, StatefulBuilder(builder: (context, s) {
      set = s;
      return ProgressRoute(value: v, label: '준비물', valueText: '10개 중 2개');
    }));
    expect(find.bySemanticsLabel('준비물'), findsOneWidget);
    set(() => v = 0.8);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 460));
    expect(tester.binding.hasScheduledFrame, isFalse);
    h.dispose();
  });

  testWidgets('VoteControl — 칸마다 햅틱(좋아요 light · 글쎄 selection · 꼭 medium), 같은 칸 = 취소(null)', (tester) async {
    final rec = recordHaptics(tester);
    Votes votes = const Votes(like: 2, must: 1);
    VoteValue? mine;
    final calls = <VoteValue?>[];
    late StateSetter set;
    await _pump(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: StatefulBuilder(builder: (context, s) {
          set = s;
          return VoteControl(votes: votes, mine: mine, onVote: (v) {
            calls.add(v);
            set(() {
              votes = votes.apply(mine, v);
              mine = v;
            });
          });
        }),
      ),
    );
    expect(tester.getSize(find.byType(VoteControl)).height, 44);
    Future<void> tapAndWait(String label) async {
      await tester.tap(find.text(label));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    await tapAndWait('좋아요');
    await tapAndWait('좋아요');
    await tapAndWait('글쎄');
    await tapAndWait('꼭');
    expect(calls, [VoteValue.like, null, VoteValue.dislike, VoteValue.must]);
    expect(rec, [Haptic.light, Haptic.selection, Haptic.selection, Haptic.medium]);
    expect(find.text('2'), findsWidgets);
  });

  testWidgets('TopBar·OfflineBand — 띠는 바 아래에 붙고 바 버튼을 덮지 않음, inset 36', (tester) async {
    final off = ValueNotifier(true);
    var back = 0;
    late BuildContext ctx;
    await _pump(
      tester,
      OfflineScope(
        offline: off,
        child: Builder(builder: (context) {
          ctx = context;
          return Stack(children: [TopBar(title: '도쿄 먹방', onLeading: () => back++, actions: [TIconButton(TI.more, label: '더보기', onPressed: () {})])]);
        }),
      ),
    );
    await tester.pumpAndSettle();
    expect(OfflineBand.inset(ctx), 36);
    final band = tester.getRect(find.byType(OfflineBand));
    expect(band.top, 47 + 56);
    expect(band.height, 36);
    // 바 버튼 가운데 누름이 버튼에 닿음
    await tester.tap(find.bySemanticsLabel('뒤로'));
    await tester.pump();
    expect(back, 1);
    off.value = false;
    await tester.pumpAndSettle();
    expect(OfflineBand.inset(ctx), 0);
  });

  testWidgets('Toast — 기준선(ToastAnchor) 위에 뜨고 2.2초 뒤 사라짐, 새 것은 바꿔치기, 밖은 누름을 막지 않음', (tester) async {
    var hit = 0;
    await _pump(
      tester,
      ToastAnchor(
        bottom: 200,
        child: Stack(children: [
          Positioned(left: 0, right: 0, bottom: 0, height: 120, child: GestureDetector(onTap: () => hit++, child: const ColoredBox(color: Colors.transparent))),
        ]),
      ),
    );
    toast('초대 링크를 복사했어요');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('초대 링크를 복사했어요'), findsOneWidget);
    final r = tester.getRect(find.text('초대 링크를 복사했어요'));
    expect(r.bottom, lessThan(844 - 200));
    toast('여행에 담았어요', tone: ToastTone.success);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('초대 링크를 복사했어요'), findsNothing);
    expect(find.text('여행에 담았어요'), findsOneWidget);
    await tester.tapAt(const Offset(195, 800));
    expect(hit, 1);
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();
    expect(find.text('여행에 담았어요'), findsNothing);
  });

  testWidgets('LargeTitleScaffold·PinRefresh — 40 넘게 내리면 작은 제목, 72 넘게 당기면 light + onRefresh', (tester) async {
    final rec = recordHaptics(tester);
    var refreshed = 0;
    await _pump(
      tester,
      LargeTitleScaffold(
        title: const Text('장소 6곳'),
        subtitle: const Text('인스타 @jiwoo.trip 연결됨'),
        pinned: ChipRow([TChip('전체', selected: true, onTap: () {})]),
        onRefresh: () async => refreshed++,
        slivers: [SliverList.builder(itemCount: 40, itemBuilder: (_, i) => SizedBox(height: 60, child: Text('줄 $i')))],
      ),
    );
    expect(find.text('장소 6곳'), findsNWidgets(2));
    final small = find.ancestor(of: find.text('장소 6곳').last, matching: find.byType(AnimatedOpacity));
    expect(tester.widget<AnimatedOpacity>(small).opacity, 0);
    // 고정 줄 y = 위 안전 영역 + 52 + 40 + 4 + 18 + 8
    expect(tester.getTopLeft(find.byType(ChipRow)).dy, 47 + 52 + 40 + 4 + 18 + 8);
    await tester.drag(find.text('줄 3'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(small).opacity, 1);
    // 고정 줄이 머리 줄 아래에 붙음
    expect(tester.getTopLeft(find.byType(ChipRow)).dy, 47 + 52);
    await tester.drag(find.text('줄 5'), const Offset(0, 200));
    await tester.pumpAndSettle();
    // 맨 위로 돌아온 뒤 문턱 넘게 당김
    final g = await tester.startGesture(tester.getCenter(find.text('줄 1')));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(refreshed, 1);
    expect(rec, contains(Haptic.light));
    expect(find.byType(PinRefresh), findsOneWidget);
  });
}
