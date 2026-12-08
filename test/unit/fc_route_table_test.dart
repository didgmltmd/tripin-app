// 라우트 표(명세 §5.2): 상태 프리셋 이동 주소(9종 × 로그인 두 값)가 전부 GoRouter 라우트 표에 있음(§6.1 StatusPreset),
// kWebToAppPath의 앱 경로도 모두 표에 있음, buildRouter의 실제 경로 = kRoutePatterns(+ 디버그 갤러리).
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/app/router.dart';
import 'package:tripin/copy/status_copy.dart';

bool _inTable(String location) {
  final path = Uri.parse(location).path;
  for (final p in kRoutePatterns) {
    final re = RegExp('^${p.replaceAll(RegExp(r':\w+'), r'[^/]+')}\$');
    if (re.hasMatch(path)) return true;
  }
  return false;
}

List<String> _paths(List<RouteBase> routes, [String parent = '']) {
  final out = <String>[];
  for (final r in routes) {
    if (r is GoRoute) {
      final full = r.path.startsWith('/') ? r.path : (parent == '/' ? '/${r.path}' : '$parent/${r.path}');
      out.add(full);
      out.addAll(_paths(r.routes, full));
    } else if (r is ShellRouteBase) {
      out.addAll(_paths(r.routes, parent));
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('상태 프리셋 9종 × 로그인 두 값의 이동 주소가 라우트 표에 있음(웹 /app은 /places로)', () {
    for (final k in StatusKind.values) {
      for (final loggedIn in [true, false]) {
        final to = statusCopy(k, loggedIn: loggedIn).to;
        if (to == null) continue;
        expect(_inTable(to), isTrue, reason: '$k(loggedIn: $loggedIn) → $to');
        expect(to, isNot('/app'));
      }
    }
    for (final v in kWebToAppPath.values) {
      expect(_inTable(v), isTrue, reason: v);
    }
  });

  test('딥링크 대응 경로가 모두 라우트 표에 있음', () {
    for (final u in ['tripin://join?t=X', 'tripin://link?t=X', 'tripin://trips/5', 'tripin://trips', 'tripin://app', 'tripin://places', 'tripin://map', 'tripin://connect', 'tripin://x']) {
      expect(_inTable(deepLinkLocation(Uri.parse(u))), isTrue, reason: u);
    }
  });

  test('buildRouter의 경로 = kRoutePatterns(+ 디버그 갤러리)', () {
    final router = buildRouter();
    addTearDown(router.dispose);
    final got = _paths(router.configuration.routes).toSet();
    final want = {...kRoutePatterns, if (kDebugMode) '/dev/gallery'};
    expect(got, want);
  });
}
