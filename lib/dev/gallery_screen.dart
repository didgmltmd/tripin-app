// 디버그 갤러리(명세 §11.2-6, 웹 /__graphics): 모든 공용 부품·그래픽을 상태별로 한 화면에 — 화면 작업자가 부품을 보며 쓰는 자리.
// 알약·시트·메뉴 구획은 F-c(gallery_sheets.dart).
// 위 줄 스위치: 오프라인(띠) · 움직임 줄이기 · 글자 크게(1.6). 움직임 구획은 [다시 보기]로 연출을 다시 튼다.
// 같은 구획을 골든 시험(test/golden/gallery_golden_test.dart)이 라이트·다크로 찍는다.
import 'package:flutter/material.dart';

import '../copy/soon.dart';
import '../copy/status_copy.dart';
import '../data/models/models.dart';
import '../platform/haptics.dart';
import '../ui/graphics/city/city_art.dart';
import '../ui/graphics/count_roll.dart';
import '../ui/graphics/flight_host.dart';
import '../ui/graphics/fly_pin.dart';
import '../ui/graphics/kinetic_title.dart';
import '../ui/graphics/paper_plane.dart';
import '../ui/graphics/passport_stamp.dart';
import '../ui/graphics/pattern.dart';
import '../ui/graphics/pins.dart';
import '../ui/graphics/route_line.dart';
import '../ui/graphics/route_loader.dart';
import '../ui/graphics/scan_line.dart';
import '../ui/graphics/scenes/empty_scene.dart';
import '../ui/graphics/scenes/scene_parts.dart';
import '../ui/graphics/split_flap.dart';
import '../ui/graphics/ticket/boarding_ticket.dart';
import '../ui/graphics/ticket/mini_ticket.dart';
import '../ui/graphics/ticket/ticket_slot.dart';
import '../ui/icons/tripin_icon.dart';
import '../ui/map/paper_map.dart';
import '../ui/map/static_map.dart';
import '../ui/reel/reel_card.dart';
import '../ui/reel/reel_full.dart';
import '../ui/reel/reel_thumb.dart';
import '../ui/theme/tokens.dart';
import '../ui/theme/tripin_colors.dart';
import '../ui/theme/tripin_text.dart';
import '../ui/widgets/avatar.dart';
import '../ui/widgets/badge.dart';
import '../ui/widgets/buttons.dart';
import '../ui/widgets/chips.dart';
import '../ui/widgets/cta_bar.dart';
import '../ui/widgets/disclosure.dart';
import '../ui/widgets/field.dart';
import '../ui/widgets/icon_btn.dart';
import '../ui/widgets/offline_band.dart';
import '../ui/widgets/progress_route.dart';
import '../ui/widgets/rows.dart';
import '../ui/widgets/segmented.dart';
import '../ui/widgets/skeleton.dart';
import '../ui/widgets/status_view.dart';
import '../ui/widgets/toast.dart';
import '../ui/widgets/top_bar.dart';
import '../ui/widgets/vote_control.dart';
import '../util/format.dart' show CityKey;
import 'gallery_samples.dart';
import 'gallery_sheets.dart';

/// 갤러리 구획 하나
class GallerySection {
  const GallerySection(this.id, this.title, this.builder);

  /// 골든 이름
  final String id;
  final String title;
  final WidgetBuilder builder;
}

