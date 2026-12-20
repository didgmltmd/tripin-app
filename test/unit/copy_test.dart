// 문구 동등(명세 §10.2): 웹 덤프 copy.json의 상태 프리셋·SOON·로그인 문구·할 일·API 문구가 Dart 표와 글자 단위로 같음.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/copy/copy.dart';
import 'package:tripin/copy/login_copy.dart';
import 'package:tripin/copy/soon.dart';
import 'package:tripin/copy/status_copy.dart';
import 'package:tripin/util/todo.dart';

void main() {
  final web = jsonDecode(File('test/fixtures/web/copy.json').readAsStringSync()) as Map<String, Object?>;
  Map<String, Object?> m(Object? v) => (v! as Map).cast<String, Object?>();

  test('상태 프리셋 9종 × 로그인 두 값', () {
    final st = m(web['status']);
    expect(st.keys.toSet(), StatusKind.values.map((k) => k.name).toSet());
    for (final k in StatusKind.values) {
      for (final loggedIn in [true, false]) {
        final w = m(m(st[k.name])[loggedIn ? 'loggedIn' : 'loggedOut']);
        final d = statusCopy(k, loggedIn: loggedIn);
        final why = '${k.name} loggedIn=$loggedIn';
        expect(d.icon, w['icon'], reason: why);
        expect(d.scene, w['scene'], reason: why);
        expect(d.tone, w['tone'], reason: why);
        expect(d.title, w['title'], reason: why);
        expect(d.sub, w['sub'], reason: why);
        expect(d.note, w['note'], reason: why);
        expect(d.actionLabel, m(w['action'])['label'], reason: why);
        expect(d.webTo, m(w['action'])['to'], reason: why);
      }
    }
  });

  test('이동 주소는 앱 경로로(웹 /app → /places), 바꾼 경로는 앱 라우트 뿌리 중 하나', () {
    const appRoots = {'/', '/places', '/trips', '/connect'};
    for (final k in StatusKind.values) {
      for (final loggedIn in [true, false]) {
        final to = statusCopy(k, loggedIn: loggedIn).to;
        if (to != null) expect(appRoots, contains(to), reason: '${k.name}: $to');
      }
    }
    expect(statusCopy(StatusKind.linkUsed).to, '/places');
    expect(statusCopy(StatusKind.inviteInvalid, loggedIn: false).to, '/places');
  });

  test('ErrorView inline 문구', () {
    final e = m(web['errorInline']);
    expect(kErrorInlineOfflineTitle, e['offline']);
    expect(kErrorInlineFallbackTitle, e['fallback']);
    expect(kRetryLabel, e['retry']);
  });

  test('준비 중(SOON) 표 + 앱 줄(kAppOnlySoon) + tripMenuSoon', () {
    final soon = m(web['soon']);
    for (final e in soon.entries) {
      // 웹 표에 있었지만 앱에서 실제 기능이 된 줄(google-login — 로그인 시트 [Google로 계속하기])은 목록에서 빠짐
      if (kReleasedSoonWires.contains(e.key)) {
        expect(SoonId.values.where((s) => s.wire == e.key), isEmpty, reason: e.key);
        continue;
      }
      final id = SoonId.values.firstWhere((s) => s.wire == e.key);
      expect(kAppOnlySoon.contains(id), isFalse, reason: e.key);
      expect(kSoon[id]!.label, m(e.value)['label'], reason: e.key);
      expect(kSoon[id]!.icon, m(e.value)['icon'], reason: e.key);
    }
    // 웹 표 + 앱 줄 = 전부, 모든 id에 글자가 있음
    expect(kReleasedSoonWires.every(soon.containsKey), isTrue, reason: '실제 기능이 된 줄은 웹 표에 있던 글자');
    expect(SoonId.values.length, soon.length - kReleasedSoonWires.length + kAppOnlySoon.length);
    expect(kSoon.keys.toSet(), SoonId.values.toSet());
    expect(kSoon[SoonId.kakaoLink]!.label, '카카오 계정 연결');
    expect(kSoon[SoonId.accountDelete]!.label, '계정 삭제');
    expect(kSoon[SoonId.dataExport]!.label, '내 데이터 내보내기');
    expect(kSoonTag, web['soonTag']);
    final tm = m(web['tripMenuSoon']);
    List<String> w(bool? o) => tripMenuSoon(o).map((s) => s.wire).toList();
    // 웹 표에서 앱이 실제 기능으로 바꾼 줄(경비 정산)은 뺀 순서와 같다
    List<String> web0(Object? l) => [for (final x in (l! as List).cast<String>()) if (!kReleasedSoonWires.contains(x)) x];
    expect(w(true), web0(tm['owner']));
    expect(w(false), web0(tm['member']));
    expect(w(null), web0(tm['unknown']));
    expect(kShowSoon, isTrue);
  });

  test('로그인 문구: 이유 8개 × 소셜 있음/없음', () {
    final lg = m(web['login']);
    for (final r in LoginReason.values) {
      final w = m(lg[r.wire]);
      expect(loginTitle(r, noSocial: false), w['title'], reason: r.wire);
      expect(loginTitle(r), w['titleNoSocial'], reason: r.wire);
      expect(loginSub(r, noSocial: false), w['sub'], reason: r.wire);
      expect(loginSub(r), w['subNoSocial'], reason: r.wire);
      expect(newAccountHelp(r, noSocial: false), w['newAccountHelp'], reason: r.wire);
      expect(newAccountHelp(r), w['newAccountHelpNoSocial'], reason: r.wire);
    }
    final c = m(web['loginConsts']);
    expect(kLoginSub, c['LOGIN_SUB']);
    expect(kNewAccountNote, c['NEW_ACCOUNT_NOTE']);
    expect(kNickLabel, c['NICK_LABEL']);
    expect(kNickPlaceholder, c['NICK_PLACEHOLDER']);
    expect(kNickMax, c['NICK_MAX']);
    expect(kNickError, c['NICK_ERROR']);
  });

  test('할 일 이름·탭·완료 문구, API 문구', () {
    final t = m(web['todo']);
    for (final id in TodoId.values) {
      expect(kTodoLabel[id], m(t['labels'])[id.name]);
      expect(kTodoTab[id], m(t['tabs'])[id.name]);
    }
    expect(kTodoDoneText, t['doneText']);
    expect(kOfflineText, m(web['api'])['OFFLINE_TEXT']);
    expect(kServerText, m(web['api'])['SERVER_TEXT']);
  });
}
