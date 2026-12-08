// O1 온보딩 장면 3장(명세 §7 O1 — 웹 ui/graphics/scenes/onboarding-scene.tsx 안무를 장별로 나눔). 장면 상자 350×262에
// 설계 좌표 320×240을 맞춰 그린다(가운데 맞춤). 장면은 그 장이 처음 보일 때 한 번(1.2초), 그 뒤·움직임 줄이기면 끝 모습.
//  장 1  릴스 카드 두 장이 올라옴 → 종이비행기가 'DM' 점선을 따라 트리핀 말풍선으로 날아감 → 말풍선이 톡
//  장 2  릴스 카드 세 장 → 스캔 선이 훑음 → 핀이 튀어나와 호를 그리며 지도 조각에 꽂힘(물결) → 핀 사이 루트
//  장 3  지도 조각에 번호 핀 1·2·3이 떨어짐 → 동선 루트가 그려진 뒤 점선이 흐름(이 화면의 루프 하나)
//        + 보딩 티켓(ICN → TYO)이 아래에서 인쇄되듯 올라오고 그루터기에 도장
// 장식이 아니라 뜻 있는 그림이라 Semantics(image) + 이름. 모티프(릴스·루트·핀·티켓·도장·종이비행기) 밖의 장식은 넣지 않는다.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../data/models/save.dart' show PlaceCategory;
import '../../ui/graphics/paper_plane.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/graphics/pins.dart';
import '../../ui/graphics/route_line.dart';
import '../../ui/graphics/scenes/scene_parts.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import 'timeline.dart';

/// 장면 그림 이름(읽기)
const List<String> kOnboardingSceneLabels = [
  '릴스 카드에서 종이비행기가 DM으로 트리핀에 날아가는 그림',
  '릴스에서 핀이 튀어나와 지도에 꽂히고 루트로 이어지는 그림',
  '지도 위 동선과 도쿄행 보딩 티켓에 도장이 찍히는 그림',
];

/// 장면 설계 좌표
const Size kSceneDesign = Size(320, 240);

/// 장면 길이(1.2초 — 장면 예산)
const Duration kSceneLength = Dur.scene;

class OnboardingScene extends StatefulWidget {
  const OnboardingScene({super.key, required this.page, this.play = false});

  /// 0 · 1 · 2
  final int page;

  /// 처음 보일 때 한 번
  final bool play;

  @override
  State<OnboardingScene> createState() => _OnboardingSceneState();
}

class _OnboardingSceneState extends State<OnboardingScene> with SingleTickerProviderStateMixin {
  late final AnimationController _c = timelineController(this, kSceneLength, value: 1);
  bool _go = false;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _go = widget.play && !reduceMotion(context);
    if (_go) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final line = Timeline(_c.value, kSceneLength.inMilliseconds.toDouble());
        return switch (widget.page) {
          0 => _DmScene(line: line),
          1 => _PinScene(line: line),
          _ => _TicketScene(line: line, play: _go),
        };
      },
    );
    return Semantics(
      label: kOnboardingSceneLabels[widget.page.clamp(0, 2)],
      image: true,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox.fromSize(size: kSceneDesign, child: scene),
        ),
      ),
    );
  }
}

// ---------- 공통 ----------

final _enter = SpringCurve(Springs.enter);
final _pop = SpringCurve(Springs.pop);
final _soft = SpringCurve(Springs.soft);

/// 위로 휜 호(이차 베지어) 위의 점
Offset _arc(Offset a, Offset b, double lift, double t) {
  final cx = (a.dx + b.dx) / 2;
  final cy = math.min(a.dy, b.dy) - lift;
  final u = 1 - t;
  return Offset(u * u * a.dx + 2 * u * t * cx + t * t * b.dx, u * u * a.dy + 2 * u * t * cy + t * t * b.dy);
}

/// 물결(납작한 타원 테 — 핀이 꽂힌 자리)
void _ripple(Canvas canvas, Offset at, double t, Color color) {
  if (t <= 0 || t >= 1) return;
  final w = 28 * (0.2 + t);
  canvas.drawOval(
    Rect.fromCenter(center: at, width: w, height: w * 0.32),
    Paint()
      ..color = color.withValues(alpha: 0.8 * (1 - t))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6,
  );
}

