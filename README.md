# Tripin 앱 (Flutter)

트리핀 웹(React)과 기능이 같은 네이티브 앱입니다. 릴스가 주인공이고, 휴대폰 앱 문법(떠 있는 알약 탭, 떠 있는 시트, 가장자리 뒤로 가기, 햅틱)과 모션그래픽(보딩 티켓·도장·비행·지도 핀)으로 만들었습니다. 화면 문구는 웹과 글자 단위로 같습니다.

- 대상: iOS(아이폰 전용) 우선, 안드로이드는 컴파일 확인용
- 묶음: Flutter stable(puro) · riverpod 2 · go_router 17 · flutter_map(종이 지도 타일) · share_plus · url_launcher · webview_flutter

## 실행·시험 명령

모든 `flutter`·`dart` 명령은 **PowerShell**에서 부릅니다(Git Bash에서는 실패). 도구 호출마다 변수가 사라지므로 첫 줄의 대입부터 함께 붙여 씁니다.

```powershell
$f = "C:\Users\PC-1\.puro\envs\stable\flutter\bin\flutter.bat"; Set-Location D:\orca\tripin-app
& $f pub get
& $f analyze                          # 기대: No issues found!
& $f test test/unit test/widget       # 단위·위젯 시험(백엔드 없이)
& $f test test/golden                 # 골든 비교(Windows 렌더 기준)
& $f test test/golden --update-goldens   # 처음이거나 의도한 변경일 때만
& $f build apk --debug                # 안드로이드 컴파일 확인
```

- 골든 PNG: `test/golden/goldens/`. 실패 그림은 `test/golden/failures/`(gitignore)
- 앱 전체 골든: `test/golden/app_screens_golden_test.dart`(`app_*`, 390×844, 라이트 전부와 다크 3장)
- 시험 이름 접두사: `f*_`는 토대, `w1_`~`w4_`는 화면 작업자, `app_`는 통합(이음새·앱 전체 골든)

## 구조

```
lib/
  main.dart            앱 시작(세션·캐시·딥링크 준비 → App)
  app/                 셸(알약 탭)·라우터(go_router)·진입 분기·딥링크·RouteWatch·Hero 태그
  config/              주소·빌드 상수(TRIPIN_API_ORIGIN 등)
  copy/                문구(웹과 같음)·준비 중 목록·상태 프리셋
  data/                API 클라이언트·모델·캐시·폴링·세션·쓰기 동작(actions)·오프라인
  platform/            햅틱·바깥 앱 열기(launcher)·공유와 복사(share)·카카오톡 공유(kakao)·다시 만날 시각 기기 알림(meet_alarm)
  ui/                  토큰·테마·공용 위젯·시트·라우트 전환·그래픽(티켓·도장·도시 그림)·지도·릴스 카드
  features/
    entry/             S1 시작·O1 온보딩
    auth/              A2 로그인·A3 닉네임·A4 로그아웃·requireLogin
    settings/          설정 전체 화면(장소·여행 탭 머리 줄 아바타 → /settings, 옛 A1 계정 시트를 대신함)
    places/ place/     T1 장소 목록·T2 지도·P6 장소 더하기 / V2 장소 면·M1·P3·P4·P5
    viewer/            V1 몰입 보기(저장·notPlace·readonly 맥락, 릴스 영상 자동 재생, 재생 원·플레이어 시트)
    trips/ trip_new/   T3 여행 목록 / F1 새 여행 4단계
    route/             공유 동선 보기(/routes/:slug — tripin://r/<slug>)·내 여행에 가져오기·신고
    save_share/        공유 시트로 저장(/save?url= — tripin://save, iOS 공유 확장·안드로이드 공유 받기가 연다)
    trip/              T4 여행 상세 틀·R4~R6 / tabs(T4a·T4b·T4c)·V1 여행 맥락·R2·R3·R7~R9
                       facts/(항공편·숙소 시트, 예약 확인 글 붙여넣기) · tabs/suggest_rail(내 저장에서 고른 곳)
                       more/(여행 정보 수정 · 내 여행 취향 · 함께 가는 사람 조건 · 경비 정산 · 묵을 동네 찾기 · 따로 다니는 시간 · 동선 공유 · 다녀온 곳 체크 · 여행 기록 영상 · 카카오톡 보내기 줄)
                       today/(여행 중 모드 — 일정 탭 '오늘' 카드)
    join/ link/ connect/ done/ status/   F2 초대장·F3 릴스 옮기기·F4 인스타 연결·D1~D4 완료·X 상태 화면
  dev/                 그래픽 갤러리(디버그 빌드만, /dev/gallery)
test/
  unit/ widget/ golden/ live/ support/ fixtures/
tool/                  고정 자료 받기(GET만)·격리 백엔드 스크립트·아이콘 그리기
```

## 격리 백엔드(쓰기 확인은 여기서만)

공용 시연 백엔드(3100)에는 **GET만** 보냅니다. 쓰기(가입·여행 만들기·투표·옮기기 등)는 시험마다 새로 복사한 사본에서만 확인합니다. 운영 주소에는 요청하지 않습니다.