/// 모든 구획(순서대로 그려짐)
final List<GallerySection> kGallerySections = [
  GallerySection('tokens', '색·글자', (_) => const _Tokens()),
  GallerySection('controls', '버튼·칩·세그먼트·배지', (_) => const _Controls()),
  GallerySection('rows', '행·입력·펼침', (_) => const _Rows()),
  GallerySection('people', '아바타·투표·진행', (_) => const _People()),
  GallerySection('states', '스켈레톤·상태', (_) => const _States()),
  GallerySection('bars', '위 바·오프라인 띠·바닥 줄·토스트', (_) => const _Bars()),
  GallerySection('reels', '릴스 카드·썸네일·몰입 배경', (_) => const _Reels()),
  GallerySection('tickets', '보딩 티켓', (_) => const _Tickets()),
  GallerySection('cities', '도시 그림 9종 × 5변형', (_) => const _Cities()),
  GallerySection('scenes', '빈 화면 장면 11종', (_) => const _Scenes()),
  GallerySection('motion', '움직임 그래픽', (_) => const _Motion()),
  GallerySection('map', '지도', (_) => const _Maps()),
  GallerySection('haptics', '햅틱', (_) => const _HapticsBox()),
  GallerySection('sheets', '알약·시트·메뉴', (_) => const GallerySheets()),
];

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, this.only});

  /// 이 구획만(골든·딥링크)
  final String? only;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final ValueNotifier<bool> _offline = ValueNotifier(false);
  bool _reduce = false;
  bool _big = false;

  @override
  void dispose() {
    _offline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final sections = widget.only == null ? kGallerySections : kGallerySections.where((s) => s.id == widget.only).toList();
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(disableAnimations: _reduce || mq.disableAnimations, textScaler: _big ? const TextScaler.linear(1.6) : mq.textScaler),
      child: OfflineScope(
        offline: _offline,
        child: Scaffold(
          backgroundColor: c.bg,
          body: Column(
            children: [
              const TopBar(title: '그래픽 갤러리'),
              ChipRow([
                ValueListenableBuilder<bool>(
                  valueListenable: _offline,
                  builder: (context, v, _) => TChip('오프라인', selected: v, onTap: () => _offline.value = !v),
                ),
                TChip('움직임 줄이기', selected: _reduce, onTap: () => setState(() => _reduce = !_reduce)),
                TChip('글자 크게', selected: _big, onTap: () => setState(() => _big = !_big)),
              ]),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(bottom: mq.padding.bottom + T.s10),
                  children: [
                    for (final s in sections) ...[
                      SectionHeader(s.title),
                      Builder(builder: s.builder),
                      const SizedBox(height: T.s6),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- 구획들 ----------

class _Pad extends StatelessWidget {
  const _Pad(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: T.gutter), child: child);
}

class _Tokens extends StatelessWidget {
  const _Tokens();

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    Widget sw(String n, Color col) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(T.rMd), border: Border.all(color: c.line))),
            const SizedBox(height: 2),
            Text(n, style: t.micro.copyWith(color: c.text2)),
          ],
        );
    return _Pad(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            sw('bg', c.bg), sw('surface', c.surface), sw('raised', c.raised), sw('line', c.lineStrong), sw('ink', c.ink),
            sw('accent', c.accent), sw('success', c.success), sw('warning', c.warning), sw('danger', c.danger),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            sw('sky', c.g.sky), sw('sea', c.g.sea), sw('sakura', c.g.sakura), sw('matcha', c.g.matcha), sw('sun', c.g.sun), sw('sand', c.g.sand),
            for (final k in PlaceCategory.values) sw(k.name.length > 5 ? k.name.substring(0, 5) : k.name, c.cat(k).bg),
          ]),
          const SizedBox(height: 12),
          Text('장소 6곳', style: t.hero),
          Text('ICN → TYO', style: t.code),
          Text('흐름 화면 제목', style: t.title1),
          Text('시트 제목 · 장소 이름', style: t.title2),
          Text('목록 제목 · 버튼', style: t.body1),
          Text('본문 · 메뉴 행', style: t.body2),
          Text('메타 · 날짜 1월 15일', style: t.caption.copyWith(color: c.text2)),
          Text('탭 이름 · 배지 · 준비 중', style: t.micro.copyWith(color: c.text2)),
          JaText('東京 · 牛かつもと村 渋谷店', style: t.body2),
        ],
      ),
    );
  }
}

