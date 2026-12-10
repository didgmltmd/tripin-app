// 설정 전체 화면(주인 결정 2026-12-08: 머리 줄 아바타 → 설정 전체 화면, 계정 시트는 없앰). 라우트 /settings — 루트 Navigator의
// coveredCupertinoPage(알약 숨김, 왼쪽 가장자리 밀어 뒤로). 들어오는 길은 장소·여행 탭 머리 줄의 SettingsAvatarButton 하나.
//  47  (←) TopBar '설정'(불투명 bg) — 오프라인 띠는 이 바 아래, 본문은 띠만큼 내려감
//  111 프로필·인스타 카드 → 묶음마다 [소제목 44 · 카드 · 안내 글] (표 settings_spec.dart 순서 그대로)
//  … 맨 아래 = 아래 안전 영역 + 32
// 묶음 안 줄이 모두 숨으면(준비 중 숨김 빌드) 소제목·안내 글까지 빠진다(닉네임 계정 경고는 늘 그려지는 프로필 묶음의 안내 글이라 남음).
// 줄 높이는 52 고정이라 값이 바뀌어도 출렁이지 않는다.
// 햅틱: 화면 열기·스크롤 없음. 스위치 selection 1번, 연결 해제 복사 light 1번(§8.4).
import 'dart:async';

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../copy/social_copy.dart' show socialName;
import '../../data/providers.dart';
import '../../ui/motion/motion.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/theme/tripin_colors.dart';
import '../../ui/widgets/avatar.dart';
import '../../ui/widgets/offline_band.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/rows.dart';
import '../../ui/widgets/top_bar.dart';
import 'device_settings.dart';
import 'profile_card.dart';
import 'settings_actions.dart';
import 'settings_copy.dart';
import 'settings_rows.dart';
import 'settings_spec.dart';
import 'social_link_row.dart';

/// 라우트 경로
const kSettingsPath = '/settings';

/// 아바타를 누름 → 설정 전체 화면. 로그아웃 상태거나 이미 설정이 맨 위면 아무것도 하지 않는다.
/// 기기 설정값은 Prefs에서 동기로 읽으므로(device_settings.dart) 기다리지 않고 바로 연다 — 첫 그림부터 저장된 스위치 값.
Future<void> openSettings(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(sessionProvider).user == null) return;
  final router = GoRouter.of(context);
  if (router.state.matchedLocation == kSettingsPath) return;
  await router.push<void>(kSettingsPath);
}

/// 장소·여행 탭 머리 줄 오른쪽 내 아바타 36(누름 칸 44) → 설정 전체 화면. 이름이 없으면(로그아웃) 같은 자리만 비워 둔다.
class SettingsAvatarButton extends StatelessWidget {
  const SettingsAvatarButton({super.key, required this.name});
  final String? name;

  @override
  Widget build(BuildContext context) {
    final n = name;
    if (n == null) return const SizedBox(width: T.tap, height: T.tap);
    return Pressable(
      onTap: () => openSettings(context),
      semanticsLabel: kSettingsAvatarLabel,
      scale: 0.92,
      child: ExcludeSemantics(
        child: SizedBox(width: T.tap, height: T.tap, child: Center(child: Avatar(n, size: 36))),
      ),
    );
  }
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// 도장은 이 실행에서 처음 열 때만 찍힘
  final bool _playStamps = takeStampPlay();
  String _version = appVersionNow;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
  }

  Future<void> _loadVersion() async {
    final v = await appVersionText();
    if (mounted && v != _version) setState(() => _version = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final session = ref.watch(sessionProvider);
    final toggles = ref.watch(deviceSettingsProvider);
    final user = session.user;
    final mq = MediaQuery.of(context);
    final env = SettingsEnv(session: session, dark: c.isDark, reduceMotion: reduceMotion(context));
    final children = <Widget>[];
    if (user != null) {
      for (final section in kSettingsSpec) {
        final items = section.shownItems(env);
        if (items.isEmpty) continue;
        final title = section.title;
        final note = section.note?.call(env);
        children.add(
          Padding(
            key: ValueKey(section.id),
            padding: EdgeInsets.only(top: children.isEmpty ? T.s2 : (title == null ? T.s6 : T.s3)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null) Padding(padding: const EdgeInsets.symmetric(horizontal: T.gutter), child: SectionHeader(title)),
                SettingsCard(children: [for (final i in items) _row(i, env, toggles)]),
                if (note != null) SettingsNote(note),
              ],
            ),
          ),
        );
      }
    }
    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              padding: EdgeInsets.only(top: TopBar.heightOf(context) + OfflineBand.inset(context), bottom: mq.padding.bottom + T.s8),
              children: children,
            ),
          ),
          const Positioned(left: 0, right: 0, top: 0, child: TopBar(title: kSettingsTitle)),
        ],
      ),
    );
  }

  Widget _row(SettingsItem item, SettingsEnv env, Map<DeviceToggle, bool> toggles) {
    final s = env.session;
    return switch (item) {
      SettingsProfileItem() => ProfileHeader(
          nickname: s.user?.nickname ?? '',
          caption: methodCaption(methods: s.methods),
        ),
      SettingsStampsItem() => StampStrip(links: s.links, play: _playStamps),
      SettingsSoonItem(:final id) => SoonRow(id),
      final SettingsSocialItem p => SocialLinkRow(key: ValueKey(p.provider), provider: p.provider, connected: p.connected(env)),
      final SettingsProviderItem p => p.connected(env)
          ? SettingsRow(
              leading: ProviderMark(p.provider, size: 22, color: TripinColors.of(context).text1),
              label: '${socialName(p.provider)} 계정',
              value: kProviderConnected,
            )
          : SoonRow(p.soon),
      SettingsSystemItem(:final icon, :final label, :final on) => SettingsRow(
          leading: RowIcon(icon),
          label: label,
          value: systemValue(on(env)),
          semanticsLabel: systemSemantics(label, on(env)),
        ),
      SettingsVersionItem(:final icon, :final label) => SettingsRow(leading: RowIcon(icon), label: label, value: _version),
      SettingsToggleItem(:final icon, :final label, :final toggle) => SettingsToggleRow(
          leading: RowIcon(icon),
          label: label,
          value: toggles[toggle] ?? toggle.defaultValue,
          onChanged: (on) => ref.read(deviceSettingsProvider.notifier).set(toggle, on),
        ),
      SettingsActionItem(:final icon, :final label, :final run, :final trailing, :final value, :final danger) => SettingsRow(
          leading: RowIcon(icon),
          label: label,
          value: value?.call(env),
          trailing: trailing,
          danger: danger,
          onTap: () => unawaited(run(context)),
        ),
    };
  }
}
