// 릴스 영상 재생(몰입 보기 한 장의 영상 하나).
// - ReelPlayback: 파일 받기(ReelVideoStore) → 플레이어 준비 → '보일 때만' 재생·반복. 화면은 이 객체 하나만 듣는다.
//   phase: loading(받는 중·준비 중 — 아래 프레임 사진이 보임) → ready(첫 장면이 그려짐) / failed(프레임 사진·임베드로 돌아감)
//   setVisible(true)면 재생(사용자가 멈춰 두었으면 그대로), false면 그 자리에서 멈춤. leave()는 멈추고 처음으로 되감는다(다른 장으로 넘어감).
// - ReelPlayer: 플레이어 한 겹(video_player를 감쌈). 시험은 ReelPlayback.debugPlayer로 가짜를 넣는다.
// - ReelSound: 소리 켬·끔은 앱이 켜져 있는 동안 모든 릴스가 같이 쓴다. 처음은 끔 — video_player가 iOS 소리 범주를 playback으로 올려
//   무음 스위치와 상관없이 소리가 나기 때문(열자마자 큰 소리가 나지 않게). 한 번 켜면 다음 릴스도 켜진 채다.
//   mixWithOthers: 소리를 꺼 둔 영상이 사용자가 듣던 음악을 끊지 않게.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'reel_video_store.dart';

/// 플레이어 한 겹. value가 바뀌면 알린다.
abstract class ReelPlayer implements Listenable {
  Future<void> init();
  Future<void> play();
  Future<void> pause();
  Future<void> seekToStart();
  Future<void> setVolume(double v);

  /// 준비 끝(크기·길이를 앎)
  bool get ready;
  bool get playing;
  Duration get position;
  Duration get duration;

  /// 영상 크기(준비 전 0)
  Size get size;
  bool get hasError;

  /// 영상 그림(자기 크기 = size로 그린다 — 부른 쪽이 FittedBox로 채움)
  Widget view();
  Future<void> dispose();
}

class _VideoPlayer implements ReelPlayer {
  _VideoPlayer(File file) : _c = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
  final VideoPlayerController _c;

  @override
  void addListener(VoidCallback listener) => _c.addListener(listener);
  @override
  void removeListener(VoidCallback listener) => _c.removeListener(listener);

  @override
  Future<void> init() async {
    await _c.initialize();
    await _c.setLooping(true);
  }

  @override
  Future<void> play() => _c.play();
  @override
  Future<void> pause() => _c.pause();
  @override
  Future<void> seekToStart() => _c.seekTo(Duration.zero);
  @override
  Future<void> setVolume(double v) => _c.setVolume(v);
  @override
  bool get ready => _c.value.isInitialized;
  @override
  bool get playing => _c.value.isPlaying;
  @override
  Duration get position => _c.value.position;
  @override
  Duration get duration => _c.value.duration;
  @override
  Size get size => _c.value.size;
  @override
  bool get hasError => _c.value.hasError;
  @override
  Widget view() => VideoPlayer(_c);
  @override
  Future<void> dispose() => _c.dispose();
}

/// 소리 켬·끔(앱이 켜져 있는 동안 모든 릴스가 같이 씀). 처음은 끔.
abstract final class ReelSound {
  static final ValueNotifier<bool> muted = ValueNotifier(true);
}

enum ReelPhase { loading, ready, failed }

class ReelPlayback extends ChangeNotifier {
  ReelPlayback(this.rel) {
    ReelSound.muted.addListener(_applyVolume);
    unawaited(_start());
  }

  /// Save.videoUrl(상대 경로)
  final String rel;

  /// 시험 전용: 있으면 video_player 대신 이 플레이어를 쓴다
  @visibleForTesting
  static ReelPlayer Function(File file)? debugPlayer;

  ReelPlayer? _player;
  ReelPhase _phase = ReelPhase.loading;
  bool _visible = false;
  bool _userPaused = false;
  bool _disposed = false;

