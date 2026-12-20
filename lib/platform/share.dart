// 공유·복사(명세 §1.5·§2.3 `platform/share.dart`).
// - shareText: iOS 공유 시트(share_plus). 못 쓰면 null → 부른 쪽이 복사로 대신한다(R5 초대: '초대 링크를 복사했어요').
// - copyText: 클립보드. 막히면 false(F4는 코드 칸을 고를 수 있게 바꾼다).
// - pasteText: 클립보드 읽기(예약 확인 글 붙여넣기). 비었거나 막히면 null.
// - shareFile: 파일 하나(여행 기록 영상 mp4)를 공유 시트로 — '동영상 저장'으로 사진 앱에 넣거나 인스타·카톡으로 보낸다.
// I 통합: R5(W3)·F4(W1)가 share_plus·Clipboard를 직접 부르던 것을 여기로 모았다.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

export 'package:share_plus/share_plus.dart' show ShareResultStatus;

/// 공유 길(시험이 바꿔 끼움)
typedef TextSharer = Future<ShareResultStatus?> Function({required String text, required String subject, Rect? origin});

Future<ShareResultStatus?> _systemShare({required String text, required String subject, Rect? origin}) async {
  try {
    final r = await SharePlus.instance.share(ShareParams(text: text, subject: subject, sharePositionOrigin: origin));
    return r.status;
  } on Object {
    return null; // 공유 시트를 못 씀(플러그인 없음 등) → 부른 쪽이 복사로
  }
}

/// 시험용으로 바꿀 수 있는 공유 길
@visibleForTesting
TextSharer debugTextSharer = _systemShare;

/// 공유 시트를 연다. 결과 상태(못 열면 null).
Future<ShareResultStatus?> shareText({required String text, required String subject, Rect? origin}) =>
    debugTextSharer(text: text, subject: subject, origin: origin);

/// 클립보드에 넣는다. 막히면 false.
Future<bool> copyText(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } on Object {
    return false;
  }
}

/// 클립보드의 글자를 읽는다(예약 확인 글 붙여넣기). 비었거나 막히면 null.
/// iOS는 앱이 클립보드를 읽을 때 '붙여넣기 허용'을 한 번 묻는다 — 사용자가 [붙여넣기]를 누른 때에만 부른다.
Future<String?> pasteText() async {
  final fake = debugPasteText;
  if (fake != null) return fake();
  try {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text;
    return t == null || t.trim().isEmpty ? null : t;
  } on Object {
    return null;
  }
}

/// 시험용으로 바꿀 수 있는 클립보드 읽기
@visibleForTesting
Future<String?> Function()? debugPasteText;

/// 파일 공유 길(시험이 바꿔 끼움)
typedef FileSharer = Future<ShareResultStatus?> Function({required String path, required String mimeType, required String subject, Rect? origin});

Future<ShareResultStatus?> _systemShareFile({required String path, required String mimeType, required String subject, Rect? origin}) async {
  try {
    final r = await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: mimeType)], subject: subject, sharePositionOrigin: origin));
    return r.status;
  } on Object {
    return null;
  }
}

/// 시험용으로 바꿀 수 있는 파일 공유 길
@visibleForTesting
FileSharer debugFileSharer = _systemShareFile;

/// 파일 하나를 공유 시트로 연다. 결과 상태(못 열면 null).
Future<ShareResultStatus?> shareFile({required String path, required String mimeType, required String subject, Rect? origin}) =>
    debugFileSharer(path: path, mimeType: mimeType, subject: subject, origin: origin);
