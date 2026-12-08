// R2 장소 담기 · R3 여행 지도 · R7 담당자 · R8 항목 메뉴 · R9 이름 바꾸기(명세 §7 R2·R3·R7·R8·R9, W4). 서명(§11.2)은 바꾸지 않는다.
// 문구는 웹 screens/trip/sheets/{pick-saves,assignee,item-menu}.tsx 그대로.
import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../copy/copy.dart' show kPlacesLoadFailText;
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../platform/haptics.dart';
import '../../ui/graphics/flight_host.dart';
import '../../ui/graphics/scenes/empty_scene.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/motion/motion.dart';
import '../../ui/reel/reel_card.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/sheets/pill_menu.dart';
import '../../ui/sheets/pill_sheet.dart';
import '../../ui/sheets/preview_menu.dart';
import '../../ui/sheets/prompt_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/badge.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/cta_bar.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/run_action.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/status_view.dart';
import '../../ui/widgets/toast.dart';
import '../../util/format.dart';
import '../places/howto_sheet.dart';
import 'trip_map_screen.dart';

// ===========================================================================
// R2 장소 담기
// ===========================================================================

/// 시트 제목: 고를 것이 있으면 질문, 없으면 결과 문장(웹 PICK_TITLE)
const kPickTitle = '어떤 장소를 담을까요?';
const kPickTitleNone = '아직 저장한 장소가 없어요';
const kPickTitleAll = '저장한 장소를 모두 담았어요';
const _kPickSubNone = '릴스를 보내면 여기서 골라 담을 수 있어요';
const _kPickSubAll = '릴스를 더 보내면 여기서 골라 담을 수 있어요';
const _kHowto = '릴스 보내는 법 보기';

/// 후보 묶음: 이 여행 도시(또는 도시 모름 여행) → 도시를 모르는 장소 → 다른 도시(도시마다 묶음, 각각 최신순)
class PickCandidates {
  const PickCandidates({required this.total, required this.list, required this.city});

  /// 내 장소 수(a, not_place 제외)
  final int total;

  /// 이 여행에 담을 수 있는 후보(b)
  final List<Save> list;
  final String? city;
}

String? _cityOf(Save s) {
  final c = (s.place.city ?? '').trim();
  return c.isEmpty ? null : c;
}

/// 웹 pick-saves candidates 그대로
PickCandidates pickCandidates(List<Save> saves, int tripId, Set<int> inTrip, String? city) {
  int away(Save s) {
    final own = _cityOf(s);
    return city == null || own == city ? 0 : (own != null ? 2 : 1);
  }

  final list = [
    for (final s in saves)
      if (s.place.status != PlaceStatus.notPlace && !(s.tripIds ?? const <int>[]).contains(tripId) && !inTrip.contains(s.id)) s,
  ]..sort((x, y) {
      final a = away(x).compareTo(away(y));
      if (a != 0) return a;
      // 다른 도시끼리는 도시 이름으로 묶는다(묶음 위 SectionHeader) — 같은 도시 안에서는 최신순
      if (away(x) == 2) {
        final c = _cityOf(x)!.compareTo(_cityOf(y)!);
        if (c != 0) return c;
      }
      return y.createdAt.compareTo(x.createdAt);
    });
  return PickCandidates(total: placeCount(saves), list: list, city: city);
}

String pickSubText(PickCandidates c) => '저장한 장소 ${c.total}곳 중 ${c.list.length}곳을 담을 수 있어요';

/// 시트 안 상태(본문과 알약 자리 주 버튼이 함께 본다)
class _PickState extends ChangeNotifier {
  _PickState(this.tripId);
  final int tripId;
  final List<int> picked = [];

  /// [n곳 담기]를 누른 순간의 모습(닫힐 때까지 이것으로)
  PickCandidates? frozen;
  bool busy = false;

  /// 담기 성공 → 버튼에 체크
  bool done = false;

  /// 지금 본문의 모드('pick' · 'none' · 'all' · 'loading')
  String mode = 'loading';
  final Map<int, GlobalKey> cardKeys = {};
  final GlobalKey ctaKey = GlobalKey();