class _Card {
  const _Card(this.at, this.rot, this.cat, this.to);
  final Offset at;
  final double rot;
  final PlaceCategory cat;
  final Offset to;
}

// ---------- 장 1: DM으로 보내기 ----------

class _DmScene extends StatelessWidget {
  const _DmScene({required this.line});
  final Timeline line;

  static const _cards = [
    _Card(Offset(74, 138), -9, PlaceCategory.cafe, Offset.zero),
    _Card(Offset(110, 146), 6, PlaceCategory.restaurant, Offset.zero),
  ];
  static const _route = [Offset(136, 98), Offset(190, 30), Offset(226, 112)];
  static const _bubble = Rect.fromLTWH(222, 104, 80, 60);

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final fly = line.seg(240, 620);
    final label = line.seg(300, 200);
    final bubble = line.spring(800, _pop);
    final bubbleIn = line.seg(800, 120);
    // 비행기는 말풍선에 닿으며 사라지고 점선만 남음
    final planeOut = 1 - line.seg(860, 120);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _Paint((canvas) {
              for (var i = 0; i < _cards.length; i++) {
                final k = _cards[i];
                final p = line.spring(i * 80.0, _enter);
                final o = line.seg(i * 80.0, 150);
                if (o <= 0) continue;
                canvas.saveLayer(null, Paint()..color = c.text1.withValues(alpha: o));
                paintMiniReel(canvas, k.at + Offset(-24 * (1 - p), 40 * (1 - p)), 60, k.cat, c, rot: k.rot, lines: 3);
                canvas.restore();
              }
            }),
          ),
        ),
        // 'DM' 점선과 종이비행기(지나간 자리에 점선)
        Positioned.fill(
          child: RouteLine(points: _route, progress: Ease.inOut.transform(fly), curve: 0.6, width: 2.5),
        ),
        if (planeOut > 0)
          Positioned.fill(
            child: Opacity(
              opacity: planeOut,
              child: PaperPlane(points: _route, progress: fly, size: 24, curve: 0.6),
            ),
          ),
        // 'DM' 이름표
        Positioned(
          left: 158,
          top: 2,
          child: Opacity(
            opacity: label,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(999)),
              child: Text('DM', style: t.captionStrong.copyWith(color: c.accentText, height: 1.3)),
            ),
          ),
        ),
        // 트리핀 말풍선(받는 쪽)
        Positioned.fromRect(
          rect: _bubble,
          child: Opacity(
            opacity: bubbleIn,
            child: Transform.scale(
              scale: 0.6 + 0.4 * bubble,
              alignment: Alignment.bottomLeft,
              child: CustomPaint(
                painter: _BubblePainter(fill: c.raised, line: c.line),
                child: const Center(
                  child: Padding(padding: EdgeInsets.only(bottom: 6), child: BrandPin(size: 26, ring: false)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 말풍선(둥근 사각 + 왼쪽 아래 꼬리)
class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.fill, required this.line});
  final Color fill, line;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width, size.height - 8), const Radius.circular(16));
    final p = Path()
      ..addRRect(body)
      ..moveTo(10, size.height - 14)
      ..lineTo(6, size.height)
      ..lineTo(24, size.height - 9)
      ..close();
    canvas.drawPath(p, Paint()..color = fill);
    canvas.drawPath(
      p,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.fill != fill || old.line != line;
}

// ---------- 장 2: 핀이 튀어나와 지도에 꽂힘 ----------

class _PinScene extends StatelessWidget {
  const _PinScene({required this.line});
  final Timeline line;

  static const _map = Rect.fromLTWH(132, 26, 176, 188);
  static const _cards = [
    _Card(Offset(52, 134), -12, PlaceCategory.restaurant, Offset(178, 92)),
    _Card(Offset(84, 122), -1, PlaceCategory.cafe, Offset(262, 70)),
    _Card(Offset(116, 136), 10, PlaceCategory.sight, Offset(244, 172)),
  ];
  static const _cardW = 54.0;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final route = line.seg(840, 340, Ease.inOut);
    return CustomPaint(
      size: kSceneDesign,
      painter: _Paint((canvas) {
        final mapIn = line.seg(0, 250);
        if (mapIn > 0) {
          canvas.saveLayer(null, Paint()..color = c.text1.withValues(alpha: mapIn));
          paintMapPatch(canvas, _map, c, seed: 5, radius: 18);
          canvas.restore();
        }
        if (route > 0) {
          RoutePainter(
            points: [_cards[0].to, _cards[2].to, _cards[1].to],
            color: c.accent,
            curve: 0.55,
            progress: route,
            width: 2.5,
          ).paint(canvas, kSceneDesign);
        }
        final cardH = _cardW * 16 / 9;
        for (var i = 0; i < _cards.length; i++) {
          final k = _cards[i];
          final p = line.spring(i * 80.0, _enter);
          final o = line.seg(i * 80.0, 150);
          if (o <= 0) continue;
          final at = k.at + Offset(-30 * (1 - p), 40 * (1 - p));
          canvas.saveLayer(null, Paint()..color = c.text1.withValues(alpha: o));
          paintMiniReel(canvas, at, _cardW, k.cat, c, rot: k.rot * p, lines: 3);
          // 스캔 선(카드 안에서 위 → 아래 한 번)
          final s = line.seg(240 + i * 60.0, 360, Ease.inOut);
          if (s > 0 && s < 1) {
            canvas
              ..save()
              ..translate(at.dx, at.dy)
              ..rotate(k.rot * p * math.pi / 180)
              ..clipRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: _cardW, height: cardH), const Radius.circular(7)));
            final y = -cardH / 2 - 16 + (cardH + 16) * s;
            canvas.drawRect(Rect.fromLTWH(-_cardW / 2, y, _cardW, 14), Paint()..color = c.accent.withValues(alpha: 0.16));
            canvas.drawRect(Rect.fromLTWH(-_cardW / 2, y + 14, _cardW, 2.5), Paint()..color = c.accent);
            canvas.restore();
          }
          canvas.restore();
        }
        // 핀: 카드 위에서 튀어나와 호를 그리며 지도로(0.3 → 1.2 → 1), 닿으면 물결
        for (var i = 0; i < _cards.length; i++) {
          final k = _cards[i];
          final start = 400 + i * 70.0;
          final f = line.seg(start, 380, Ease.inOut);
          if (f <= 0) continue;
          final from = Offset(k.at.dx, k.at.dy - cardH / 2 + 6);
          final at = _arc(from, k.to, 46 + i * 8.0, f);
          final scale = f < 0.15 ? 0.3 + (f / 0.15) * 0.9 : (f < 0.9 ? 1.2 - (f - 0.15) / 0.75 * 0.15 : 1.05 - (f - 0.9) / 0.1 * 0.05);
          if (line.value < 1) _ripple(canvas, k.to, line.seg(start + 380, 300, Ease.out), c.cat(k.cat).bg);
          paintScenePin(canvas, at, 24 * scale, c, tone: ScenePinTone.category, category: k.cat);
          canvas.drawCircle(at, 2.6 * scale, Paint()..color = c.accent);
        }
      }),
    );
  }
}

