// 릴스 영상 시험 받침: 가짜 플레이어(ReelPlayback.debugPlayer)와 가짜 파일(ReelVideoStore.debugFetch).
// installFakeReelVideo()를 setUp에서 부르면 '/api/saves/<id>/video'가 그 저장의 FakeReelPlayer로 이어진다(tearDown에서 uninstall).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:tripin/ui/reel/reel_playback.dart';
import 'package:tripin/ui/reel/reel_video_store.dart';

class FakeReelPlayer extends ChangeNotifier implements ReelPlayer {
  FakeReelPlayer(this.file, {this.failInit = false});
  final File file;
  final bool failInit;

  /// 부른 순서: play · pause · seek0
  final log = <String>[];
  bool _ready = false, _playing = false;
  Duration _position = Duration.zero;
  double volume = 1;
  bool disposed = false;

  /// 재생 위치를 옮기고 알린다
  void at(Duration p) {
    _position = p;
    notifyListeners();
  }

  @override
  Future<void> init() async {
    if (failInit) throw StateError('init 실패');
    _ready = true;
  }

  @override
  Future<void> play() async {
    _playing = true;
    log.add('play');
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    log.add('pause');
    notifyListeners();
  }

  @override
  Future<void> seekToStart() async {
    _position = Duration.zero;
    log.add('seek0');
    notifyListeners();
  }

  @override
  Future<void> setVolume(double v) async => volume = v;
  @override
  bool get ready => _ready;
  @override
  bool get playing => _playing;
  @override
  Duration get position => _position;
  @override
  Duration get duration => const Duration(seconds: 20);
  @override
  Size get size => const Size(720, 1280);
  @override
  bool get hasError => false;

  /// 영상 자리 그림: 위아래 두 색 + 가운데 띠(사진과 구별되고, 꽉 채움·잘림을 눈으로 볼 수 있게)
  @override
  Widget view() => const DecoratedBox(
        key: ValueKey('fake-video'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2E6F8E), Color(0xFF2E6F8E), Color(0xFFE9C46A), Color(0xFFE9C46A), Color(0xFF7A4A2A), Color(0xFF7A4A2A)],
            stops: [0, 0.42, 0.42, 0.58, 0.58, 1],
          ),
        ),
      );

  @override
  Future<void> dispose() async {
    disposed = true;
    super.dispose();
  }
}

/// 저장 id → 그 저장의 가짜 플레이어(만들어진 것만)
final Map<int, FakeReelPlayer> fakeReelPlayers = {};

/// 받으려 한 영상 주소(순서대로)
final List<String> fakeReelFetched = [];

/// 이 저장들의 영상은 못 받는다(404)
Set<int> fakeReelMissing = {};

/// 플레이어 준비(init)를 실패시킨다
bool fakeReelFailInit = false;

int _idOf(String url) => int.parse(RegExp(r'/saves/(\d+)/video').firstMatch(url)!.group(1)!);

void installFakeReelVideo() {
  fakeReelPlayers.clear();
  fakeReelFetched.clear();
  fakeReelMissing = {};
  fakeReelFailInit = false;
  ReelSound.muted.value = true;
  ReelVideoStore.debugFetch = (url) async {
    fakeReelFetched.add(url);
    if (fakeReelMissing.contains(_idOf(url))) throw StateError('영상 404');
    return File('fake-${_idOf(url)}.mp4');
  };
  ReelPlayback.debugPlayer = (file) {
    final id = int.parse(RegExp(r'fake-(\d+)\.mp4').firstMatch(file.path)!.group(1)!);
    return fakeReelPlayers[id] = FakeReelPlayer(file, failInit: fakeReelFailInit);
  };
}

void uninstallFakeReelVideo() {
  ReelVideoStore.debugFetch = null;
  ReelPlayback.debugPlayer = null;
  ReelSound.muted.value = true;
}