class _Controls extends StatefulWidget {
  const _Controls();
  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  int _seg = 0, _tab = 0, _chip = 0;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Pad(Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TButton('여행 만들기', onPressed: () {}),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TButton('이름 고치기', size: TButtonSize.m, tone: TButtonTone.secondary, onPressed: () {})),
                const SizedBox(width: 8),
                Expanded(child: TButton('빼기', size: TButtonSize.m, tone: TButtonTone.danger, onPressed: () {})),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                TButton('맞아요', size: TButtonSize.s, onPressed: () {}),
                const SizedBox(width: 8),
                TButton('저장', size: TButtonSize.s, loading: true, onPressed: () {}),
                const SizedBox(width: 8),
                const TButton('꺼짐', size: TButtonSize.s, tone: TButtonTone.secondary),
                const SizedBox(width: 8),
                TButton('더보기', size: TButtonSize.s, tone: TButtonTone.tertiary, onPressed: () {}),
              ]),
              const SizedBox(height: 8),
              TButton('지도에서 보기', icon: TI.map, tone: TButtonTone.secondary, onPressed: () {}),
              Row(children: [
                TIconButton(TI.back, label: '뒤로', onPressed: () {}),
                TIconButton(TI.more, label: '더보기', tone: TIconTone.surface, onPressed: () {}),
                TIconButton(TI.share, label: '공유', tone: TIconTone.raised, onPressed: () {}),
                Container(
                  color: TripinColors.of(context).cat(PlaceCategory.sight).bg,
                  child: TIconButton(TI.close, label: '닫기', tone: TIconTone.scrim, onPressed: () {}),
                ),
                TTextButton('나중에 할게요', onPressed: () {}),
              ]),
            ],
          )),
          ChipRow([
            for (final (i, (l, n)) in const [('전체', 6), ('식당', 3), ('관광', 2), ('카페', 0)].indexed)
              TChip(l, count: n, selected: _chip == i, onTap: () => setState(() => _chip = i)),
          ]),
          _Pad(Row(children: [
            Segmented(
              const [SegmentItem('목록', icon: TI.list), SegmentItem('지도', icon: TI.map)],
              index: _seg,
              onChanged: (i) => setState(() => _seg = i),
            ),
          ])),
          const SizedBox(height: 8),
          TabStrip(
            const [TabItem('장소', count: 9), TabItem('일정'), TabItem('준비물', count: 4)],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 12),
          const _Pad(Wrap(spacing: 8, runSpacing: 8, children: [
            TBadge('D-38', tone: BadgeTone.accent),
            TBadge('여행 중', tone: BadgeTone.accent),
            TBadge('다녀옴'),
            TBadge('확정', tone: BadgeTone.success, icon: TI.check),
            TBadge('위치 확인 필요', tone: BadgeTone.warning, icon: TI.warning),
            TBadge('담김', tone: BadgeTone.ink, icon: TI.tabTrips),
          ])),
        ],
      );
}

class _Rows extends StatefulWidget {
  const _Rows();
  @override
  State<_Rows> createState() => _RowsState();
}

class _RowsState extends State<_Rows> {
  String? _err;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListRow(
            leading: const ReelThumb(save: GallerySamples.found),
            title: '규카츠 모토무라 시부야점',
            meta: '식당 · 시부야 · 지우가 담음',
            trailing: TripinIcon(TI.chevronRight, size: 20, color: TripinColors.of(context).text3),
            onTap: () {},
          ),
          const _Pad(InfoRow(TI.address, Text('도쿄도 시부야구 진난 1-2-3'))),
          const _Pad(InfoRow(TI.hours, Text('11:00 – 22:00'))),
          MenuRow(TI.edit, '이름 고치기', onTap: () {}),
          MenuRow(TI.trash, '여행에서 빼기', danger: true, onTap: () {}),
          const SoonRow(SoonId.saveDelete),
          const SoonRow(SoonId.kakaoLogin),
          const SectionHeader('함께하는 사람', note: '3명'),
          _Pad(Column(children: [
            TField(label: '닉네임', placeholder: '여행 친구들이 볼 이름', max: 20, help: '나중에 바꿀 수 있어요', error: _err),
            Align(
              alignment: Alignment.centerRight,
              child: TTextButton(_err == null ? '오류 보기' : '오류 지우기', onPressed: () => setState(() => _err = _err == null ? '이미 쓰는 닉네임이에요' : null)),
            ),
          ])),
          const Disclosure('자세히 보기', child: _Pad(Text('펼친 내용 — 높이는 SizeTransition으로만 바뀐다.'))),
        ],
      );
}