  void toggle(int id) {
    if (busy || frozen != null) return;
    picked.contains(id) ? picked.remove(id) : picked.add(id);
    Haptics.selection();
    notifyListeners();
  }

  void setMode(String m) {
    if (mode == m) return;
    mode = m;
    scheduleMicrotask(notifyListeners);
  }

  void changed() => notifyListeners();
}

/// R2 장소 담기(PillSheet, 높이 = maxSheetH). from = 빈 상태 버튼 사각(없으면 알약 + 에서)
Future<void> showPickSaves(BuildContext context, int tripId, {Rect? from}) {
  final st = _PickState(tripId);
  return showPillSheet<void>(
    context,
    height: maxSheetHeight(context),
    from: from,
    semanticsLabel: kPickTitle,
    body: (context) => _PickBody(st: st),
    cta: PillCta.custom((context) => _PickCta(st: st)),
  );
  // st는 닫히는 애니메이션 동안에도 본문이 쓰므로 여기서 dispose하지 않는다(듣는 쪽이 모두 사라지면 함께 버려짐)
}

class _PickBody extends ConsumerStatefulWidget {
  const _PickBody({required this.st});
  final _PickState st;

  @override
  ConsumerState<_PickBody> createState() => _PickBodyState();
}

class _PickBodyState extends ConsumerState<_PickBody> {
  _PickState get st => widget.st;

  @override
  void initState() {
    super.initState();
    st.addListener(_on);
  }

  @override
  void dispose() {
    st.removeListener(_on);
    super.dispose();
  }

  void _on() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final saves = ref.watch(savesProvider);
    final d = ref.watch(cachedProvider(ResKey.trip(st.tripId))).data as TripDetail?;
    final inTrip = {for (final p in d?.places ?? const <TripPlace>[]) p.save.id};
    final city = (d?.trip.city ?? '').trim().isEmpty ? null : d!.trip.city.trim();
    final live = saves.data == null ? null : pickCandidates(saves.data!, st.tripId, inTrip, city);
    final cand = st.frozen ?? live;
    final mode = cand == null ? (saves.failed ? 'error' : 'loading') : (cand.total == 0 ? 'none' : (cand.list.isEmpty ? 'all' : 'pick'));
    st.setMode(mode);
    // 고른 것 중 후보에서 사라진 것(폴링으로 담김 등)은 뺀다
    if (cand != null && st.frozen == null) st.picked.removeWhere((id) => !cand.list.any((s) => s.id == id));

    final title = switch (mode) {
      'none' => kPickTitleNone,
      'all' => kPickTitleAll,
      _ => kPickTitle,
    };
    final sub = mode == 'pick' ? pickSubText(cand!) : (mode == 'none' ? _kPickSubNone : (mode == 'all' ? _kPickSubAll : null));

    final head = Padding(
      padding: const EdgeInsets.fromLTRB(T.s5, 0, T.s5, T.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: t.title2.copyWith(color: c.text1))),
          const SizedBox(height: T.s1),
          // 부제 자리는 늘 잡아 둔다(모드가 바뀌어도 높이 고정)
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: (t.caption.fontSize ?? 13) * (t.caption.height ?? 1.4)),
            child: Text(sub ?? '', style: t.caption.copyWith(color: c.text2), maxLines: 2),
          ),
        ],
      ),
    );

    Widget body;
    switch (mode) {
      case 'loading':
        body = const DelayedSkeleton(loading: true, skeleton: _PickSkeleton(n: 6), child: SizedBox.shrink());
      case 'error':
        body = ErrorView(saves.error!, retry: () => unawaited(ref.read(savesProvider.notifier).refresh().then((_) {}, onError: (_) {})), inlineTitle: kPlacesLoadFailText, minHeight: 216);
      case 'none':
        body = const Center(child: _PickStatusArt(kind: _PickArt.none));
      case 'all':
        body = const Center(child: _PickStatusArt(kind: _PickArt.all));
      default:
        body = _PickGrid(st: st, cand: cand!);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        Expanded(child: body),
      ],
    );
  }
}

enum _PickArt { none, all }