```bash
# Bash에서 백그라운드로(매번 새 사본: .dev/backend-3200)
bash tool/live_backend.sh 3200
```

```powershell
$f = "C:\Users\PC-1\.puro\envs\stable\flutter\bin\flutter.bat"; Set-Location D:\orca\tripin-app
& $f test test/live --dart-define=TRIPIN_LIVE=1 --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3200
```

- 사본 DB에서만 링크 토큰 만료를 지금 + 30분으로 미룹니다. 원본·백엔드 폴더에는 쓰지 않습니다.
- 링크 토큰은 한 번만 옮길 수 있습니다. 그래서 옮기기를 시험하는 파일(`live_flow_test`, `w1_flows_live_test`)은 **파일마다 새 사본**을 띄워 돌립니다.
- 끝나면 3200을 쓰는 PID만 끕니다(3100·3000·5173은 건드리지 않음).
- `TRIPIN_LIVE`가 없으면 live 시험은 모두 건너뜁니다. 주소가 3100이거나 로컬이 아니면 시작 전에 실패합니다.

## iOS

이 PC(Windows)에서는 iOS를 빌드하거나 실행할 수 없습니다.

- `.github/workflows/app-ios.yml`(서명 없이 빌드 확인)과 `app-ios-testflight.yml`은 **파일만 있습니다**. 맥 러너는 분 단위 비용이 10배라서 주인이 승인(O10)한 뒤에만 손으로 실행합니다.
- 햅틱 손맛, 120Hz, 릴스 영상 재생(video_player), 웹뷰 재생, 키체인, 유니버설 링크는 TestFlight 실기기에서만 확인할 수 있습니다.
- 항공편·숙소(2026-12-20): 여행 메뉴·여행 정보·일정 머리 줄에서 '항공편·숙소' 시트를 엽니다. 예약 확인 글은 클립보드에서 읽어 서버(`POST /api/trips/:id/bookings/parse`)가 찾은 값을 고르게 합니다. 날짜·시각 바퀴(iOS 기본 바퀴)와 클립보드 '붙여넣기 허용' 물음, 실제 서버의 읽기 결과는 실기기에서만 확인할 수 있습니다.
- 여행을 더 채우는 시트(2026-12-20): 여행 정보 시트에서 여행 정보 수정(방장)·내 여행 취향·함께 가는 사람 조건·묵을 동네 찾기를, 여행 메뉴에서 경비 정산을 엽니다. 일정 탭은 여행 날짜의 일본 공휴일·혼잡 시기(한국 연휴는 가는 날·오는 날)를 한 줄로 보여 줍니다. 모두 서버에 이미 있던 API(`PATCH /api/trips/:id`, `/prefs/me`, `/conditions`, `/expenses`, `/settlement`, `/budget`, `/stay-areas`, `/api/calendar`)를 씁니다.
- 함께 다니는 여행(2026-12-20): 따로 다니는 시간(묶음별 일정·다시 만날 곳), 동선 공유(링크·공개는 멤버 동의)와 공유 동선 가져오기, 일정 탭의 '다른 여행자의 동선', 방장 결정(꼭 넣기·일정에서 빼기), 다녀온 곳 체크, 일정에 맞춰 준비물 채우기. 공유 동선 신고·숨기기가 있다(앱스토어 UGC 규칙). 본문 없는 204 응답은 성공으로 읽는다.
- 여행 중·여행 뒤(2026-12-20): 여행 날짜 안이면 일정 탭 맨 위 '오늘' 카드가 다음 정류장·길찾기·[다녀왔어요]·다시 만날 시각 알림(15분 전, 이 기기의 로컬 알림 — flutter_local_notifications)을 보여 줍니다. 여행 메뉴(그리고 여행이 끝난 뒤 일정 탭)의 '여행 기록 영상'은 서버(`POST /api/trips/:id/recap`)가 다녀온 곳의 릴스 영상을 3초씩 이어 붙인 세로 mp4를 만들고, 앱은 그것을 재생하고 공유 시트로 내보냅니다(소리 없음). 알림 권한 물음·실제 알림·영상 저장은 실기기에서만 확인할 수 있습니다.
- 공유 시트로 저장(2026-12-20): `ios/ShareExtension`(번들 `kr.tripin.app.share`)이 인스타 → 공유 → 트리핀에서 받은 주소를 `tripin://save?url=`로 넘기고, 앱의 `/save` 화면이 `POST /api/saves`로 저장합니다(DM 없이). 안드로이드는 `MainActivity`가 글 공유(ACTION_SEND)를 같은 딥링크로 바꿉니다. 확장은 App Group 없이 응답자 사슬로 앱을 엽니다. TestFlight 워크플로가 확장에도 팀을 붙입니다.
- 카카오톡 공유(2026-12-20): `--dart-define=TRIPIN_KAKAO_KEY`(CI 변수 `KAKAO_NATIVE_APP_KEY`)가 있는 빌드만 함께하는 사람 시트·동선 공유 시트에 '카카오톡으로 보내기'가 생깁니다. 없으면 예전처럼 '준비 중' 줄입니다. 카카오 디벨로퍼스에 앱(iOS 번들 `kr.tripin.app`)과 공유 링크 도메인(서버 주소)을 등록해야 합니다.
- 로그인(2026-12-10): Apple·Google 앱 SDK 토큰을 `POST /api/auth/:provider/native`로 보냅니다(`lib/platform/native_auth.dart`). Google iOS 클라이언트 ID는 `Info.plist` `GIDClientID`·URL 스킴과 `Env.googleIosClientId`가 같아야 하고, Apple은 `Runner.entitlements`(Sign in with Apple)가 필요합니다. 서버에 설정이 없는 공급자는 503 문구를 토스트로 보여 줍니다. 실제 SDK 로그인은 실기기에서만 확인할 수 있습니다.
- 시험 빌드 진단: TestFlight(`TRIPIN_FLAVOR=beta`) 빌드는 설정 > 개발 > **진단**이 보입니다. 폴링 회차(키마다 마지막 회차·건너뛴 이유·받은 건수·마지막 오류)와 키보드·포커스·라우트 기록을 보여 주고 [복사]로 붙여 보냅니다. `--dart-define=TRIPIN_DIAG=true|false`로 켜고 끕니다(스토어 빌드는 끔).