class _People extends StatefulWidget {
  const _People();
  @override
  State<_People> createState() => _PeopleState();
}

class _PeopleState extends State<_People> {
  Votes _votes = GallerySamples.votes;
  VoteValue? _mine = VoteValue.like;
  double _p = 0.4;

  void _vote(VoteValue? v) => setState(() {
        _votes = _votes.apply(_mine, v);
        _mine = v;
      });

  @override
  Widget build(BuildContext context) => _Pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Avatar('지우', size: 48),
            Avatar('민준'),
            Avatar('서연', size: 28),
            AvatarStack(['지우', '민준', '서연', '하준', '도윤', '예준']),
            IgAvatar(username: '@jiwoo.trip'),
            IgAvatar(),
          ]),
          const SizedBox(height: 12),
          VoteControl(votes: _votes, mine: _mine, onVote: _vote),
          const SizedBox(height: 8),
          VoteControl(votes: _votes, mine: _mine, onVote: _vote, size: VoteSize.bar),
          const SizedBox(height: 8),
          VoteControl(votes: _votes, mine: _mine, onVote: _vote, size: VoteSize.big),
          const SizedBox(height: 8),
          VoteControl(votes: _votes, mine: null, onVote: _vote, disabled: true),
          const SizedBox(height: 16),
          ProgressRoute(value: _p, label: '준비물', valueText: '11개 중 ${(_p * 11).round()}개'),
          Row(children: [
            TTextButton('−', onPressed: () => setState(() => _p = (_p - 0.2).clamp(0.0, 1.0))),
            TTextButton('+', onPressed: () => setState(() => _p = (_p + 0.2).clamp(0.0, 1.0))),
          ]),
          const ProgressRoute(value: 1, pinHead: false),
        ],
      ));
}

class _States extends StatelessWidget {
  const _States();

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    return SkeletonScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Pad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SkLine(t.hero, widthFactor: 0.5),
            SkLine(t.caption, widthFactor: 0.7),
            const SizedBox(height: 8),
            const SkTicket(TicketVariant.header),
            const SizedBox(height: 8),
            const SkCodeCells(),
            const SizedBox(height: 8),
            const Row(children: [WaitDots(), SizedBox(width: 16), SkBox(w: 120, h: 36, r: 18)]),
          ])),
          const SkRows(2, thumb: true),
          const SizedBox(height: 360, child: SkReelGrid(2)),
          const SizedBox(height: 8),
          const StatusView(title: '아직 담은 장소가 없어요', sub: '인스타에서 릴스를 보내면 여기에 모여요.', mode: StatusMode.section, scene: EmptySceneKind.places, scenePlay: false),
          ErrorView(Exception('x'), retry: () {}, minHeight: 120),
          const SizedBox(height: 420, child: StatusPreset(StatusKind.offline, scenePlay: false)),
        ],
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars();

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: SizedBox(
              height: 56 + 36,
              child: Stack(children: [
                TopBar(title: '도쿄 먹방 3박 4일', actions: [TIconButton(TI.more, label: '더보기', onPressed: () {})]),
              ]),
            ),
          ),
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: const SizedBox(height: 56, child: TopBar(leading: TopLeading.close, title: '새 여행', band: false)),
          ),
          const SizedBox(height: 8),
          InFloatingSheet(
            child: CtaBar(
              after: TTextButton('나중에 할게요', onPressed: () {}),
              children: [TButton('DM 보내러 가기', full: true, onPressed: () {})],
            ),
          ),
          CtaBar(children: [
            TButton('취소', tone: TButtonTone.secondary, onPressed: () {}),
            TButton('담기', onPressed: () {}),
          ]),
          _Pad(Wrap(spacing: 8, children: [
            TButton('토스트(정보)', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => toast('초대 링크를 복사했어요')),
            TButton('토스트(성공)', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => toast('여행에 담았어요', tone: ToastTone.success)),
            TButton('토스트(오류)', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => toast('잠시 문제가 생겼어요', tone: ToastTone.error)),
          ])),
        ],
      );
}

