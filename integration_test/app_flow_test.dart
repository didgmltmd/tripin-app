// 앱 흐름 통합 시험 틀(명세 §10.9 — F가 틀, I가 통합 단계에서 채움). Windows 데스크톱에서 진짜 앱을 띄워 누르며 간다.
// 이 PC는 개발자 모드(O11)가 꺼져 있어 windows/ 플랫폼이 없다 → 지금은 돌리지 않는다(§10.6 순수 Dart 통합 시험이 대신).
// O11 뒤:
//   flutter create --platforms windows .
//   (격리 백엔드 §10.5를 먼저 띄움)
//   flutter test integration_test/app_flow_test.dart -d windows --dart-define=TRIPIN_API_ORIGIN=http://127.0.0.1:3200 [--dart-define=TRIPIN_TEST_SID=<시연 sid>]
// 흐름(I가 이어 씀): S1 → (가입) → T1 빈 상태 → (시연 sid) T1 격자 → V1 → V2 → P5 담기 → T3 → T4 → 투표 → 준비물 체크 → F1 만들기 → D1 → T4
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tripin/app/shell.dart';
import 'package:tripin/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('S1 → 분기(로그인이면 탭 셸, 아니면 온보딩)', (tester) async {
    await app.main();
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    final shell = find.byType(PillTabBar).evaluate().isNotEmpty;
    final onboarding = find.text('시작하기').evaluate().isNotEmpty;
    expect(shell || onboarding, isTrue);
  });
}
