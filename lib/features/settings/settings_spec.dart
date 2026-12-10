// 설정 화면 항목 표(로드맵 2026-12-08 1단계 '설정 9묶음'). 묶음·순서·문구·동작을 여기 데이터로 두고, 화면(settings_screen.dart)은 그대로 그린다.
// 줄을 더하거나 빼거나 '준비 중'을 실제 기능으로 바꿀 때는 이 표만 고친다(화면마다 땜질하지 않음).
//
// | 묶음        | 줄                                                                   | 서버 API가 필요해 준비 중인 것        |
// | (프로필)    | 머리(닉네임·가입 수단) · 인스타 도장 줄(연결) · 인스타 연결 해제     | (해제는 봇 DM 안내 — 앱 API 없음)     |
// |             | + 닉네임 계정이면 계정 잃음 경고(안내 글 — 준비 중 숨김과 상관없이 늘) |                                       |
// | 로그인 수단 | Apple·Google: 붙어 있으면 '연결됨', 아니면 [연결하기](SDK 로그인 →   |                                       |
// |             |   지금 계정에 붙임 — social_link_row.dart) · 카카오: '연결됨' 또는 준비 중 | 카카오 앱 키(네이티브 SDK)            |
// | 알림        | 알림 설정                                                            | 푸시·알림 설정 API                    |
// | 화면        | 다크 모드 · 동작 줄이기(iPhone 설정을 따르는 값 줄 — 누름 없음)      |                                       |
// | 내 데이터   | 사용 기록 보내기(기기 설정값, 기본 켬) · 내 데이터 내보내기          | 내보내기 API                          |
// | 도움·의견   | 인스타 DM으로 문의하기(@tripin.kr) · 버전                            |                                       |
// | 약관·정보   | 개인정보처리방침 · 오픈소스 라이선스 · 지도 데이터 © OpenStreetMap   |                                       |
// | (계정)      | 로그아웃 · 계정 삭제                                                 | 계정 삭제(백엔드 #4 — account_delete) |
// | 개발        | 그래픽 확인(디버그 빌드만) · 진단(시험 빌드만 — Env.diagnostics)     |                                       |
//
// 보임 규칙: 준비 중 줄은 soonShown(id)로 스스로 숨고, 묶음 안 줄이 모두 숨으면 묶음(소제목·안내 글)까지 빠진다(SettingsSection.shownItems).
// 그래서 안내 글(note)은 그 묶음 줄을 풀어 쓰는 글만 둔다. 줄과 상관없이 늘 보여야 하는 안내(닉네임 계정 잃음 경고)는
// 늘 그려지는 묶음(프로필)에 둔다 — 준비 중 줄만 있는 묶음에 두면 스토어 빌드(TRIPIN_SHOW_SOON=false)에서 함께 사라진다.
import 'package:flutter/foundation.dart';

import '../../copy/copy.dart' show kOsmAttribution;
import '../../copy/diag_copy.dart' show kDiagLabel;
import '../../copy/soon.dart';
import '../../data/session_controller.dart' show SessionState;
import '../../ui/icons/tripin_icon.dart';
import '../auth/sign_out.dart' show hasSocialMethod;
import '../auth/social_login.dart' show SocialProvider, socialAvailable;
import '../../util/diag_log.dart';
import 'device_settings.dart';
import 'diagnostics_sheet.dart';
import 'settings_actions.dart';
import 'settings_copy.dart';
import 'settings_rows.dart' show SettingsTrailing;

/// 줄이 보이는지·값 글자를 정할 때 보는 지금 상태
@immutable
class SettingsEnv {
  const SettingsEnv({required this.session, this.dark = false, this.reduceMotion = false});
  final SessionState session;

  /// 앱이 지금 다크로 그려지는지
  final bool dark;

  /// 기기 '동작 줄이기'가 켜져 있는지
  final bool reduceMotion;
}

/// 묶음 이름표
enum SettingsSectionId { profile, login, notify, display, data, help, about, account, dev }

/// 묶음 하나: 소제목(없으면 이름 없는 카드) · 줄 · 카드 아래 안내 글
@immutable
class SettingsSection {
  const SettingsSection(this.id, {this.title, required this.items, this.note});

  final SettingsSectionId id;
  final String? title;
  final List<SettingsItem> items;