/// 빈 상태 그림(시트 안 — 제목·부제는 시트 머리가 맡음, 같은 크기 제목을 하나 더 두지 않음)
/// 저장 0 = 장소 장면(EmptyScene) / 모두 담김 = 체크 원(success)
class _PickStatusArt extends StatelessWidget {
  const _PickStatusArt({required this.kind});
  final _PickArt kind;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: kind == _PickArt.none
            ? const EmptyScene(kind: EmptySceneKind.places)
            : TripinIcon(TI.checkCircle, size: 64, color: TripinColors.of(context).success),
      );
}

class _PickSkeleton extends StatelessWidget {
  const _PickSkeleton({required this.n});
  final int n;

  @override
  Widget build(BuildContext context) => SkeletonScope(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (var i = 0; i < n; i++) const SkBox(w: 104, h: 185, r: T.rReel)],
          ),
        ),
      );
}

/// 후보 격자: ReelCard s 3열(시트 폭 358 안 옆 15, 사이 8, 줄 사이 8). 다른 도시 묶음 위에 도시 이름.
class _PickGrid extends StatelessWidget {
  const _PickGrid({required this.st, required this.cand});
  final _PickState st;
  final PickCandidates cand;

  @override
  Widget build(BuildContext context) {
    // 묶음: 도시가 같거나 모르는 곳(첫 묶음) / 다른 도시마다
    final groups = <({String? city, List<Save> saves})>[];
    for (final s in cand.list) {
      final own = _cityOf(s);
      final away = cand.city != null && own != null && own != cand.city;
      final key = away ? own : null;
      if (groups.isEmpty || groups.last.city != key) {
        groups.add((city: key, saves: [s]));
      } else {
        groups.last.saves.add(s);
      }
    }
    return CustomScrollView(
      physics: const ClampingScrollPhysics(),
      slivers: [
        for (final g in groups) ...[
          if (g.city != null) SliverToBoxAdapter(child: SectionHeader(g.city!)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(15, 6, 15, T.s1),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 104 / 185,
              ),
              itemCount: g.saves.length,
              itemBuilder: (context, i) {
                final s = g.saves[i];
                return _PickCard(
                  key: ValueKey('pick-${s.id}'),
                  save: s,
                  picked: st.picked.contains(s.id),
                  cardKey: st.cardKeys.putIfAbsent(s.id, GlobalKey.new),
                  onTap: () => st.toggle(s.id),
                );
              },
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: T.s4)),
      ],
    );
  }
}

/// 고르기 카드: 누르면 0.94배로 남음 + 오른쪽 위 체크 원 24(ink + 흰 체크, Springs.pop) + selection. 꾹 = 미리보기만(메뉴 없음).
class _PickCard extends StatefulWidget {
  const _PickCard({super.key, required this.save, required this.picked, required this.cardKey, required this.onTap});
  final Save save;
  final bool picked;
  final GlobalKey cardKey;
  final VoidCallback onTap;

  @override
  State<_PickCard> createState() => _PickCardState();
}

