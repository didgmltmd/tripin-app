// 딥링크 대응표(명세 §5.6).
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/app/deep_links.dart';
import 'package:tripin/copy/login_copy.dart';

void main() {
  test('대응표 그대로', () {
    const table = {
      'tripin://join?t=X': '/join?t=X',
      'tripin://link?t=X': '/link?t=X',
      'tripin://trips/5': '/trips/5',
      'tripin://trips': '/trips',
      'tripin://trips/': '/trips',
      'tripin://app': '/places?view=list',
      'tripin://places': '/places?view=list',
      'tripin://map': '/places?view=map',
      'tripin://connect': '/connect',
      'tripin://nope': '/status/unknownRoute',
      'tripin://trips/abc': '/status/unknownRoute',
      'tripin://trips/0': '/status/unknownRoute',
      'tripin://trips/5/plan': '/status/unknownRoute',
      'tripin://': '/status/unknownRoute',
      'https://example.com/join?t=X': '/status/unknownRoute',
    };
    for (final e in table.entries) {
      expect(deepLinkLocation(Uri.parse(e.key)), e.value, reason: e.key);
    }
  });

  test('토큰은 쿼리 글자로 다시 인코딩', () {
    expect(deepLinkLocation(Uri.parse('tripin://join?t=a%2Fb%20c')), '/join?t=a%2Fb+c');
    expect(Uri.parse(deepLinkLocation(Uri.parse('tripin://link?t=a%2Fb%20c'))).queryParameters['t'], 'a/b c');
    expect(deepLinkLocation(Uri.parse('tripin://join')), '/join?t=');
  });

  test('로그아웃 + 로그인이 필요한 딥링크와 이유', () {
    expect(deepLinkNeedsLogin('/trips/5'), isTrue);
    expect(deepLinkNeedsLogin('/trips'), isTrue);
    expect(deepLinkNeedsLogin('/places?view=map'), isTrue);
    expect(deepLinkNeedsLogin('/connect'), isTrue);
    expect(deepLinkNeedsLogin('/join?t=X'), isFalse);
    expect(deepLinkNeedsLogin('/link?t=X'), isFalse);
    expect(deepLinkNeedsLogin('/status/unknownRoute'), isFalse);
    expect(deepLinkLoginReason('/trips/5'), LoginReason.viewTrip);
    expect(deepLinkLoginReason('/connect'), LoginReason.connect);
    expect(deepLinkLoginReason('/places?view=list'), LoginReason.view);
    expect(deepLinkLoginReason('/trips'), LoginReason.view);
  });
}