  /// 카드 아래 안내 글(지금 상태에 따라 없을 수 있음). 줄이 모두 숨으면 묶음째 빠지므로 이 묶음 줄을 풀어 쓰는 글만 둔다.
  final String? Function(SettingsEnv env)? note;

  /// 지금 그리는 줄(숨은 준비 중 줄·조건이 안 맞는 줄을 뺌). 비면 묶음째 그리지 않는다.
  List<SettingsItem> shownItems(SettingsEnv env) => [for (final i in items) if (i.shownIn(env)) i];
}

/// 줄 종류
@immutable
sealed class SettingsItem {
  const SettingsItem();

  /// 지금 그리는지
  bool shownIn(SettingsEnv env) => true;
}

/// 프로필 머리(아바타·닉네임·가입 수단)
class SettingsProfileItem extends SettingsItem {
  const SettingsProfileItem();
}

/// 인스타 연결 도장 줄(연결된 계정 도장 + 연결 칸)
class SettingsStampsItem extends SettingsItem {
  const SettingsStampsItem();
}

/// 준비 중 줄(SoonRow). 숨김 빌드에서는 줄째 빠진다.
class SettingsSoonItem extends SettingsItem {
  const SettingsSoonItem(this.id);
  final SoonId id;

  @override
  bool shownIn(SettingsEnv env) => soonShown(id);
}

/// 앱에서 붙일 수 있는 로그인(Apple·Google): 붙어 있으면 '연결됨', 아니면 [연결하기] — 준비 중 숨김과 상관없이 늘 보임
class SettingsSocialItem extends SettingsItem {
  const SettingsSocialItem(this.provider);
  final SocialProvider provider;

  bool connected(SettingsEnv env) => env.session.methods.contains(provider.wire);

  /// 붙어 있으면 늘, 아니면 서버가 그 로그인을 켜 두었을 때만(503을 보지 않게)
  @override
  bool shownIn(SettingsEnv env) => connected(env) || socialAvailable(env.session, provider);
}

/// 로그인 수단 한 공급자(앱에서 아직 못 붙이는 것 — 카카오): 그 수단으로 가입했으면 '연결됨' 값 줄, 아니면 연결 준비 중 줄(soon)
class SettingsProviderItem extends SettingsItem {
  const SettingsProviderItem(this.provider, this.soon);

  /// 'kakao'
  final String provider;
  final SoonId soon;

  bool connected(SettingsEnv env) => env.session.methods.contains(provider);

  @override
  bool shownIn(SettingsEnv env) => connected(env) || soonShown(soon);
}

/// iPhone 설정을 따르는 값 줄(앱 안에서 바꾸지 않음 — 누름 없음). 값 글자는 '켜짐 · iPhone 설정'처럼 지금 값과 정하는 곳을 함께
/// 보여, 바로 아래 묶음의 진짜 스위치와 헷갈리지 않는다(settings_copy.dart systemValue·systemSemantics).
class SettingsSystemItem extends SettingsItem {
  const SettingsSystemItem(this.icon, this.label, this.on);
  final String icon;
  final String label;

  /// 지금 기기 설정이 켜져 있는지
  final bool Function(SettingsEnv env) on;
}

/// 앱 버전 줄(값은 처음 한 번 읽음)
class SettingsVersionItem extends SettingsItem {
  const SettingsVersionItem(this.icon, this.label);
  final String icon;
  final String label;
}

/// 켬/끔 줄(이 기기 설정값)
class SettingsToggleItem extends SettingsItem {
  const SettingsToggleItem(this.icon, this.label, this.toggle);
  final String icon;
  final String label;
  final DeviceToggle toggle;
}

/// 누르면 동작하는 줄(꺾쇠·바깥 링크·위험)
class SettingsActionItem extends SettingsItem {
  const SettingsActionItem(
    this.icon,
    this.label,
    this.run, {
    this.trailing = SettingsTrailing.chevron,
    this.value,
    this.danger = false,
    this.when,
  });

  final String icon;
  final String label;
  final SettingsRun run;
  final SettingsTrailing trailing;

  /// 오른쪽 값 글자
  final String Function(SettingsEnv env)? value;
  final bool danger;

  /// 이 조건일 때만 그림(없으면 늘)
  final bool Function(SettingsEnv env)? when;

  @override
  bool shownIn(SettingsEnv env) => when?.call(env) ?? true;
}

// ---------- 조건·값 ----------