class _PickCardState extends State<_PickCard> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, value: widget.picked ? 1 : 0, upperBound: 2);

  @override
  void didUpdateWidget(_PickCard old) {
    super.didUpdateWidget(old);
    if (widget.picked == old.picked) return;
    if (reduceMotion(context)) {
      _pop.value = widget.picked ? 1 : 0;
    } else if (widget.picked) {
      _pop.value = 0;
      _pop.springTo(1, Springs.pop);
    } else {
      unawaited(_pop.animateTo(0, duration: Dur.fast, curve: Ease.out));
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _preview() {
    final rect = globalRectOfKey(widget.cardKey);
    if (rect == null) return;
    Haptics.medium();
    unawaited(showPreviewMenu(
      context,
      preview: FittedBox(child: SizedBox.fromSize(size: T.reelPreview, child: ReelCard(save: widget.save, size: ReelSize.m, bare: true))),
      from: rect,
      entries: const [],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    return Semantics(
      button: true,
      checked: widget.picked,
      label: widget.save.title,
      customSemanticsActions: {const CustomSemanticsAction(label: '고르기'): widget.onTap},
      excludeSemantics: true,
      child: Pressable(
        onTap: widget.onTap,
        onLongPress: _preview,
        button: false,
        child: AnimatedScale(
          scale: widget.picked ? 0.94 : 1,
          duration: reduceMotion(context) ? Duration.zero : Dur.fast,
          curve: Ease.out,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              KeyedSubtree(key: widget.cardKey, child: ReelCard(save: widget.save, size: ReelSize.s)),
              // 고른 카드 테두리(ink 2)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: widget.picked ? 1 : 0,
                    duration: Dur.fast,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(T.rReel),
                        border: Border.all(color: c.ink, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
              // 체크 원은 카드 모서리에 걸쳐(위 오른쪽 −6) — 카드 안 길이 칩을 덮지 않게
              Positioned(
                top: -6,
                right: -6,
                child: AnimatedBuilder(
                  animation: _pop,
                  builder: (context, child) => _pop.value <= 0.01
                      ? const SizedBox(width: 24, height: 24)
                      : Transform.scale(scale: _pop.value, child: child),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle, border: Border.all(color: c.raised, width: 2)),
                    alignment: Alignment.center,
                    child: TripinIcon(TI.check, size: 14, color: c.onInk, stroke: 2.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 위젯 키의 화면 전역 사각
Rect? globalRectOfKey(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// 알약 자리 주 버튼: '{n}곳 담기'(0이면 흐린 '담을 곳을 골라 주세요') / 저장 0 = [릴스 보내는 법 보기] / 모두 담김 = [닫기]
class _PickCta extends ConsumerStatefulWidget {
  const _PickCta({required this.st});
  final _PickState st;

  @override
  ConsumerState<_PickCta> createState() => _PickCtaState();
}

class _PickCtaState extends ConsumerState<_PickCta> with SingleTickerProviderStateMixin {
  _PickState get st => widget.st;
  late final AnimationController _check;

  @override
  void initState() {
    super.initState();
    _check = AnimationController(vsync: this, duration: Dur.fast);
    st.addListener(_on);
  }

  @override
  void dispose() {
    st.removeListener(_on);
    _check.dispose();
    super.dispose();
  }

  void _on() {
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    if (st.busy || st.picked.isEmpty) return;
    final d = ref.read(cachedProvider(ResKey.trip(st.tripId))).data as TripDetail?;
    final saves = ref.read(cachedSavesProvider) ?? const <Save>[];
    final inTrip = {for (final p in d?.places ?? const <TripPlace>[]) p.save.id};
    final city = (d?.trip.city ?? '').trim().isEmpty ? null : d!.trip.city.trim();
    st.frozen = pickCandidates(saves, st.tripId, inTrip, city);
    st.busy = true;
    st.changed();
    final ids = List<int>.of(st.picked);
    final actions = ref.read(actionsProvider);
    var added = 0;
    final ok = await runAction(context, () async => added = await actions.addPlacesToTrip(st.tripId, ids), successHaptic: null);
    if (!mounted) return;
    if (!ok) {
      st.frozen = null;
      st.busy = false;
      st.changed();
      return;
    }
    await _celebrate(ids);
    if (!mounted) return;
    SheetScope.close<void>(context);
    toast('$added곳을 담았어요', tone: ToastTone.success);
    Haptics.success();
  }

  /// 성공 연출: 고른 카드 중 화면에 보이는 것(최대 3) 원 24로 줄며 주 버튼 가운데로 호(450ms, 60ms 간격) → 버튼에 체크(150ms).
  /// 시트 접힘(300ms)은 라우트가 한다. 전체 1.2초 안. 줄이기·비행 호스트 없음 → 체크만.
  Future<void> _celebrate(List<int> ids) async {
    final host = FlightHost.current;
    final target = globalRectOfKey(st.ctaKey);
    final reduce = reduceMotion(context);
    final flights = <Future<void>>[];
    if (host != null && target != null && !reduce) {
      final hostBox = host.context.findRenderObject();
      Offset toHost(Offset g) => hostBox is RenderBox && hostBox.attached ? hostBox.globalToLocal(g) : g;
      final screen = Offset.zero & MediaQuery.sizeOf(context);
      final visible = <(Save, Rect)>[];
      final saves = st.frozen?.list ?? const <Save>[];
      for (final id in ids) {
        final key = st.cardKeys[id];
        final r = key == null ? null : globalRectOfKey(key);
        Save? s;
        for (final x in saves) {
          if (x.id == id) s = x;
        }
        if (r != null && s != null && screen.overlaps(r) && r.top < target.top - 8) visible.add((s, r));
        if (visible.length == 3) break;
      }
      final end = toHost(target.center);
      for (var i = 0; i < visible.length; i++) {
        final (save, rect) = visible[i];
        final a = toHost(rect.topLeft) & rect.size;
        flights.add(Future<void>.delayed(Stagger.of(i), () {
          return host.launch(
            Flight(
              kind: 'pick-$i',
              duration: Dur.slow,
              builder: (context, t) {
                final q = Ease.inOut.transform(t);
                final shrink = (t / 0.4).clamp(0.0, 1.0);
                final w = a.width + (24 - a.width) * Ease.out.transform(shrink);
                final h = a.height + (24 - a.height) * Ease.out.transform(shrink);
                final start = a.center;
                final mid = Offset.lerp(start, end, 0.5)! - Offset(0, (end - start).distance * 0.35);
                final u = 1 - q;
                final p = start * (u * u) + mid * (2 * u * q) + end * (q * q);
                return Positioned(
                  left: p.dx - w / 2,
                  top: p.dy - h / 2,
                  width: w,
                  height: h,
                  child: ReelFlight(save: save, radius: T.rReel + (12 - T.rReel) * shrink),
                );
              },
            ),
          );
        }));
      }
    }
    await Future.wait(flights);
    if (!mounted) return;
    st.done = true;
    st.changed();
    if (reduce) {
      _check.value = 1;
    } else {
      await _check.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final mode = st.mode;
    Widget btn;
    if (st.done) {
      btn = Container(
        height: 48,
        decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(24)),
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _check,
          builder: (context, _) => ClipRect(
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: Ease.inOut.transform(_check.value),
              child: TripinIcon(TI.check, size: 24, color: c.onInk, stroke: 2.5),
            ),
          ),
        ),
      );
    } else if (mode == 'none') {
      btn = PillCtaButton(_kHowto, onPressed: () {
        final from = globalRectOfKey(st.ctaKey);
        final nav = Navigator.of(context, rootNavigator: true);
        SheetScope.close<void>(context);
        // 시트가 닫힌 뒤 장소 더하기 시트(P6)를 그 버튼 자리에서
        unawaited(Future<void>.delayed(const Duration(milliseconds: 320), () {
          if (nav.mounted) unawaited(showHowtoSheet(nav.context, from: from));
        }));
      });
    } else if (mode == 'all') {
      btn = PillCtaButton('닫기', onPressed: () => SheetScope.close<void>(context));
    } else {
      final n = st.picked.length;
      btn = PillCtaButton(
        n > 0 ? '$n곳 담기' : '담을 곳을 골라 주세요',
        loading: st.busy,
        onPressed: n > 0 && mode == 'pick' ? () => unawaited(_submit()) : null,
      );
    }
    return KeyedSubtree(key: st.ctaKey, child: btn);
  }
}

// ===========================================================================
// R3 여행 지도
// ===========================================================================

/// R3 여행 지도(지금 가지 Navigator — 여행 상세가 장소 탭 가지에 있을 수 있음). 알약 숨김.
Future<void> openTripMap(BuildContext context, int tripId, {int? dayIndex, int? focusTpId}) =>
    pushTripMap(context, tripId, dayIndex: dayIndex, focusTpId: focusTpId);

// ===========================================================================
// R7 담당자
// ===========================================================================

/// 조사는 괄호 앞 낱말에 붙인다: '여권 (유효기간 6개월 이상)' → '여권'의 받침으로 '은'(웹 assignee.tsx topicParticle)
String topicParticle(String title) {
  final base = title.replaceFirst(RegExp(r'\s*[(\[{（【][^()\[\]{}（）【】]*[)\]}）】]\s*$'), '').trim();
  final b = base.isEmpty ? title.trim() : base;
  return josa(b, JosaPair.eunNeun).substring(b.length);
}

/// R7 제목: '{항목}{은/는} 누가 챙길까요?'
String assigneeTitle(String title) => '$title${topicParticle(title)} 누가 챙길까요?';

/// R7 담당자: 멤버 줄(Avatar 40 + 이름 + 라디오 24). 고르면 라디오가 바로 옮겨 가고 그 줄 점 세 개(시트 입력 잠금)
/// → setAssignee 성공 → 닫힘 → 토스트 / 실패 → 라디오 되돌림 + 토스트 + error(시트 열린 채). [담당 지우기](tertiary).
/// 높이 = min(96 + 64 × 멤버 수 + (담당 있음 ? 72 : 0) + 24, maxSheetH) — 열 때 한 번 정함.
Future<void> showAssignee(BuildContext context, int tripId, ChecklistItem item) {
  final container = ProviderScope.containerOf(context, listen: false);
  final d = container.read(cacheProvider).peek<TripDetail>(ResKey.trip(tripId));
  final members = d?.members.length ?? 1;
  final h = 96.0 + 64 * members + (item.assigneeId != null ? 72 : 0) + 24;
  final max = maxSheetHeight(context);
  return showSheet<void>(
    context,
    height: SheetHeight.fixed(h < max ? h : max),
    semanticsLabel: assigneeTitle(item.title),
    builder: (context) => _AssigneeBody(tripId: tripId, start: item),
  );
}

class _AssigneeBody extends ConsumerStatefulWidget {
  const _AssigneeBody({required this.tripId, required this.start});
  final int tripId;
  final ChecklistItem start;

  @override
  ConsumerState<_AssigneeBody> createState() => _AssigneeBodyState();
}

class _AssigneeBodyState extends ConsumerState<_AssigneeBody> {
  /// 기다리는 멤버(라디오는 이미 그 사람)
  int? _picking;
  bool _clearing = false;
  final ValueNotifier<bool> _clearBusy = ValueNotifier(false);

  @override
  void dispose() {
    _clearBusy.dispose();
    super.dispose();
  }

  bool get _locked => _picking != null || _clearing;

  Future<void> _pick(ChecklistItem item, Member m, User? me) async {
    if (_locked) return;
    if (item.assigneeId == m.id) {
      SheetScope.close<void>(context);
      return;
    }
    Haptics.selection();
    setState(() => _picking = m.id);
    final actions = ref.read(actionsProvider);
    final ok = await runAction(context, () => actions.setAssignee(widget.tripId, item.id, m), successHaptic: null);
    if (!mounted) return;
    if (!ok) {
      setState(() => _picking = null);
      return;
    }
    SheetScope.close<void>(context);
    toast(me != null && m.id == me.id ? '내가 챙기기로 했어요' : '${m.nickname}님이 챙기기로 했어요', tone: ToastTone.success);
  }

  Future<void> _clear(ChecklistItem item) async {
    if (_locked) return;
    setState(() => _clearing = true);
    final actions = ref.read(actionsProvider);
    final ok = await runAction(context, () => actions.setAssignee(widget.tripId, item.id, null), successHaptic: null, busy: _clearBusy);
    if (!mounted) return;
    if (!ok) {
      setState(() => _clearing = false);
      return;
    }
    SheetScope.close<void>(context);
    toast('담당을 지웠어요', tone: ToastTone.success);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final d = ref.watch(cachedProvider(ResKey.trip(widget.tripId))).data as TripDetail?;
    final me = ref.watch(sessionProvider).user;
    var item = widget.start;
    for (final i in d?.checklist ?? const <ChecklistItem>[]) {
      if (i.id == widget.start.id) item = i;
    }
    final members = d?.members ?? const <Member>[];
    final shown = _picking ?? item.assigneeId;
    return AppSheetBody(
      // 낱말 가운데서 줄이 바뀌지 않게(웹 word-break: keep-all)
      title: TripinText.keepAll(assigneeTitle(item.title)),
      footer: item.assigneeId != null || _clearing
          ? CtaBar(
              topLine: false,
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: _clearBusy,
                  builder: (context, busy, _) => TButton(
                    '담당 지우기',
                    size: TButtonSize.m,
                    tone: TButtonTone.tertiary,
                    full: true,
                    loading: busy,
                    onPressed: _picking != null ? null : () => unawaited(_clear(item)),
                  ),
                ),
              ],
            )
          : null,
      body: (context) => Semantics(
        label: '담당자',
        child: Column(
          children: [
            for (final m in members)
              _MemberRow(
                key: ValueKey('member-${m.id}'),
                member: m,
                isMe: me != null && m.id == me.id,
                on: shown == m.id,
                waiting: _picking == m.id,
                onTap: _locked ? null : () => unawaited(_pick(item, m, me)),
                colors: c,
                text: t,
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    super.key,
    required this.member,
    required this.isMe,
    required this.on,
    required this.waiting,
    required this.onTap,
    required this.colors,
    required this.text,
  });

  final Member member;
  final bool isMe;
  final bool on;
  final bool waiting;
  final VoidCallback? onTap;
  final TripinColors colors;
  final TripinText text;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      label: '${member.nickname}${isMe ? ', 나' : ''}',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        button: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter),
            child: Row(
              children: [
                Avatar(member.nickname, size: 40),
                const SizedBox(width: T.s3),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(child: Text(member.nickname, style: text.body1.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (isMe) ...[const SizedBox(width: T.s2), const TBadge('나')],
                    ],
                  ),
                ),
                if (waiting) ...[WaitDots(color: c.text2), const SizedBox(width: T.s3)],
                _Radio(on: on, colors: c),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.on, required this.colors});
  final bool on;
  final TripinColors colors;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: reduceMotion(context) ? Duration.zero : Dur.fast,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: on ? colors.ink : colors.lineStrong, width: on ? 7 : 2),
        ),
      );
}

// ===========================================================================
// R8 항목 메뉴 · R9 이름 바꾸기 · 삭제
// ===========================================================================

/// R8 항목 메뉴(PillMenu): 머리 = 항목 이름 · '이름 바꾸기'(edit) · '삭제'(trash, danger — 확인 없음, T4c 끝까지 밀기와 같은 흐름)
Future<void> showItemMenu(BuildContext context, int tripId, ChecklistItem item) {
  final container = ProviderScope.containerOf(context, listen: false);
  final nav = Navigator.of(context, rootNavigator: true);
  return showPillMenu(
    context,
    entries: [
      MenuHeader(item.title),
      MenuAction(TI.edit, '이름 바꾸기', () {
        // 메뉴가 닫힌 다음 프레임에 입력 시트(메뉴 라우트의 context는 곧 사라짐)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (nav.mounted) unawaited(promptItemName(nav.context, tripId, item));
        });
      }),
      MenuAction(TI.trash, '삭제', () => unawaited(deleteCheckItem(container, tripId, item.id)), danger: true),
    ],
  );
}

/// 준비물 삭제(확인 없음, 낙관적): 행이 바로 접히고 서버가 받으면 토스트 '삭제했어요' + light.
/// 실패하면 그 자리에 되살아남(actions) + 토스트 + error.
Future<bool> deleteCheckItem(ProviderContainer container, int tripId, int itemId) async {
  try {
    await container.read(actionsProvider).deleteCheck(tripId, itemId);
  } on Object catch (e) {
    reportActionError(e);
    return false;
  }
  toast('삭제했어요', tone: ToastTone.success);
  Haptics.light();
  return true;
}

/// R9 이름 바꾸기: 웹 item-menu.tsx renameItem — 제목 '항목 이름 바꾸기', 라벨 '항목', 지금 이름 미리 채움, 최대 60, [저장].
/// [저장] 기다림 → renameCheck → 성공하면 닫힘 + 토스트 '이름을 바꿨어요'. 실패는 입력칸 아래 오류(400) 또는 토스트.
Future<String?> promptItemName(BuildContext context, int tripId, ChecklistItem item) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final current = () {
    for (final i in container.read(cacheProvider).peek<TripDetail>(ResKey.trip(tripId))?.checklist ?? const <ChecklistItem>[]) {
      if (i.id == item.id) return i.title;
    }
    return item.title;
  }();
  final next = await showPromptSheet(
    context,
    title: '항목 이름 바꾸기',
    label: '항목',
    initial: current,
    max: 60,
    confirm: '저장',
    onSubmit: (v) => container.read(actionsProvider).renameCheck(tripId, item.id, v),
  );
  if (next != null) toast('이름을 바꿨어요', tone: ToastTone.success);
  return next;
}
