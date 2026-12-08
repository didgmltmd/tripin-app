// 머리 줄 아바타 진입. 주인 결정(2026-12-08): 아바타 → 설정 전체 화면(features/settings/), 계정 시트(A1)는 없앴다.
// 머리·인스타 도장 줄은 설정 첫 칸 프로필·인스타 카드로, 준비 중 줄·로그아웃·버전은 설정 묶음으로 옮겼다(settings_spec.dart).
// 장소·여행 탭 머리 줄이 아직 이 이름으로 부른다 — 두 화면이 openSettings를 직접 부르게 바꾸면 이 파일을 지운다.
import 'package:flutter/widgets.dart';

import '../settings/settings_screen.dart';

/// 아바타를 누름 → 설정 전체 화면(로그아웃 상태면 아무것도 하지 않음)
Future<void> showAccountSheet(BuildContext context) => openSettings(context);
