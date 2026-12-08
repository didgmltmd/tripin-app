// A1 계정 시트(명세 §7 A1 — 웹 features/auth/account-sheet.tsx 문구·규칙). 떠 있는 한 장, 높이 0.8(고정).
// 머리: Avatar 48 + 닉네임 title2 + 가입 수단 caption(웹 methodCaption).
// 인스타 연결 도장 줄(G11): SectionHeader '인스타 연결' → 가로로 원형 도장 80: 연결된 계정마다
//   PassportStamp(igName, 연결한 날 YYYY.MM.DD, 로고) — 누름 없음. 미연결이면 점선 빈 원 + '인스타 계정 연결하기'(→ /connect),
//   연결돼 있으면 마지막에 점선 빈 원 '다른 인스타 계정 연결'. 시트를 처음 열 때만 120ms 간격으로 찍힘(햅틱 없음 — 보여 주기).
// 그 아래: 켜진 공급자만 SoonRow(kakao-link·google-link) → SoonRow(notifications) → [로그아웃](M secondary, A4) →
//   SoonRow(account-delete)(O14 — API가 생기면 2단 확인) → 디버그 빌드만 '그래픽 확인' → 맨 아래 앱 버전 caption.
//   '개인정보 처리방침'은 주소가 정해지기 전(O9)이라 그리지 않는다.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_drawing/path_drawing.dart';

import '../../copy/soon.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../dev/gallery_screen.dart';
import '../../ui/graphics/passport_stamp.dart';
import '../../ui/icons/tripin_icon.dart';
import '../../ui/routes/covered_scope.dart';
import '../../ui/sheets/app_sheet.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/theme/tripin_text.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../util/format.dart';
import 'sign_out.dart';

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

const String kAccountInstaSection = '인스타 연결';
const String kAccountConnect = '인스타 계정 연결하기';
const String kAccountConnectMore = '다른 인스타 계정 연결';
const String kAccountSignOut = '로그아웃';
const String kAccountGallery = '그래픽 확인';

/// 계정 시트 높이(화면 비율 — 시트마다 고정)
const SheetHeight kAccountSheetHeight = SheetHeight.fraction(0.8);

/// 도장 지름(이 시트에서는 96 대신 80)
const double kAccountStamp = 80;

/// epoch ms → 'YYYY.MM.DD'(기기 시간대)
String linkStampDate(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}.${two(d.month)}.${two(d.day)}';
}

/// 이 앱 실행에서 도장 줄을 이미 보여 줬는지(처음 열 때만 찍힘)
bool _stampsShown = false;

/// (시험용) '처음 열 때'를 되돌림
@visibleForTesting
void debugResetAccountStamps() => _stampsShown = false;

/// 계정 시트를 연다(상단 바 아바타). 로그아웃 상태면 아무것도 하지 않는다.
Future<void> showAccountSheet(BuildContext context) {
  final user = ProviderScope.containerOf(context, listen: false).read(sessionProvider).user;
  if (user == null) return Future.value();
  final play = !_stampsShown;
  _stampsShown = true;
  return showSheet<void>(
    context,
    height: kAccountSheetHeight,
    semanticsLabel: user.nickname,
    builder: (context) => _AccountSheet(playStamps: play),
  );
}