class _Reels extends StatelessWidget {
  const _Reels();

  @override
  Widget build(BuildContext context) {
    final s = GallerySamples.all;
    return _Pad(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          ReelCard(save: s[0], tripCount: 1, onTap: () {}, onLongPress: (_) => Haptics.medium()),
          ReelCard(save: GallerySamples.withFrames(s[1], 2), tripCount: 2, active: true),
          ReelCard(save: s[3]),
          ReelCard(save: s[4]),
          ReelCard(save: s[5]),
          ReelCard(save: s[2], relocating: true),
          for (final x in [s[6], s[7], s[8]]) ReelCard(save: x, size: ReelSize.s),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          ReelThumb(save: s[0], size: ThumbSize.l),
          const SizedBox(width: 8),
          ReelThumb(save: s[1]),
          const SizedBox(width: 8),
          ReelThumb(save: s[2], size: ThumbSize.s),
          const SizedBox(width: 8),
          ReelPoster(save: s[6], size: ReelSize.s),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(T.rReel),
          child: SizedBox(
            height: 420,
            child: MediaQuery.removePadding(context: context, removeTop: true, child: ReelFull(save: s[0], active: false)),
          ),
        ),
      ],
    ));
  }
}

class _Tickets extends StatelessWidget {
  const _Tickets();

  @override
  Widget build(BuildContext context) {
    const t = GallerySamples.trip;
    final today = DateTime(2026, 12, 8);
    return _Pad(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoardingTicket(variant: TicketVariant.list, city: t.city, title: t.title, startDate: t.startDate, endDate: t.endDate, foot: '장소 9곳 · 3명', today: today, onTap: () {}),
        const SizedBox(height: 12),
        BoardingTicket(
          variant: TicketVariant.header,
          city: t.city,
          title: t.title,
          startDate: t.startDate,
          endDate: t.endDate,
          today: today,
          stubFoot: const AvatarStack(GallerySamples.members),
        ),
        const SizedBox(height: 12),
        BoardingTicket(variant: TicketVariant.invite, city: '오사카', title: '오사카 먹방', startDate: '2027-03-02', endDate: '2027-03-04', people: GallerySamples.members, today: today),
        const SizedBox(height: 12),
        BoardingTicket(variant: TicketVariant.preview, city: '교토', title: '교토 단풍 여행', foot: '적당히 · 하루 4곳', stamp: const TicketStamp(), today: today),
        const SizedBox(height: 12),
        BoardingTicket(variant: TicketVariant.list, city: '삿포로', title: '삿포로 눈 축제', startDate: '2026-12-07', endDate: '2026-12-10', foot: '장소 2곳 · 2명', today: today),
        const SizedBox(height: 12),
        BoardingTicket(variant: TicketVariant.list, city: '파리', title: '날짜 안 정한 여행', foot: '장소 0곳 · 1명', today: today),
        const SizedBox(height: 12),
        MiniTicket(trip: t, today: today, onTap: () {}),
        const SizedBox(height: 8),
        MiniTicket(trip: GallerySamples.tripOsaka, added: true, today: today),
        const SizedBox(height: 12),
        TicketSlot(sub: '도시와 날짜만 정하면 돼요', onTap: () {}),
      ],
    ));
  }
}

class _Cities extends StatelessWidget {
  const _Cities();

