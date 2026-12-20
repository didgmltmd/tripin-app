// 갤러리 '시트·메뉴·알약' 구획(F-c): 알약(두 탭 + 행동 버튼)·떠 있는 시트·확인·입력·PillSheet·PillMenu·PreviewMenu·로그인 시트를
// 그림으로 보여 주고, 버튼으로 실제로 열어 본다(화면 작업자가 같은 문법을 확인하는 자리).
import 'dart:async';

import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../copy/login_copy.dart';
import '../copy/soon.dart';
import '../data/models/models.dart';
import '../features/auth/login_sheet.dart';
import '../ui/icons/tripin_icon.dart';
import '../ui/sheets/app_sheet.dart';
import '../ui/sheets/confirm_sheet.dart';
import '../ui/sheets/pill_menu.dart';
import '../ui/sheets/pill_sheet.dart';
import '../ui/sheets/preview_menu.dart';
import '../ui/sheets/prompt_sheet.dart';
import '../ui/theme/tokens.dart';
import '../ui/theme/tripin_colors.dart';
import '../ui/theme/tripin_text.dart';
import '../ui/widgets/buttons.dart';
import '../ui/widgets/cta_bar.dart';

class GallerySheets extends StatefulWidget {
  const GallerySheets({super.key});

  @override
  State<GallerySheets> createState() => _GallerySheetsState();
}

class _GallerySheetsState extends State<GallerySheets> {
  int _tab = 0;
  final GlobalKey _previewKey = GlobalKey();

  Rect _rectOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    Widget label(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(T.gutter, T.s4, T.gutter, T.s2),
          child: Text(s, style: t.captionStrong.copyWith(color: c.text2)),
        );
    Widget frame(Widget child, {double? height}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.raised,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(T.rSheetTop), bottom: Radius.circular(T.rPill)),
              boxShadow: c.shadow2,
              border: c.outline,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(T.rSheetTop), bottom: Radius.circular(T.rPill)),
              child: InFloatingSheet(child: SizedBox(height: height, child: child)),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label('알약(358×64) — 탭 두 칸 + 행동 버튼 48'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: PillTabBar(
            index: _tab,
            onTab: (i) => setState(() => _tab = i),
            action: PillAction(semanticsLabel: _tab == 0 ? '장소 더하기' : '새 여행 만들기', onTap: (_) {}),
          ),
        ),
        label('확인 시트(내용 높이)'),
        frame(
          const ConfirmSheetBody(title: '로그아웃할까요?', sub: '닉네임 계정은 로그아웃하면 다시 들어올 수 없어요.', confirm: '로그아웃', danger: true),
        ),
        label('입력 시트(키보드와 함께 올라옴)'),
        frame(
          const PromptSheetBody(
            title: '어떤 장소인가요?',
            sub: '가게 이름과 지점을 적어 주세요.',
            label: '장소 이름',
            placeholder: '예) 규카츠 모토무라 시부야점',
            initial: '규카츠 모토무라',
            max: 60,
            warning: '이름을 바꾸면 위치를 다시 찾아요. 못 찾으면 지도에서 빠질 수 있어요.',
            autofocus: false,
          ),
        ),
        label('⋯ 메뉴(알약 위 − 8)'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: MenuList(
            entries: const [
              MenuHeader('도쿄 먹방 3박 4일'),
              MenuAction(TI.info, '여행 정보', _noop),
              MenuSoon(SoonId.tripDelete),
              MenuAction(TI.trash, '여행에서 빼기', _noop, danger: true),
            ],
            onPicked: (_) {},
          ),
        ),
        label('열어 보기'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: T.gutter),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TButton('로그인 시트', size: TButtonSize.s, tone: TButtonTone.secondary, onPressed: () => showLoginSheet(context, LoginReason.view)),
              TButton(
                '시트 460',
                size: TButtonSize.s,
                tone: TButtonTone.secondary,
                onPressed: () => showAppSheet<void>(
                  context,
                  title: '여행 정보',
                  height: const SheetHeight.fixed(460),
                  body: (c) => const Padding(padding: EdgeInsets.all(T.gutter), child: SizedBox(height: 600)),
                  footer: CtaBar(topLine: false, children: [TButton('확인', full: true, onPressed: () => SheetScope.close<void>(context))]),
                ),
              ),
              TButton(
                '플레이어 판 0.92',
                size: TButtonSize.s,
                tone: TButtonTone.secondary,
                onPressed: () => showAppSheet<void>(context, title: '규카츠 모토무라', height: const SheetHeight.fraction(0.92), showClose: true, body: (_) => const SizedBox()),
              ),
              Builder(
                builder: (bc) => TButton(
                  'PillSheet(여기서)',
                  size: TButtonSize.s,
                  tone: TButtonTone.secondary,
                  onPressed: () {
                    final box = bc.findRenderObject() as RenderBox?;
                    final r = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
                    unawaited(showPillSheet<void>(
                      context,
                      height: 540,
                      from: r,
                      fromRadius: 20,
                      body: (_) => const SizedBox(),
                      cta: PillCta.custom((c) => PillCtaButton('닫기', onPressed: () => SheetScope.close<void>(c))),
                    ));
                  },
                ),
              ),
              TButton(
                '⋯ 메뉴',
                size: TButtonSize.s,
                tone: TButtonTone.secondary,
                onPressed: () => showPillMenu(context, entries: const [MenuAction(TI.info, '여행 정보', _noop), MenuSoon(SoonId.tripLeave)]),
              ),
              TButton(
                '확인 시트',
                size: TButtonSize.s,
                tone: TButtonTone.secondary,
                onPressed: () => showConfirmSheet(context, title: '여행에서 뺄까요?', sub: '모든 멤버의 투표도 함께 사라져요.', confirm: '빼기', danger: true),
              ),
              TButton(
                '입력 시트',
                size: TButtonSize.s,
                tone: TButtonTone.secondary,
                onPressed: () => showPromptSheet(context, title: '이름 바꾸기', label: '이름', initial: '우산', max: 60),
              ),
            ],
          ),
        ),
        label('미리보기 메뉴(꾹)'),
        Center(
          child: GestureDetector(
            onLongPress: () => showPreviewMenu(
              context,
              preview: ColoredBox(color: c.cat(PlaceCategory.restaurant).bg),
              from: _rectOf(_previewKey),
              entries: const [MenuAction(TI.tabTrips, '여행에 담기', _noop), MenuAction(TI.map, '지도에서 보기', _noop)],
            ),
            child: Container(
              key: _previewKey,
              width: 104,
              height: 185,
              decoration: BoxDecoration(color: c.cat(PlaceCategory.restaurant).bg, borderRadius: BorderRadius.circular(T.rReel)),
              alignment: Alignment.center,
              child: Text('꾹 눌러 보기', style: t.caption.copyWith(color: c.cat(PlaceCategory.restaurant).fg)),
            ),
          ),
        ),
      ],
    );
  }
}

void _noop() {}