  ReelPhase get phase => _phase;

  /// 준비된 플레이어(phase == ready일 때만)
  ReelPlayer? get player => _phase == ReelPhase.ready ? _player : null;

  /// 사용자가 눌러 멈춰 둠
  bool get userPaused => _userPaused;

  /// 받는 중이면 진행(0~1) — 없으면 null
  ValueListenable<double>? get downloadProgress => _phase == ReelPhase.loading ? ReelVideoStore.progressOf(rel) : null;

  /// 재생 진행(0~1). 준비 전·길이 모름은 0.
  double get progress {
    final p = player;
    if (p == null) return 0;
    final total = p.duration.inMilliseconds;
    return total <= 0 ? 0 : (p.position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  Future<void> _start() async {
    try {
      final file = await ReelVideoStore.file(rel);
      if (_disposed) return;
      final p = (debugPlayer ?? _VideoPlayer.new)(file);
      _player = p;
      await p.init();
      if (_disposed) {
        unawaited(p.dispose());
        return;
      }
      if (!p.ready || p.hasError) throw StateError('영상 준비 실패');
      await p.setVolume(ReelSound.muted.value ? 0 : 1);
      p.addListener(_onPlayer);
      _phase = ReelPhase.ready;
      notifyListeners();
      _sync();
    } on Object {
      if (_disposed) return;
      final p = _player;
      _player = null;
      unawaited(p?.dispose());
      _phase = ReelPhase.failed;
      notifyListeners();
    }
  }

  void _onPlayer() {
    if (_disposed) return;
    if (_player?.hasError ?? false) {
      final p = _player;
      _player = null;
      p?.removeListener(_onPlayer);
      unawaited(p?.dispose());
      _phase = ReelPhase.failed;
    }
    notifyListeners();
  }

  void _applyVolume() => unawaited(player?.setVolume(ReelSound.muted.value ? 0 : 1));

  void _sync() {
    final p = player;
    if (p == null) return;
    if (_visible && !_userPaused) {
      if (!p.playing) unawaited(p.play());
    } else if (p.playing) {
      unawaited(p.pause());
    }
  }

  /// 이 장이 지금 보이는지(지금 페이지 · 앱이 앞 · 덮이지 않음 · 위에 뜬 것이 없음). 안 보이면 그 자리에서 멈추고, 다시 보이면 이어서 튼다.
  /// autoplay가 false면(움직임 줄이기) 보이게 될 때 멈춘 채로 두고 사용자가 눌러 튼다.
  void setVisible(bool on, {bool autoplay = true}) {
    if (_disposed || on == _visible) return;
    _visible = on;
    if (on && !autoplay) _userPaused = true;
    _sync();
    notifyListeners();
  }

  /// 다른 장으로 넘어감: 멈추고 처음으로 되감는다(다시 오면 처음부터 자동 재생).
  void leave() {
    if (_disposed) return;
    _visible = false;
    _userPaused = false;
    final p = player;
    if (p != null) unawaited(p.pause().then((_) => _disposed ? null : p.seekToStart()));
    notifyListeners();
  }

  /// 누름: 멈춤이면 재생, 재생이면 멈춤
  void toggle() {
    if (_disposed || player == null) return;
    _userPaused = !_userPaused;
    _sync();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ReelSound.muted.removeListener(_applyVolume);
    final p = _player;
    _player = null;
    p?.removeListener(_onPlayer);
    unawaited(p?.dispose());
    super.dispose();
  }
}

/// 화면을 꽉 채우는 영상 그림(가운데 기준으로 넘치는 쪽을 자름 — 프레임 사진과 같은 맞춤).
class ReelVideoView extends StatelessWidget {
  const ReelVideoView(this.player, {super.key});
  final ReelPlayer player;

  @override
  Widget build(BuildContext context) {
    final s = player.size;
    if (s.isEmpty) return const SizedBox.shrink();
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: s.width, height: s.height, child: player.view()),
      ),
    );
  }
}