  @override
  Widget build(BuildContext context) => _Pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final k in CityKey.values) ...[
            Text('${k.name} · ${_label(k)}', style: TripinText.of(context).caption),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(flex: 16, child: CityArt(cityKey: k, semanticsLabel: _label(k))),
              const SizedBox(width: 6),
              SizedBox(width: 70, height: 70, child: CityArt(cityKey: k, variant: CityVariant.square)),
              const SizedBox(width: 6),
              ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: 48, child: CityArt(cityKey: k, variant: CityVariant.badge))),
            ]),
            const SizedBox(height: 4),
            SizedBox(height: 44, child: CityArt(cityKey: k, variant: CityVariant.wide)),
            const SizedBox(height: 4),
            SizedBox(height: 32, child: CityArt(cityKey: k, variant: CityVariant.strip)),
            const SizedBox(height: 12),
          ],
        ],
      ));

  static String _label(CityKey k) => switch (k) {
        CityKey.tokyo => cityArtLabel('도쿄'),
        CityKey.osaka => cityArtLabel('오사카'),
        CityKey.kyoto => cityArtLabel('교토'),
        CityKey.fukuoka => cityArtLabel('후쿠오카'),
        CityKey.sapporo => cityArtLabel('삿포로'),
        CityKey.okinawa => cityArtLabel('오키나와'),
        CityKey.nagoya => cityArtLabel('나고야'),
        CityKey.yokohama => cityArtLabel('요코하마'),
        CityKey.fuji => cityArtLabel(null),
      };
}

class _Scenes extends StatelessWidget {
  const _Scenes();

  @override
  Widget build(BuildContext context) => _Pad(Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final k in EmptySceneKind.values)
            Column(mainAxisSize: MainAxisSize.min, children: [
              EmptyScene(kind: k, play: false, size: SceneSize.s),
              Text(k.wire, style: TripinText.of(context).micro),
            ]),
        ],
      ));
}

class _Motion extends StatefulWidget {
  const _Motion();
  @override
  State<_Motion> createState() => _MotionState();
}

class _MotionState extends State<_Motion> {
  int _run = 0;
  int _count = 6;
  String _flap = '4K7P';
  final GlobalKey _from = GlobalKey();
  final GlobalKey _to = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final t = TripinText.of(context);
    final play = _run > 0;
    return _Pad(Column(
      key: ValueKey(_run),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, children: [
          TButton('다시 보기', size: TButtonSize.s, onPressed: () => setState(() => _run++)),
          TButton('숫자 +1', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => setState(() => _count++)),
          TButton('코드 바꾸기', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => setState(() => _flap = _flap == '4K7P' ? '9Q2M' : '4K7P')),
        ]),
        const SizedBox(height: 12),
        KineticTitle('릴스에서 핀이 튀어나와\n지도에 꽂혀요', style: t.hero, play: play),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          PassportStamp(text: '준비 완료', date: '2027.01.15', play: play, onStamp: Haptics.heavy),
          PassportStamp(text: '투표 완료', mark: StampMark.check, size: 64, play: play, delay: const Duration(milliseconds: 200), seed: 3),
          const PassportStamp(text: '담김', mark: StampMark.check, size: 28),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 0, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SplitFlap(value: _flap, style: t.display, play: play),
          const SizedBox(width: 16),
          Text('D-', style: t.title1),
          SplitFlap(value: '${38 + _count - 6}', style: t.title1, tone: SplitFlapTone.plain, play: play),
          const SizedBox(width: 16),
          CountRoll(value: _count, style: t.title2),
        ]),
        const SizedBox(height: 16),
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, runSpacing: 8, children: [
          PinDrop(size: 32, play: play),
          const SizedBox(width: 12),
          PinDrop(kind: PinKind.category, category: PlaceCategory.cafe, tone: PinTone.category, size: 32, play: play, delay: const Duration(milliseconds: 120)),
          const SizedBox(width: 12),
          PinDrop(kind: PinKind.reel, category: PlaceCategory.restaurant, size: 40, play: play, delay: const Duration(milliseconds: 240)),
          const SizedBox(width: 12),
          PinDrop(kind: PinKind.number, num: 3, size: 28, play: play, delay: const Duration(milliseconds: 360)),
          const SizedBox(width: 12),
          const PinDrop(kind: PinKind.stay, size: 28),
          const SizedBox(width: 12),
          const PinDrop(size: 24, bob: true),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 90,
          child: Stack(children: [
            Positioned.fill(
              child: AnimatedRouteLine(points: const [Offset(16, 70), Offset(120, 24), Offset(220, 60), Offset(330, 20)], play: play, ends: true, flow: true),
            ),
            Positioned.fill(
              child: FlyingPaperPlane(points: const [Offset(20, 80), Offset(180, 10), Offset(330, 70)], play: play, trail: true, delay: const Duration(milliseconds: 300)),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 0, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const RouteLoader(label: '일정을 짜고 있어요'),
          const SizedBox(width: 12),
          const RouteLoader(label: '불러오는 중', size: RouteLoaderSize.l),
          const SizedBox(width: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 60,
              height: 90,
              child: Stack(fit: StackFit.expand, children: [
                ColoredBox(color: TripinColors.of(context).cat(PlaceCategory.restaurant).bg),
                const Pattern(kind: PatternKind.contour, seed: 1, opacity: 0.16),
                const ScanLine(),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 120, height: 120, child: OverflowBox(maxWidth: 240, maxHeight: 240, child: RouteBurst(play: play, size: 240))),
          const SizedBox(width: 12),
          Barcode(seedText: '도쿄 먹방 3박 4일', height: 22, color: TripinColors.of(context).text1),
          const SizedBox(width: 12),
          SizedBox(width: 120, height: 70, child: SceneCanvas(viewBox: const Size(120, 70), painter: (cv, c) => paintMapPatch(cv, const Rect.fromLTWH(0, 0, 120, 70), c))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Container(key: _from, width: 104, height: 60, alignment: Alignment.center, child: const LogoMark(size: 32)),
          const Spacer(),
          TButton('핀 날리기', size: TButtonSize.s, onPressed: () {
            final a = _from.currentContext?.findRenderObject() as RenderBox?;
            final b = _to.currentContext?.findRenderObject() as RenderBox?;
            if (a == null || b == null) return;
            final from = a.localToGlobal(Offset.zero) & a.size;
            flyPin(
              context,
              from: from,
              to: () => b.attached ? b.localToGlobal(b.size.center(Offset.zero)) : null,
              pin: const PinGlyph(kind: PinKind.reel, category: PlaceCategory.sight, size: 40),
              onLand: Haptics.light,
            );
          }),
          const Spacer(),
          Container(key: _to, width: 40, height: 40, decoration: BoxDecoration(border: Border.all(color: TripinColors.of(context).lineStrong), shape: BoxShape.circle)),
        ]),
        const TTextButton('진행 중인 비행 모두 끝 모습으로', onPressed: FlightHost.jumpAll),
      ],
    ));
  }
}