class _AccountSheet extends ConsumerWidget {
  const _AccountSheet({required this.playStamps});
  final bool playStamps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    final s = ref.watch(sessionProvider);
    final user = s.user;
    if (user == null) return const SizedBox.shrink();
    final connectable = [
      for (final p in const ['kakao', 'google'])
        if ((s.providers[p] ?? false) && !s.methods.contains(p)) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 머리(끌기 자리)
        SheetDragArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(T.s5, T.s5, T.s5, T.s4),
            child: Row(
              children: [
                Avatar(user.nickname, size: 48),
                const SizedBox(width: T.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          user.nickname,
                          style: t.title2.copyWith(color: c.text1),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        methodCaption(methods: s.methods, providers: s.providers),
                        style: t.caption.copyWith(color: c.text2),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: T.s5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(kAccountInstaSection),
                _StampRow(links: s.links, play: playStamps),
                const SizedBox(height: T.s3),
                for (final p in connectable) SoonRow(p == 'kakao' ? SoonId.kakaoLink : SoonId.googleLink),
                const SoonRow(SoonId.notifications),
                Padding(
                  padding: const EdgeInsets.fromLTRB(T.gutter, T.s3, T.gutter, T.s3),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TButton(
                      kAccountSignOut,
                      size: TButtonSize.m,
                      tone: TButtonTone.secondary,
                      icon: TI.logout,
                      onPressed: () => confirmSignOut(context),
                    ),
                  ),
                ),
                const SoonRow(SoonId.accountDelete),
                if (kDebugMode)
                  Padding(
                    // TTextButton 안쪽 여백(T.s2)만큼 덜어 글자 왼쪽 끝을 다른 줄과 맞춘다
                    padding: const EdgeInsets.fromLTRB(T.gutter - T.s2, T.s2, T.gutter, T.s2),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TTextButton(
                        kAccountGallery,
                        strong: false,
                        onPressed: () => Navigator.of(context, rootNavigator: true).push(coveredCupertinoRoute<void>((_) => const GalleryScreen())),
                      ),
                    ),
                  ),
                const SizedBox(height: T.s4),
                const _VersionLine(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 연결 도장 줄(가로 스크롤 — 시작 x ≥ 20이라 가장자리 뒤로와 다투지 않음)
class _StampRow extends StatelessWidget {
  const _StampRow({required this.links, required this.play});
  final List<Link> links;
  final bool play;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      for (var i = 0; i < links.length; i++)
        _StampItem(
          label: igName(links[i].username),
          semanticsLabel: '${igName(links[i].username)} 연결됨, ${linkStampDate(links[i].linkedAt)}',
          child: PassportStamp(
            text: igName(links[i].username),
            date: linkStampDate(links[i].linkedAt),
            mark: StampMark.logo,
            size: kAccountStamp,
            play: play,
            delay: Duration(milliseconds: 120 * i),
            seed: links[i].linkedAt,
            decorative: true,
          ),
        ),
      _ConnectSlot(label: links.isEmpty ? kAccountConnect : kAccountConnectMore),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: T.s4), items[i]],
        ],
      ),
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
        width: 96,
        child: Column(
          children: [
            SizedBox.square(dimension: kAccountStamp, child: child),
            const SizedBox(height: T.s2),
            Text(
              label,
              style: t.caption.copyWith(color: c.text2),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// 점선 빈 원(누르면 시트를 닫고 /connect)
class _ConnectSlot extends StatelessWidget {
  const _ConnectSlot({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    void go() {
      final router = GoRouter.of(context);
      SheetScope.close<void>(context);
      router.push('/connect');
    }

    return Pressable(
      onTap: go,
      semanticsLabel: label,
      child: SizedBox(
        width: 96,
        child: Column(
          children: [
            SizedBox.square(
              dimension: kAccountStamp,
              child: CustomPaint(
                painter: _DashedCircle(color: c.lineStrong),
                child: Center(child: TripinIcon(TI.plus, size: 24, color: c.text2)),
              ),
            ),
            const SizedBox(height: T.s2),
            Text(
              label,
              style: t.caption.copyWith(color: c.text1),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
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

/// 맨 아래 앱 버전('v0.1.0 (1)')
class _VersionLine extends StatefulWidget {
  const _VersionLine();

  @override
  State<_VersionLine> createState() => _VersionLineState();
}

class _VersionLineState extends State<_VersionLine> {
  static String? _cached;
  String _text = _cached ?? 'v0.1.0 (1)';

  @override
  void initState() {
    super.initState();
    if (_cached == null) _load();
  }

  Future<void> _load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _cached = 'v${info.version} (${info.buildNumber})';
      if (mounted) setState(() => _text = _cached!);
    } on Object {
      // 플러그인이 없는 곳(시험)은 기본값
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: T.gutter),
      child: Text(_text, style: TripinText.tabular(t.caption.copyWith(color: c.text2))),
    );
  }
}
