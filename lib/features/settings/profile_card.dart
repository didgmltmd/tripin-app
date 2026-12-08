// 설정 첫 칸 프로필·인스타 카드의 조각(옛 계정 시트 A1의 머리·도장 줄을 옮김 — 주인 결정 2026-12-08: 아바타 → 설정 전체 화면).
// - 머리: Avatar 56 + 닉네임 title2 + 가입 수단 caption(웹 methodCaption).
// - 인스타 연결 도장 줄(G11): 작은 이름 '인스타 연결' → 가로로 원형 도장 80: 연결된 계정마다 PassportStamp(igName, 연결한 날 YYYY.MM.DD, 로고)
//   — 누름 없음. 미연결이면 점선 빈 원 + '인스타 계정 연결하기'(→ /connect), 연결돼 있으면 마지막에 점선 빈 원 '다른 인스타 계정 연결'.
//   설정을 이 실행에서 처음 열 때만 120ms 간격으로 찍힘(햅틱 없음 — 결과가 아니라 보여 주기).
import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../data/models/models.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/pressable.dart';
import '../../util/format.dart';
import 'settings_actions.dart';
import 'settings_copy.dart';

/// 공급자 이름(웹 PROVIDER_NAME)
const Map<String, String> kProviderName = {'kakao': '카카오', 'google': 'Google'};

/// 머리 caption: 가입 수단, 또는 닉네임 계정에 소셜 연결 권유(키가 있을 때) — 웹 methodCaption 그대로
String methodCaption({required List<String> methods, required Map<String, bool> providers}) {
  final social = methods.where((m) => m == 'kakao' || m == 'google').toList();
  if (social.isNotEmpty) return social.map((p) => '${kProviderName[p]} 계정').join(' · ');
  if (providers['kakao'] ?? false) return '카카오 계정을 연결하면 다른 기기에서도 이어 써요';
  if (providers['google'] ?? false) return 'Google 계정을 연결하면 다른 기기에서도 이어 써요';
  return '닉네임으로 가입했어요';
}

/// epoch ms → 'YYYY.MM.DD'(기기 시간대)
String linkStampDate(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}.${two(d.month)}.${two(d.day)}';
}

/// 도장 지름(설정 카드에서는 96 대신 80)
const double kProfileStamp = 80;

/// 도장 칸 폭(도장 + 아래 두 줄 이름 — 칸마다 같아 줄 높이가 같다)
const double _kStampCell = 96;

/// 이 앱 실행에서 도장 줄을 이미 보여 줬는지(처음 열 때만 찍힘)
bool _stampsShown = false;

/// 이번에 도장을 찍을지(처음 한 번만 true) — 설정 화면이 열릴 때 한 번 부른다
bool takeStampPlay() {
  final play = !_stampsShown;
  _stampsShown = true;
  return play;
}

/// (시험용) '처음 열 때'를 되돌림
@visibleForTesting
void debugResetSettingsStamps() => _stampsShown = false;

/// 머리: 아바타 56 + 닉네임 + 가입 수단
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, required this.nickname, required this.caption});
  final String nickname;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(T.s5, T.s5, T.s5, T.s4),
      child: Row(
        children: [
          Avatar(nickname, size: 56),
          const SizedBox(width: T.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nickname, style: t.title2.copyWith(color: c.text1), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(caption, style: t.caption.copyWith(color: c.text2), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 인스타 연결 도장 줄(이름 줄 + 가로 스크롤 — 시작 x ≥ 20이라 가장자리 뒤로와 다투지 않음)
class StampStrip extends StatelessWidget {
  const StampStrip({super.key, required this.links, required this.play});
  final List<Link> links;
  final bool play;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final items = <Widget>[
      for (var i = 0; i < links.length; i++)
        _StampItem(
          label: igName(links[i].username),
          semanticsLabel: '${igName(links[i].username)} 연결됨, ${linkStampDate(links[i].linkedAt)}',
          child: PassportStamp(
            text: igName(links[i].username),
            date: linkStampDate(links[i].linkedAt),
            mark: StampMark.logo,
            size: kProfileStamp,
            play: play,
            delay: Duration(milliseconds: 120 * i),
            seed: links[i].linkedAt,
            decorative: true,
          ),
        ),
      _ConnectSlot(label: links.isEmpty ? kConnectInsta : kConnectInstaMore),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(T.s5, T.s1, T.s5, T.s3),
          child: Semantics(header: true, child: Text(kProfileInstaLabel, style: t.captionStrong.copyWith(color: c.text2))),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: T.s5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: T.s3), items[i]],
            ],
          ),
        ),
        const SizedBox(height: T.s3),
      ],
    );
  }
}

/// 도장 하나 + 아래 caption(폭 고정 — 줄 높이가 같게)
class _StampItem extends StatelessWidget {
  const _StampItem({required this.label, required this.child, this.semanticsLabel});
  final String label;
  final Widget child;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Semantics(
      label: semanticsLabel ?? label,
      container: true,
      excludeSemantics: true,
      child: SizedBox(
        width: _kStampCell,
        child: Column(
          children: [
            SizedBox.square(dimension: kProfileStamp, child: child),
            const SizedBox(height: T.s2),
            Text(label, style: t.caption.copyWith(color: c.text2), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// 점선 빈 원(누르면 /connect)
class _ConnectSlot extends StatelessWidget {
  const _ConnectSlot({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Pressable(
      onTap: () => connectInstagram(context),
      semanticsLabel: label,
      child: SizedBox(
        width: _kStampCell,
        child: Column(
          children: [
            SizedBox.square(
              dimension: kProfileStamp,
              child: CustomPaint(
                painter: _DashedCircle(color: c.lineStrong),
                child: Center(child: TripinIcon(TI.plus, size: 24, color: c.text2)),
              ),
            ),
            const SizedBox(height: T.s2),
            Text(label, style: t.caption.copyWith(color: c.text1), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _DashedCircle extends CustomPainter {
  _DashedCircle({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 1.5;
    final p = Path()..addOval(Rect.fromCircle(center: size.center(Offset.zero), radius: r));
    canvas.drawPath(
      dashPath(p, dashArray: CircularIntervalList<double>([5, 5])),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}