bool _hasLinks(SettingsEnv e) => e.session.links.isNotEmpty;
bool _debugOnly(SettingsEnv e) => kDebugMode;
bool _diagOnly(SettingsEnv e) => DiagLog.enabled;
String? _nickAccountNote(SettingsEnv e) => hasSocialMethod(e.session.methods) ? null : kNickAccountNote;
String? _displayNote(SettingsEnv e) => kDisplayNote;
String? _dataNote(SettingsEnv e) => kUsageReportNote;
bool _dark(SettingsEnv e) => e.dark;
bool _reduceMotion(SettingsEnv e) => e.reduceMotion;
String _supportValue(SettingsEnv e) => '@$kTripinInstagram';
String _mapDataValue(SettingsEnv e) => kOsmAttribution;

/// 설정 화면 전체(위에서 아래 순서 그대로)
const List<SettingsSection> kSettingsSpec = [
  SettingsSection(
    SettingsSectionId.profile,
    items: [
      SettingsProfileItem(),
      SettingsStampsItem(),
      SettingsActionItem(TI.close, kUnlinkInsta, unlinkInstagram, trailing: SettingsTrailing.none, when: _hasLinks),
    ],
    // 계정 잃음 경고: 로그인 수단 줄이 모두 준비 중이라 숨는 빌드에서도 남아야 해서 늘 그려지는 이 묶음에 둔다
    note: _nickAccountNote,
  ),
  SettingsSection(
    SettingsSectionId.login,
    title: kSectionLogin,
    items: [
      SettingsSocialItem(SocialProvider.apple),
      SettingsSocialItem(SocialProvider.google),
      SettingsProviderItem('kakao', SoonId.kakaoLink),
    ],
  ),
  SettingsSection(
    SettingsSectionId.notify,
    title: kSectionNotify,
    items: [SettingsSoonItem(SoonId.notifications)],
  ),
  SettingsSection(
    SettingsSectionId.display,
    title: kSectionDisplay,
    items: [
      // 다크 모드 아이콘: 아이콘 세트(웹 icons.tsx 덤프)에 달·해가 없어 지금은 image — 세트에 더하면 바꾼다(주인 확인 대기)
      SettingsSystemItem(TI.image, kDarkMode, _dark),
      SettingsSystemItem(TI.pace, kReduceMotion, _reduceMotion),
    ],
    note: _displayNote,
  ),
  SettingsSection(
    SettingsSectionId.data,
    title: kSectionData,
    items: [
      SettingsToggleItem(TI.send, kUsageReport, DeviceToggle.usageReport),
      SettingsSoonItem(SoonId.dataExport),
    ],
    note: _dataNote,
  ),
  SettingsSection(
    SettingsSectionId.help,
    title: kSectionHelp,
    items: [
      SettingsActionItem(TI.message, kSupportDm, openSupportDm, trailing: SettingsTrailing.external, value: _supportValue),
      SettingsVersionItem(TI.info, kVersionLabel),
    ],
  ),
  SettingsSection(
    SettingsSectionId.about,
    title: kSectionAbout,
    items: [
      SettingsActionItem(TI.lock, kPrivacyLabel, openPrivacyPolicy, trailing: SettingsTrailing.external),
      SettingsActionItem(TI.listChecks, kLicensesLabel, openLicenses),
      SettingsActionItem(TI.map, kMapData, openOsmCopyright, trailing: SettingsTrailing.external, value: _mapDataValue),
    ],
  ),
  SettingsSection(
    SettingsSectionId.account,
    items: [
      SettingsActionItem(TI.logout, kSettingsSignOut, signOutFromSettings, trailing: SettingsTrailing.none),
      // 백엔드 #4(계정 삭제 API) 전까지 준비 중. 생기면 이 줄을
      // SettingsActionItem(TI.trash, kDeleteConfirm, <confirmAccountDelete를 부르는 동작>, danger: true, trailing: SettingsTrailing.none)로 바꾼다.
      SettingsSoonItem(SoonId.accountDelete),
    ],
  ),
  SettingsSection(
    SettingsSectionId.dev,
    title: kSectionDev,
    items: [
      SettingsActionItem(TI.image, kGalleryLabel, openGallery, when: _debugOnly),
      // 시험 빌드(TestFlight) 진단: 폴링 회차·키보드·라우트 기록을 보고 복사(features/settings/diagnostics_sheet.dart)
      SettingsActionItem(TI.info, kDiagLabel, openDiagnostics, when: _diagOnly),
    ],
  ),
];