// ---------- 장 3: 동선 + 보딩 티켓 + 도장 ----------

class _TicketScene extends StatelessWidget {
  const _TicketScene({required this.line, required this.play});
  final Timeline line;
  final bool play;

  static const _map = Rect.fromLTWH(30, 10, 260, 116);
  static const _stops = [Offset(84, 86), Offset(166, 44), Offset(240, 82)];
  static const _ticket = Rect.fromLTWH(36, 142, 248, 84);

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final rise = line.spring(260, _soft);
    final riseIn = line.seg(260, 200);
    final stubX = _ticket.width * (1 - 0.26);
    final code = TripinText.tabular(TripinText.resize(t.code, 20, 24)).copyWith(color: c.text1);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 지도 조각 + 번호 핀
        Positioned.fill(
          child: CustomPaint(
            painter: _Paint((canvas) {
              final mapIn = line.seg(0, 250);
              if (mapIn <= 0) return;
              canvas.saveLayer(null, Paint()..color = c.text1.withValues(alpha: mapIn));
              paintMapPatch(canvas, _map, c, seed: 7, radius: 16);
              canvas.restore();
            }),
          ),
        ),
        // 동선 루트: 그려진 뒤 점선이 흐름(장 3의 루프 하나 — AmbientLoop라 화면 밖·덮임·움직임 줄이기면 멈춤)
        Positioned.fill(
          child: AnimatedRouteLine(
            points: _stops,
            play: play,
            delay: const Duration(milliseconds: 440),
            duration: const Duration(milliseconds: 520),
            curve: 0.5,
            width: 2.5,
            flow: true,
          ),
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: _Paint((canvas) {
              for (var i = 0; i < _stops.length; i++) {
                final start = 120 + i * 120.0;
                final f = line.seg(start, 200, Curves.easeIn);
                if (f <= 0) continue;
                final land = line.spring(start + 200, _pop);
                final squash = line.ms < start + 200 ? 0.0 : (1 - land) * 0.2;
                final box = pinBoxSize(PinKind.number, 22);
                final a = pinAnchor(PinKind.number, 22);
                final at = _stops[i] + Offset(0, -28 * (1 - f));
                if (line.value < 1) _ripple(canvas, _stops[i] + const Offset(0, 9), line.seg(start + 200, 400, Ease.out), c.accent);
                canvas
                  ..save()
                  ..translate(at.dx, at.dy)
                  ..scale(1 + squash * 0.75, 1 - squash)
                  ..translate(-a.dx, -a.dy);
                paintPin(
                  canvas,
                  Offset.zero & box,
                  PinKind.number,
                  c,
                  num: i + 1,
                  numStyle: t.micro.copyWith(color: c.onAccent, fontWeight: FontWeight.w800),
                );
                canvas.restore();
              }
            }),
          ),
        ),
        // 보딩 티켓(아래에서 인쇄되듯)
        Positioned.fromRect(
          rect: _ticket,
          child: Opacity(
            opacity: riseIn,
            child: Transform.translate(
              offset: Offset(0, 40 * (1 - rise)),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _Paint((canvas) => paintTicketOutline(canvas, Offset.zero & _ticket.size, c, stub: 0.26))),
                  ),
                  Positioned(
                    left: 16,
                    top: 0,
                    bottom: 0,
                    child: Center(child: Text('ICN', style: code)),
                  ),
                  Positioned(
                    left: 74,
                    width: stubX - 74 - 70,
                    top: 0,
                    bottom: 0,
                    child: CustomPaint(
                      painter: _Paint((canvas) {
                        final w = stubX - 74 - 70;
                        RoutePainter(
                          points: [Offset(4, _ticket.height / 2), Offset(w - 4, _ticket.height / 2)],
                          color: c.accent,
                          curve: 0,
                          width: 2,
                          ends: true,
                          endFill: c.raised,
                          progress: line.seg(420, 400, Ease.inOut),
                        ).paint(canvas, Size(w, _ticket.height));
                      }),
                    ),
                  ),
                  Positioned(
                    left: stubX - 62,
                    top: 0,
                    bottom: 0,
                    child: Center(child: Text('TYO', style: code)),
                  ),
                  // 그루터기 도장(장면의 마지막 박자 — 햅틱 없음, 연출 자체)
                  Positioned(
                    left: stubX + (_ticket.width - stubX - 56) / 2,
                    top: (_ticket.height - 56) / 2,
                    width: 56,
                    height: 56,
                    child: PassportStamp(
                      text: '탑승 확정',
                      mark: StampMark.check,
                      size: 56,
                      play: play,
                      delay: const Duration(milliseconds: 760),
                      seed: 11,
                      decorative: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 캔버스 함수 하나를 그리는 화가
class _Paint extends CustomPainter {
  _Paint(this.fn);
  final void Function(Canvas canvas) fn;

  @override
  void paint(Canvas canvas, Size size) => fn(canvas);

  @override
  bool shouldRepaint(_Paint old) => true;
}