## 주인 확인 항목(O1~O20) 요약

작업은 아래 '임시 결정'으로 먼저 진행했습니다. 확정되면 바꿉니다.

| # | 판단 | 임시 결정 |
|---|---|---|
| O1 | 번들 ID·앱 이름 | `kr.tripin.app`(`com.tripin.app`은 남이 선점, 2026-12-08 등록), 홈 화면 '트리핀', App Store Connect 앱 '트리핀'(Apple ID 6844483910, 'Tripin'은 선점) |
| O2 | 앱 저장소 위치 | 로컬만, 원격은 결정 뒤 |
| O3 | 행동 버튼 색 | 주홍 원 + 흰 `+`(만들기 = 브랜드 순간) |
| O4 | 빈 상태에서 같은 곳으로 가는 버튼 둘 | 둘 다 둠(알약 폭 고정 우선) |
| O5 | 두 번 누름 = 담기 시작 | 그대로 |
| O6 | 지도 타일 제공처 | 개발·TestFlight는 OSM 공용 타일 + 캐시, 출시 전 결정 |
| O7 | 길찾기에 애플 지도 | 웹과 같은 Google 지도만 |
| O8 | 아이폰 전용 | 아이폰 전용 |
| O9 | 공개 백엔드 주소·443 도메인 | 시험 빌드는 시연 백엔드만 |
| O10 | 맥 러너 CI | 승인 전 실행 안 함 |
| O11 | Windows 개발자 모드 | 켜기 전에는 데스크톱 통합 시험 대신 live 시험 |
| O12 | 온보딩 2·3장, '투표 완료' 도장 문구 | 그대로 |
| O13 | 웹에 '앱에서 열기' | 범위 밖(백엔드·웹 요청) |
| O14 | 계정 삭제 API 없음 | '준비 중' 줄. 이대로는 스토어 제출 불가 |
| O15 | 몰입 보기 바탕을 검정으로 | 그대로 |
| O16 | 상태 화면의 웹 맥락 문구 4곳 | 확정 전까지 웹 문구 그대로 |
| O17 | '준비 중' 줄과 심사 지침 2.1 | 보임(`TRIPIN_SHOW_SOON` 기본 true), 제출 전 결정 |
| O18 | 시트 모양 | 떠 있는 한 장(플레이어 시트만 화면 끝) |
| O19 | 목록/지도 전환을 엄지 자리에도 | 위 Segmented 하나만 |
| O20 | 1.5초 넘는 쓰기 안내 줄 | 넣지 않음(버튼 기다림 모양만) |

## 백엔드 요청 요약(`tripin-backend` 이슈로 — 이번에 고치지 않음)

| # | 요청 | 급함 |
|---|---|---|
| 1 | 앱 소셜 로그인 콜백(1회용 코드 → `POST /api/auth/app/exchange`), 먼저 `safeNext` 열린 리디렉트 수정 | 소셜을 켤 때 |
| 2 | Sign in with Apple(제3자 로그인을 넣으면 필요) | 1과 함께 |
| 3 | 계정 삭제 `DELETE /api/account` | **스토어 제출 전 필수** |
| 4 | 유니버설 링크·앱 링크(443 도메인의 AASA·assetlinks) | 링크로 앱 열기 |
| 5 | 웹에 '앱에서 열기'(`tripin://join`·`tripin://link`) | 4와 함께 |
| 6 | 앱 버전 정책 `GET /api/app/policy` | 첫 출시 전 |
| 7 | 공개 백엔드 주소(https, 시험·운영 분리) | TestFlight 외부 시험·심사 전 |
| 8 | 프레임 작은 크기 `/frames/:i?w=360` | 선택(성능) |
| 9 | 푸시 알림 | 나중 |
| 10 | 기존: `GET /trips`에 `isOwner`·멤버 이름, 여행 수정·나가기·삭제, 저장 삭제, 이름을 고치면 좌표를 잃는 문제 | 기존 |
