// F1 '만드는 중인 티켓'(명세 §7 F1·SM13, G3): header 110 꼴. 단계마다 칸이 채워진다.
//  1 도시: 도착 코드 SplitFlap(TYO, 목록 밖 JPN — 바뀐 칸만 넘김) + 왼쪽 위 작은 CityArt badge가 그 도시로(150ms 크로스페이드)
//  2 날짜: 날짜 줄 + 그루터기 D-day(SplitFlap)
//  3 속도·숙소: 발 줄 '적당히 · 하루 4곳 · 숙소'
//  4 이름: 제목 = 입력하는 그대로(비면 '새 여행')
// 입력할 때마다 같은 위젯에서 글자·칸만 바뀐다(높이 고정 — 최소 110, 글자가 커지면 아래로만 늘어남).
import 'package:flutter/widgets.dart';

import '../../ui/graphics/city/city_art.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/graphics/split_flap.dart';
import '../../ui/graphics/ticket/ticket_kind.dart';
import '../../ui/graphics/ticket/ticket_shape.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/badge.dart';
import '../../util/format.dart';
import 'draft.dart';

class IssuingTicket extends StatelessWidget {
  const IssuingTicket({super.key, required this.draft, required this.step, this.today});

  final Draft draft;

  /// 지금 단계(0~3) — 발 줄은 3단계부터
  final int step;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final city = draft.city;
    final hasCity = city.isNotEmpty;
    final code = hasCity ? cityCode(city) : '   ';
    final codeStyle = t.captionStrong.copyWith(fontWeight: FontWeight.w800, letterSpacing: 13 * 0.06, color: c.text1);
    final stubW = ticketStubWidth(TicketVariant.header);
    final dd = dday(draft.startDate, draft.endDate, today: today);
    final dateText = draft.startDate == null ? '날짜 미정' : dateRange(draft.startDate, draft.endDate, weekday: true);
    final title = draft.ticketTitle;

    final badge = SizedBox.square(
      dimension: 20,
      child: AnimatedSwitcher(
        duration: reduceMotion(context) ? Duration.zero : Dur.fast,
        child: hasCity
            ? ClipRRect(
                key: ValueKey(cityKey(city)),
                borderRadius: BorderRadius.circular(5),
                child: CityArt(city: city, variant: CityVariant.badge),
              )
            : DecoratedBox(
                key: const ValueKey('none'),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(5)),
              ),
      ),
    );

    final codeFs = codeStyle.fontSize ?? 13;
    // 도착 코드: 'ICN'과 같은 글자로 전광판처럼(바뀐 칸만 넘김). 고르기 전에는 빈 칸 자리 밑줄 셋
    final flap = Stack(
      alignment: Alignment.centerLeft,
      children: [
        if (!hasCity)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Container(width: codeFs * 1.05, height: codeFs * 1.3, decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(6))),
              ],
            ],
          ),
        // F의 SplitFlap plain 칸(0.62em)은 영문 대문자가 잘려서 전광판(board) 칸을 쓴다(칸 최소 1.05em)
        SplitFlap(value: code, style: TripinText.tabular(codeStyle).copyWith(letterSpacing: 0), semanticsLabel: hasCity ? code : '도착지 미정'),
      ],
    );

    // 110 안에 네 줄(코드 · 제목 · 날짜 · 발): 위 12 + 20 + 4 + 25 + 2 + 16 + 1 + 16 + 아래 10
    final titleStyle = TripinText.resize(t.title2, t.title2.fontSize ?? 20, 25).copyWith(color: c.text1);
    final lineStyle = TripinText.resize(t.caption, t.caption.fontSize ?? 12, 16);
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 20,
            child: Row(
              children: [
                badge,
                const SizedBox(width: 8),
                Text(kHomeCode, style: TripinText.tabular(codeStyle)),
                const SizedBox(width: 6),
                Expanded(
                  child: SizedBox(
                    height: 10,
                    child: CustomPaint(painter: _CodeRoutePainter(c.accent, c.raised, hasCity)),
                  ),
                ),
                const SizedBox(width: 6),
                flap,
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(title, style: titleStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            dateText,
            style: TripinText.tabular(lineStyle.copyWith(color: draft.startDate == null ? c.text2 : c.text1)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (step >= 2) ...[
            const SizedBox(height: 1),
            Text(
              previewFoot(draft.pace, draft.lodging),
              style: TripinText.tabular(lineStyle.copyWith(color: c.text2)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );

    final Widget ddWidget = switch (dd.kind) {
      DDayKind.before => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('출발까지', style: t.caption.copyWith(color: c.text2)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('D-', style: TripinText.tabular(t.title2.copyWith(color: c.accentText, fontWeight: FontWeight.w800))),
                  SplitFlap(
                    value: '${dd.n}',
                    tone: SplitFlapTone.plain,
                    style: TripinText.tabular(t.title2.copyWith(color: c.accentText, fontWeight: FontWeight.w800)),
                    semanticsLabel: 'D-${dd.n}',
                  ),
                ],
              ),
            ),
          ],
        ),
      DDayKind.during => const TBadge('여행 중', tone: BadgeTone.accent),
      DDayKind.after => const TBadge('다녀옴'),
      DDayKind.none => Text('날짜 미정', style: t.caption.copyWith(color: c.text2)),
    };

    final shape = TicketShape(stubWidth: stubW, side: c.isDark ? BorderSide(color: c.line) : BorderSide.none);
    final ticket = ConstrainedBox(
      constraints: BoxConstraints(minHeight: ticketHeight(TicketVariant.header)),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: c.raised, shape: shape, shadows: c.shadow1),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: TicketShape(stubWidth: stubW)),
          child: IntrinsicHeight(
            child: Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: body),
                    Container(
                      width: stubW,
                      color: c.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                      alignment: Alignment.center,
                      child: ddWidget,
                    ),
                  ],
                ),
                Positioned.fill(
                  child: IgnorePointer(child: CustomPaint(painter: TicketPerforation(stubWidth: stubW, color: c.lineStrong))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: '새 여행 미리보기, $title, $dateText',
      excludeSemantics: true,
      child: RepaintBoundary(child: ticket),
    );
  }
}

/// 'ICN ┈┈ TYO' 사이 점선(도시를 고르면 주홍, 고르기 전엔 옅은 선)
class _CodeRoutePainter extends CustomPainter {
  _CodeRoutePainter(this.color, this.fill, this.on);
  final Color color, fill;
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 16) return;
    final y = size.height / 2;
    RoutePainter(
      points: [Offset(4, y), Offset(size.width - 4, y)],
      color: on ? color : color.withValues(alpha: 0.35),
      curve: 0,
      width: 2,
      ends: true,
      endFill: fill,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_CodeRoutePainter old) => old.on != on || old.color != color || old.fill != fill;
}