class _Maps extends StatelessWidget {
  const _Maps();

  @override
  Widget build(BuildContext context) {
    final pts = [for (final s in GallerySamples.all) ?reelPoint(s)];
    return _Pad(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(T.rLg),
          child: SizedBox(
            height: 320,
            child: PaperMap(points: pts, onPinTap: (id) => toast('핀 $id'), dropOnFirstShow: true, emptyLabel: '장소를 찾으면 여기에 핀이 꽂혀요'),
          ),
        ),
        const SizedBox(height: 12),
        const StaticMap(
          points: [
            MapPoint(id: 1, lat: 35.6595, lng: 139.7005, kind: PinKind.number, num: 1),
            MapPoint(id: 2, lat: 35.6584, lng: 139.7022, kind: PinKind.number, num: 2),
            MapPoint(id: 13, lat: 35.6573, lng: 139.7032, kind: PinKind.stay),
          ],
          route: [LatLngLite(35.6595, 139.7005), LatLngLite(35.6584, 139.7022), LatLngLite(35.6573, 139.7032)],
          height: 160,
          semanticsLabel: '하루 지도',
        ),
        const SizedBox(height: 12),
        const SizedBox(height: 180, child: PaperMap(points: [], emptyLabel: '장소를 찾으면 여기에 핀이 꽂혀요')),
      ],
    ));
  }
}

class _HapticsBox extends StatelessWidget {
  const _HapticsBox();

  @override
  Widget build(BuildContext context) => _Pad(Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final h in Haptic.values)
            TButton(h.name, size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => Haptics.fire(h)),
        ],
      ));
}
