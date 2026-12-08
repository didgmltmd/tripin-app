// 상태 보기(명세 §6.1 StatusView·StatusPreset·ErrorView, 웹 ui/status.tsx).
// page: 장면(200×150) → 16 → 제목 title1 → 8 → 보조 body2 text2(최대 3줄) → (note) → 주 버튼은 CtaBar로 바닥(보조는 그 아래 글자 버튼).
// section: 같은 순서, 제목 title2, 주 버튼 L 인라인. inline: 제목 body2 + [다시 시도] M secondary, 높이는 그 자리 스켈레톤과 같게(minHeight).
// StatusPreset: 9종 문구·장면은 lib/copy/status_copy.dart(웹 preset 그대로). 이동은 앱 경로(kWebToAppPath) — go_router로 go.
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../copy/copy.dart' show kErrorInlineFallbackTitle, kErrorInlineOfflineTitle, kRetryLabel;
import '../../copy/status_copy.dart';
import '../../data/api/api_error.dart';
import '../graphics/scenes/empty_scene.dart';
import '../theme/tokens.dart';
import '../theme/tripin_colors.dart';
import '../theme/tripin_text.dart';
import 'buttons.dart';
import 'cta_bar.dart';

enum StatusMode { page, section, inline }

class StatusAction {
  const StatusAction(this.label, this.onPressed, {this.icon, this.loading = false});
  final String label;
  final VoidCallback onPressed;
  final String? icon;
  final bool loading;
}

class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.title,
    this.sub,
    this.action,
    this.secondary,
    this.note,
    this.mode = StatusMode.page,
    this.scene,
    this.scenePlay = true,
    this.extra,
    this.minHeight,
  });

  final String title;
  final String? sub;
  final StatusAction? action;
  final StatusAction? secondary;
  final String? note;
  final StatusMode mode;
  final EmptySceneKind? scene;
  final bool scenePlay;
  final Widget? extra;

  /// inline: 그 자리 스켈레톤 높이
  final double? minHeight;

  @override
  Widget build(BuildContext context) {
    final c = TripinColors.of(context);
    final t = TripinText.of(context);
    if (mode == StatusMode.inline) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight ?? 0),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: T.gutter, vertical: T.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(liveRegion: true, child: Text(title, style: t.body2.copyWith(color: c.text1), textAlign: TextAlign.center)),
                if (action != null) ...[
                  const SizedBox(height: T.s3),
                  TButton(action!.label, size: TButtonSize.m, tone: TButtonTone.secondary, onPressed: action!.onPressed, loading: action!.loading),
                ],
              ],
            ),
          ),
        ),
      );
    }
    final page = mode == StatusMode.page;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (scene != null) ...[EmptyScene(kind: scene!, play: scenePlay), const SizedBox(height: T.s4)],
        Semantics(
          header: true,
          child: Text(
            title,
            style: (page ? t.title1 : t.title2).copyWith(color: c.text1),
            textAlign: TextAlign.center,
          ),
        ),
        if (sub != null) ...[
          const SizedBox(height: T.s2),
          Text(sub!, style: t.body2.copyWith(color: c.text2), textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis),
        ],
        if (note != null) ...[
          const SizedBox(height: T.s2),
          Text(note!, style: t.caption.copyWith(color: c.text2), textAlign: TextAlign.center),
        ],
        if (extra != null) ...[const SizedBox(height: T.s4), extra!],
        if (!page && action != null) ...[
          const SizedBox(height: T.s6),
          TButton(action!.label, onPressed: action!.onPressed, icon: action!.icon, loading: action!.loading),
          if (secondary != null) TTextButton(secondary!.label, onPressed: secondary!.onPressed),
        ],
      ],
    );
    final centered = Padding(padding: const EdgeInsets.symmetric(horizontal: T.gutter + T.s4), child: body);
    if (!page) return Center(child: centered);
    return Column(
      children: [
        Expanded(child: Center(child: SingleChildScrollView(child: centered))),
        if (action != null)
          CtaBar(
            topLine: false,
            after: secondary == null ? null : TTextButton(secondary!.label, onPressed: secondary!.onPressed),
            children: [TButton(action!.label, full: true, onPressed: action!.onPressed, icon: action!.icon, loading: action!.loading)],
          ),
      ],
    );
  }
}

/// 상태 9종 프리셋(문구·장면은 웹 그대로, 이동은 앱 경로)
class StatusPreset extends StatelessWidget {
  const StatusPreset(this.kind, {super.key, this.action, this.loggedIn = true, this.mode = StatusMode.page, this.scenePlay = true});

  final StatusKind kind;

  /// 화면이 주는 행동(다시 시도·새 코드 받기). 없으면 웹 이동 주소의 앱 경로로 go
  final StatusAction? action;
  final bool loggedIn;
  final StatusMode mode;
  final bool scenePlay;

  @override
  Widget build(BuildContext context) {
    final copy = statusCopy(kind, loggedIn: loggedIn);
    final to = copy.to;
    final act = action ??
        (to == null
            ? null
            : StatusAction(copy.actionLabel, () {
                final r = GoRouter.maybeOf(context);
                r?.go(to);
              }));
    final scene = EmptySceneKind.fromWire(copy.scene) ?? sceneForIcon(copy.icon);
    return StatusView(
      title: copy.title,
      sub: copy.sub,
      note: copy.note,
      action: act,
      mode: mode,
      scene: scene,
      scenePlay: scenePlay,
    );
  }
}

/// 오류 보기: offline이면 '인터넷 연결이 끊겼어요', 아니면 inlineTitle 또는 '잠시 문제가 생겼어요' + [다시 시도]
class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key, required this.retry, this.mode = StatusMode.inline, this.inlineTitle, this.minHeight});

  final Object error;
  final VoidCallback retry;
  final StatusMode mode;
  final String? inlineTitle;
  final double? minHeight;

  @override
  Widget build(BuildContext context) {
    final offline = isApiError(error, ApiCode.offline);
    if (mode == StatusMode.inline) {
      return StatusView(
        title: offline ? kErrorInlineOfflineTitle : (inlineTitle ?? kErrorInlineFallbackTitle),
        action: StatusAction(kRetryLabel, retry),
        mode: StatusMode.inline,
        minHeight: minHeight,
      );
    }
    return StatusPreset(offline ? StatusKind.offline : StatusKind.server, action: StatusAction(kRetryLabel, retry), mode: mode);
  }
}
