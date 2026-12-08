// 릴스 재생 깨짐 고침(로드맵 2절 #4~#6, 2026-12-08) 위젯 시험:
// - 플레이어 상자: 실측 전 같은 높이 뼈대 → 높이 보고 + 미디어 신호 뒤에 걷음 · 실측이 넘치면 폭을 한 번 줄임 · 바닥 버튼은 움직이지 않음
//   · 임베드 불가/10초/채널 침묵 처리 · 디버그 '플레이어 진단'
//   · 높이 환산은 배치 폭(lw) 기준 — 주입 직후 옛 배치(980) 보고는 믿지 않음 · 걷은 뒤에도 높이를 따라감(움직임 줄이기면 바로)
//   · 걷은 뒤 덮개(RouteLoader)를 트리에서 빼 프레임 요청이 멈춤
// - 화면 끝 시트(공용 틀): 아래 안전 영역 34를 본문에서 뺌(모든 시트 높이 규칙) · 작은 화면·글자 1.3배
// - SessionImage 버킷 · Hero 비행 중 사진 받기 횟수(사진 한 장당 버킷 수 이하) · 돌아가는 비행도 몰입 보기 버킷 이상
// - 캡션 원문 세 곳 = 일본어 글꼴(§3.3) · 상태 표시줄 영역(base 안에서만 몰입 보기 밝은 글자)
// - Hero와 플랫폼 뷰: 플레이어(웹뷰)는 Hero 밖·PageRoute 아닌 시트 안에만 있음
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripin/config/env.dart' show frameUrl;
import 'package:tripin/data/models/models.dart';
import 'package:tripin/data/providers.dart';
import 'package:tripin/features/place/open_place_face.dart';
import 'package:tripin/features/viewer/open_viewer.dart';
import 'package:tripin/features/viewer/player_sheet.dart';
import 'package:tripin/features/viewer/viewer_context.dart';
import 'package:tripin/features/viewer/viewer_page.dart' show showCaptionSheet;
import 'package:tripin/ui/graphics/route_loader.dart';
import 'package:tripin/ui/map/paper_tile_provider.dart';
import 'package:tripin/ui/reel/reel_card.dart' show ReelFlight;
import 'package:tripin/ui/reel/session_image.dart';
import 'package:tripin/ui/sheets/app_sheet.dart';
import 'package:tripin/ui/theme/theme.dart';
import 'package:tripin/ui/theme/tripin_text.dart';
import 'package:tripin/ui/widgets/buttons.dart';
import 'package:tripin/ui/widgets/cta_bar.dart';
import 'package:tripin/ui/widgets/toast.dart';

import '../support/app_harness.dart';
import '../support/fake_api.dart';
import '../support/golden.dart';
import '../support/samples.dart';

const _iphone15 = Size(393, 852);
const _iphone15Pad = EdgeInsets.only(top: 59, bottom: 34);

Save get _save => fixtureSaves().first;

/// 버튼 하나로 시트를 여는 최소 앱
Future<BuildContext> _host(
  WidgetTester tester, {
  Size size = kPhone,
  EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  double textScale = 1,
  bool dark = false,
  bool reduceMotion = false,
}) async {
  setPhone(tester, size: size, padding: padding);
  late BuildContext ctx;
  await tester.pumpWidget(goldenApp(Builder(builder: (c) {
    ctx = c;
    return const SizedBox.expand();
  }), textScale: textScale, dark: dark, reduceMotion: reduceMotion));
  return ctx;
}

Future<void> _openPlayer(WidgetTester tester, BuildContext ctx, [Save? save]) async {
  unawaited(showPlayerSheet(ctx, save ?? _save));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

PlayerBodyState _player(WidgetTester tester) => tester.state<PlayerBodyState>(find.byType(PlayerBody));

Rect _box(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('player-box')));

/// 가짜 사진이 실제 비동기로 디코드되게 기다림(w2 골든과 같은 방식)
Future<void> _load(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// 로딩 중인 플레이어의 10초 타이머·토스트가 시험 끝에 남지 않게
Future<void> _drain(WidgetTester tester) async {
  await tester.pump(kPlayerTimeout);
  await tester.pump(const Duration(seconds: 9));
}

/// 채널 보고 하나(주입 스크립트 모양). lw = 내용을 잰 배치 폭(clientWidth), lw0 = viewport를 넣기 전 배치 폭(인스타 /embed/ = 980),
/// vw = innerWidth(진단용 — 기본 lw), stable = 같은 배치 폭으로 두 번 잼.
String _report({
  required double lw,
  required double h,
  bool media = false,
  bool noMedia = false,
  bool vp0 = false,
  double lw0 = 980,
  double? vw,
  double vw0 = 980,
  bool stable = false,
}) =>
    jsonEncode({
      'vw0': vw0, 'lw0': lw0, 'vp0': vp0, 'injected': true, 'vw': vw ?? lw, 'lw': lw, 'stable': stable, //
      'dpr': 3, 'h': h, 'sh': h, 'media': media, 'noMedia': noMedia, 'loaded': true,
    });

/// 플레이어 안 덮개(로딩 RouteLoader)
Finder get _playerLoader => find.descendant(of: find.byType(PlayerBody), matching: find.byType(RouteLoader));

void main() {
  setUp(() => PlayerBody.debugPretendWebView = true);
  tearDown(() => PlayerBody.debugPretendWebView = false);

  group('플레이어 상자', () {
    test('playerFrame: 예상 임베드(머리 54 + 4:5 + 바닥 150)가 넘치면 다 들어가는 폭으로(최소 240)', () {
      final big = playerFrame(const Size(393, 900));
      expect(big.width, 353);
      expect(embedHeightFor(big.width), lessThanOrEqualTo(big.maxHeight));
      final mid = playerFrame(const Size(393, 600));
      expect(mid.maxHeight, 600 - kPlayerBelow);
      expect(embedHeightFor(mid.width), closeTo(mid.maxHeight, 0.01));
      final tiny = playerFrame(const Size(375, 300));
      expect(tiny.width, kEmbedMinWidth);
    });

    testWidgets('실측 전 = 같은 높이 뼈대 → 높이 보고(미디어 전엔 안 걷음) → 미디어 신호 뒤 걷음 · 바닥 버튼은 그대로', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      expect(p.state, PlayerState.loading);
      expect(find.text('릴스를 불러오는 중'), findsOneWidget);
      final before = _box(tester);
      final button = tester.getRect(find.text('인스타에서 열기'));
      // 뼈대 높이 = 예상 임베드 높이(가용 안)
      expect(before.height, closeTo(embedHeightFor(before.width), 0.5));

      p.onPageDone();
      await tester.pump();
      expect(find.text('화면에 맞추는 중'), findsOneWidget);

      p.onEmbedReport(_report(lw: before.width, h: before.height - 30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.loading, reason: '미디어 load 신호 전에는 포스터를 걷지 않는다');
      expect(find.text('영상 준비 중'), findsOneWidget);
      expect(_box(tester).height, closeTo(before.height - 30, 0.5));
      expect(_box(tester).top, before.top, reason: '상자 윗변 고정');

      p.onEmbedReport(_report(lw: before.width, h: before.height - 30, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      expect(tester.getRect(find.text('인스타에서 열기')), button, reason: '바닥 버튼은 상자 높이와 무관하게 고정');
      await tester.pump(kPlayerTimeout);
      expect(p.state, PlayerState.ok, reason: '걷은 뒤 10초 규칙이 다시 실패로 바꾸지 않음');
    });

    testWidgets('실측이 가용 높이를 넘으면 폭을 한 번 줄여 다 들어가게(웹뷰 안 스크롤 없음) · 옛 폭 보고는 버림', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final w0 = _box(tester).width;
      final maxH = p.boxSize.height; // 실측 전 = 예상(가용 안)
      // 바닥이 예상보다 40 더 긴 임베드
      p.onEmbedReport(_report(lw: w0, h: embedHeightFor(w0) + 40, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final w1 = _box(tester).width;
      expect(w1, lessThan(w0));
      expect(p.state, PlayerState.loading, reason: '새 폭으로 다시 잰 보고 전에는 걷지 않음');
      // 옛 폭으로 온 보고는 버린다
      p.onEmbedReport(_report(lw: w0, h: embedHeightFor(w0) + 40, media: true, stable: true));
      await tester.pump();
      expect(p.state, PlayerState.loading);
      final h1 = embedHeightFor(w1) + 40;
      p.onEmbedReport(_report(lw: w1, h: h1, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      expect(_box(tester).height, lessThanOrEqualTo(maxH + 0.5));
      expect(_box(tester).height, closeTo(h1, 1));
    });

    testWidgets('viewport가 안 먹은 문서(배치 폭 980 그대로)는 같은 폭으로 두 번 잰 뒤 비율로 바꿔 씀', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final before = _box(tester);
      final w = before.width;
      // 첫 보고: 배치 폭이 넣기 전과 같고 아직 한 번만 잼 → 높이를 바꾸지 않고 걷지도 않음(뼈대 그대로)
      p.onEmbedReport(_report(lw: 980, h: 1600, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.loading);
      expect(_box(tester), before);
      // 두 번째 측정(stable): 980 폭으로 그린 문서의 내용 높이 1600 → 상자 폭 기준 1600 × w / 980
      p.onEmbedReport(_report(lw: 980, h: 1600, media: true, stable: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      expect(_box(tester).height, closeTo(1600 * w / 980, 1));
    });

    test('보고를 믿는 조건: 같은 배치 폭 두 번(stable) 또는 배치 폭이 넣기 전과 달라짐', () {
      expect(embedReportTrusted({'lw': 353, 'lw0': 980}), isTrue, reason: 'viewport가 먹은 배치');
      expect(embedReportTrusted({'lw': 980, 'lw0': 980}), isFalse, reason: '주입 직후 옛 배치일 수 있음');
      expect(embedReportTrusted({'lw': 980, 'lw0': 980, 'stable': true}), isTrue, reason: 'viewport가 안 먹은 문서(두 번 잼)');
      expect(embedReportTrusted({'lw': 353, 'lw0': 353}), isFalse, reason: '원래 viewport가 있던 문서 — 두 번째 측정을 기다림');
      expect(embedReportTrusted({'lw': 353, 'lw0': 353, 'stable': true}), isTrue);
      expect(embedReportTrusted({'vw': 353, 'lw0': 980, 'stable': true}), isFalse, reason: '배치 폭 없음');
      expect(embedReportTrusted({'lw': 0, 'stable': true}), isFalse);
    });

    testWidgets('주입 직후 옛 배치(980) 보고(미디어 준비됨) → 상자 폭 보고: 뼈대가 줄지 않고, 상자 폭 기준 실측 높이로 걷음(innerWidth가 아직 980이어도)', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final before = _box(tester);
      final w = before.width;
      // 상자 폭 w(iPhone 15 시트에선 282 — 자리가 넉넉하면 353)로 잰 실제 임베드 높이
      final real = embedHeightFor(w) - 20;
      // ① 메타를 넣었지만 아직 980으로 배치된 채 잰 보고(캐시로 미디어는 이미 load)
      p.onEmbedReport(_report(lw: 980, h: embedHeightFor(980), media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.loading, reason: '옛 배치로 잰 높이로 걷으면 실제의 약 36%로 굳는다');
      expect(_box(tester), before, reason: '뼈대 높이가 줄었다 커지는 출렁임 없음');
      // ② 배치는 상자 폭, innerWidth는 아직 980(UI 프로세스 배율 갱신 전) — 배치 폭으로 환산(innerWidth로 하면 w/980 ≈ 29~36%)
      p.onEmbedReport(_report(lw: w, vw: 980, h: real, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      expect(_box(tester).height, closeTo(real, 0.5), reason: '최종 상자 높이 = 상자 폭 기준 실측');
      expect(_box(tester).width, w);
      await _drain(tester);
    });

    testWidgets('걷은 뒤에도 높이 보고를 따라감: 틀린 값 바로잡기 · 재생으로 임베드 높이가 바뀜 · 바닥 버튼은 그대로', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final w = _box(tester).width;
      final button = tester.getRect(find.text('인스타에서 열기'));
      // viewport가 늦게 먹어 980으로 두 번 잰 보고로 먼저 걷힘(비율 환산)
      p.onEmbedReport(_report(lw: 980, h: embedHeightFor(980), media: true, stable: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      expect(_box(tester).height, closeTo(embedHeightFor(980) * w / 980, 1));
      // 뒤늦게 상자 폭 배치로 다시 잰 보고 → 상자가 따라감
      final real = embedHeightFor(w) - 80;
      p.onEmbedReport(_report(lw: w, h: real, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_box(tester).height, closeTo(real, 0.5), reason: '걷을 때 값이 틀렸어도 바로잡힘');
      // 재생을 눌러 임베드가 40 길어짐 → 부드럽게(AnimatedContainer) 따라감
      p.onEmbedReport(_report(lw: w, h: real + 40, media: true, stable: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final mid = _box(tester).height;
      expect(mid, greaterThan(real + 0.5));
      expect(mid, lessThan(real + 40 - 0.5), reason: '움직임 줄이기가 아니면 애니메이션');
      await tester.pump(const Duration(milliseconds: 300));
      expect(_box(tester).height, closeTo(real + 40, 0.5));
      // 0.5pt 미만 흔들림은 무시
      p.onEmbedReport(_report(lw: w, h: real + 40.3, media: true, stable: true));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '반올림 차이로 상자를 다시 움직이지 않음');
      expect(tester.getRect(find.text('인스타에서 열기')), button, reason: '바닥 버튼은 상자 높이와 무관하게 고정');
      expect(_box(tester).height, lessThanOrEqualTo(p.maxHeight));
    });

    testWidgets('걷은 뒤 넘치면 폭을 한 번 줄이되 지금 높이를 둔 채 새 폭 보고를 기다림(상한 = 가용 높이)', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final w0 = _box(tester).width;
      final real = embedHeightFor(w0) - 80;
      p.onEmbedReport(_report(lw: w0, h: real, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      // 재생 뒤 머리·바닥이 길어져 가용 높이를 30 넘는 임베드(줄인 폭 = w0 − 24, 최소 240 위)
      final extra = p.maxHeight - w0 * kEmbedMediaRatio + 30;
      p.onEmbedReport(_report(lw: w0, h: w0 * kEmbedMediaRatio + extra, media: true, stable: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final w1 = _box(tester).width;
      expect(w1, closeTo(w0 - 30 / kEmbedMediaRatio, 0.5));
      expect(_box(tester).height, closeTo(real, 0.5), reason: '새 폭 보고 전에는 지금 높이 그대로(예상 높이로 튀지 않음)');
      // 새 폭으로 다시 잰 보고 → 다 들어감(웹뷰 안 스크롤 없이 바닥 로고까지)
      p.onEmbedReport(_report(lw: w1, h: w1 * kEmbedMediaRatio + extra, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_box(tester).height, closeTo(w1 * kEmbedMediaRatio + extra, 1));
      expect(_box(tester).height, lessThanOrEqualTo(p.maxHeight + 0.5));
    });

    testWidgets('움직임 줄이기: 걷은 뒤 높이 변화가 바로(애니메이션 없음)', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad, reduceMotion: true);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final w = _box(tester).width;
      final real = embedHeightFor(w) - 80;
      p.onEmbedReport(_report(lw: w, h: real, media: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      p.onEmbedReport(_report(lw: w, h: real + 40, media: true, stable: true));
      await tester.pump();
      await tester.pump();
      expect(_box(tester).height, closeTo(real + 40, 0.5));
    });

    testWidgets('걷기 페이드가 끝나면 덮개(RouteLoader·얼굴 사진)를 트리에서 빼 프레임 요청이 멈춤', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      expect(_playerLoader, findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isTrue, reason: '로딩 중에는 RouteLoader가 돈다');
      final w = _box(tester).width;
      p.onEmbedReport(_report(lw: w, h: embedHeightFor(w) - 30, media: true));
      await tester.pump();
      expect(p.state, PlayerState.ok);
      expect(_playerLoader, findsOneWidget, reason: '200ms 크로스페이드 동안은 남아 있음');
      expect(
        tester.widget<TickerMode>(find.ancestor(of: _playerLoader, matching: find.byType(TickerMode)).first).enabled,
        isFalse,
        reason: '걷기 시작하면 덮개 틱은 꺼짐',
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      expect(_playerLoader, findsNothing);
      expect(find.descendant(of: find.byType(PlayerBody), matching: find.byType(ReelFlight)), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '재생 중 매 프레임 그리기 요청 없음(웹뷰 위 합성·배터리)');
      expect(find.text('인스타에서 열기'), findsOneWidget);
    });

    testWidgets('임베드 불가(문서 끝 + 미디어 없음) → 같은 상자 크기에서 여기서 재생할 수 없어요 + [인스타에서 열기]', (tester) async {
      final ctx = await _host(tester);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final before = _box(tester);
      p.onEmbedReport(_report(lw: before.width, h: 0, noMedia: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.failed);
      expect(find.text('여기서 재생할 수 없어요'), findsOneWidget);
      expect(find.text('인스타에서 열기'), findsOneWidget, reason: '바닥 줄은 숨고 상자 안 버튼만');
      expect(_box(tester), before, reason: '실패로 넘어가도 상자 크기·자리 그대로');
    });

    testWidgets('10초 안에 못 그리면 실패로 · 채널이 조용하면 문서 끝 + 4초 뒤 예상 높이로 보여 줌', (tester) async {
      final ctx = await _host(tester);
      await _openPlayer(tester, ctx);
      expect(_player(tester).state, PlayerState.loading);
      await tester.pump(kPlayerTimeout);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_player(tester).state, PlayerState.failed);
      SheetScope.close<void>(tester.element(find.byType(PlayerBody)));
      await tester.pump(const Duration(milliseconds: 400));

      await _openPlayer(tester, ctx);
      final p = _player(tester);
      final before = _box(tester);
      p.onPageDone();
      await tester.pump(kPlayerSilentGrace);
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.state, PlayerState.ok);
      expect(_box(tester), before);
    });

    testWidgets('embedUrl 없음 → 처음부터 실패 모양(상자 높이 = 예상 높이)', (tester) async {
      final ctx = await _host(tester);
      final s = Save.fromJson({..._save.toJson(), 'embedUrl': null});
      await _openPlayer(tester, ctx, s);
      expect(_player(tester).state, PlayerState.failed);
      expect(find.text('여기서 재생할 수 없어요'), findsOneWidget);
      final b = _box(tester);
      expect(b.height, closeTo(embedHeightFor(b.width), 0.5));
    });

    testWidgets('디버그 빌드: 바닥 줄 길게 누르면 플레이어 진단 토스트(innerWidth·viewport·scrollHeight·상자)', (tester) async {
      final ctx = await _host(tester);
      await _openPlayer(tester, ctx);
      final p = _player(tester);
      p.onEmbedReport(_report(lw: 353, vw: 980, h: 1500));
      await tester.pump();
      await tester.longPress(find.text('인스타에서 열기'));
      await tester.pump();
      final text = ToastController.instance.currentText ?? '';
      expect(text, contains('innerWidth 980(주입 전 980)'));
      expect(text, contains('배치 폭 353(주입 전 980)'));
      expect(text, contains('viewport 원래 없음'));
      expect(text, contains('scrollHeight 1500'));
      expect(text, contains('상자 '));
      await _drain(tester);
    });

    test('진단 글: 채널 보고가 없으면 앞에 표시', () {
      final s = playerDiagnosis(const {}, const Size(300, 500), pageDone: true, anyReport: false);
      expect(s, startsWith('채널 보고 없음'));
      expect(s, contains('상자 300×500'));
    });

    test('주입 스크립트: viewport·바탕만 넣고 인스타 요소를 숨기지 않음', () {
      final js = embedProbeScript(const Color(0xFF000000));
      expect(js, contains("m.name='viewport'"));
      expect(js, contains('width=device-width'));
      expect(js, contains('TripinEmbed.postMessage'));
      expect(js, contains('rgb(0,0,0)'));
      // 높이를 잰 폭 = 배치 폭(clientWidth). 메타를 넣은 직후 첫 보고는 건너뜀(그림 두 번·resize·0.5초 뒤부터)
      expect(js, contains('d.documentElement.clientWidth'));
      expect(js, contains('T.lw=cw'));
      expect(js, contains('hold=true'));
      expect(js, contains('if(!prep()||hold) return;'));
      for (final banned in ['display:none', 'display = \'none\'', 'visibility', '.remove()', 'removeChild', 'opacity']) {
        expect(js.contains(banned), isFalse, reason: '인스타 표기를 가리는 코드: $banned');
      }
    });
  });

  group('화면 끝 시트 — 아래 안전 영역(공용 틀)', () {
    testWidgets('모든 높이 규칙: 본문 아래 끝 ≤ 화면 − 아래 안전 영역 34 · 화면 끝 판은 정확히 그 자리 · CtaBar가 34를 다시 더하지 않음', (tester) async {
      final ctx = await _host(tester);
      const marker = ValueKey('body-end');
      for (final h in const [SheetHeight.fixed(460), SheetHeight.fraction(0.6), SheetHeight.fraction(0.8), SheetHeight.fraction(0.92), SheetHeight.content()]) {
        unawaited(showAppSheet<void>(
          ctx,
          title: '시트',
          height: h,
          scrollBody: false,
          body: (_) => h.isContent ? const SizedBox(key: marker, height: 120) : const SizedBox.expand(key: marker),
          footer: CtaBar(children: [TButton('확인', full: true, onPressed: () {})]),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final cta = tester.getRect(find.byType(CtaBar));
        expect(cta.bottom, lessThanOrEqualTo(844 - 34 + 0.01), reason: '$h: 바닥 줄이 홈 표시줄에 걸림');
        if (h.isEdge) expect(cta.bottom, closeTo(844 - 34, 0.01), reason: '$h: 화면 끝 판 본문은 안전 영역 바로 위에서 끝남');
        final btn = tester.getRect(find.text('확인'));
        expect(cta.bottom - btn.bottom, lessThan(34), reason: '$h: CtaBar가 안전 영역을 또 더함');
        SheetScope.close<void>(tester.element(find.byKey(marker)));
        await tester.pump(const Duration(milliseconds: 400));
      }
    });

    testWidgets('플레이어(iPhone 15 393×852, 위 59·아래 34): [인스타에서 열기] 아래 끝 ≤ 818', (tester) async {
      final ctx = await _host(tester, size: _iphone15, padding: _iphone15Pad);
      await _openPlayer(tester, ctx);
      expect(tester.getRect(find.text('인스타에서 열기')).bottom, lessThanOrEqualTo(852 - 34));
      expect(tester.takeException(), isNull);
      await _drain(tester);
    });

    testWidgets('작은 화면(375×667, 아래 0)·글자 1.3배: 넘침 없음 · 상자와 버튼이 본문 안', (tester) async {
      final ctx = await _host(tester, size: const Size(375, 667), padding: const EdgeInsets.only(top: 20), textScale: 1.3);
      await _openPlayer(tester, ctx);
      expect(tester.takeException(), isNull);
      final b = _box(tester);
      expect(b.width, greaterThanOrEqualTo(kEmbedMinWidth));
      expect(tester.getRect(find.text('인스타에서 열기')).bottom, lessThanOrEqualTo(667));
      expect(b.bottom, lessThan(tester.getRect(find.text('인스타에서 열기')).top));
      await _drain(tester);
    });
  });

  group('Hero와 플랫폼 뷰', () {
    testWidgets('플레이어(웹뷰 자리)는 Hero 밖 · 시트는 PageRoute가 아님 → 시트를 열 때 Hero 비행 없음', (tester) async {
      PaperTileProvider.debugFetch = fakeTile;
      addTearDown(() => PaperTileProvider.debugFetch = null);
      final app = await pumpApp(tester, location: '/places?view=list');
      await app.container.read(sessionProvider.notifier).refresh();
      await settle(tester);
      final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
      unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [saves.first.id]), initialIndex: 0));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('원본 릴스 재생').first);
      // 여는 동안 매 프레임: 비행 셔틀(ReelFlight)이 없다(플레이어 덮개 안의 얼굴은 셔틀이 아님)
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final all = find.byType(ReelFlight).evaluate().length;
        final inPlayer = find.descendant(of: find.byType(PlayerBody), matching: find.byType(ReelFlight)).evaluate().length;
        expect(all - inPlayer, 0, reason: '시트가 열리는 $i번째 프레임에 Hero 비행 셔틀이 있음');
      }
      await settle(tester);
      expect(find.byType(PlayerBody), findsOneWidget);
      expect(find.ancestor(of: find.byType(PlayerBody), matching: find.byType(Hero)), findsNothing);
      final route = ModalRoute.of(tester.element(find.byType(PlayerBody)));
      expect(route, isA<PopupRoute<void>>());
      expect(route, isNot(isA<PageRoute<void>>()));
      await _drain(tester);
    });
  });

  group('SessionImage 버킷 · Hero 깜빡임', () {
    test('decodeBucket: 240/480/720/1080/1440으로 올림', () {
      expect(decodeBucket(96), 240);
      expect(decodeBucket(240), 240);
      expect(decodeBucket(241), 480);
      expect(decodeBucket(507), 720);
      expect(decodeBucket(1170), 1440);
      expect(decodeBucket(4000), 1440);
      // Hero 비행처럼 폭이 104 → 390으로 매 프레임 바뀌어도 키는 버킷 수만큼만
      final widths = {for (var w = 104.0; w <= 390; w += 3) SessionImage('/api/saves/1/frames/0', width: w).decodeWidth};
      expect(widths.length, lessThanOrEqualTo(kDecodeBuckets.length));
    });

    testWidgets('목록 → 몰입 보기 Hero 비행: 사진 한 장당 받기 ≤ 버킷 2개(목록 칸 + 화면 폭) · 비행 내내 셔틀 사진이 빈 적 없음', (tester) async {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      final fetched = <String, int>{};
      SessionImage.debugFetch = (url) {
        fetched[url] = (fetched[url] ?? 0) + 1;
        return fakePhoto(url);
      };
      PaperTileProvider.debugFetch = fakeTile;
      addTearDown(() {
        SessionImage.debugFetch = null;
        PaperTileProvider.debugFetch = null;
      });
      final api = FakeApi.fromFixtures();
      for (var i = 0; i < api.serverSaves.length; i++) {
        final id = api.serverSaves[i]['id'] as int;
        api.serverSaves[i] = {...api.serverSaves[i], 'frames': ['/api/saves/$id/frames/0']};
      }
      final app = await pumpApp(tester, api: api, location: '/places?view=list');
      await app.container.read(sessionProvider.notifier).refresh();
      await settle(tester);
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
      final first = saves.first;
      final url = frameUrl(first.frames.first);
      final before = fetched[url] ?? 0;
      expect(before, lessThanOrEqualTo(1), reason: '목록 칸이 한 번 받음');
      unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [first.id]), initialIndex: 0));
      var sawFlight = false;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (i.isEven) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        final shuttle = find.byType(ReelFlight);
        if (shuttle.evaluate().isNotEmpty) {
          sawFlight = true;
          // 셔틀 사진은 처음부터 그려져 있다(목록이 디코드한 버킷을 먼저 씀) — 아직 안 온 키를 그려 빈 칸이 되는 프레임이 없다
          final img = find.descendant(of: shuttle.first, matching: find.byType(Image));
          expect(img, findsOneWidget);
          final shown = tester.widget<Image>(img).image as SessionImage;
          final st = PaintingBinding.instance.imageCache.statusForKey(SessionImageKey(shown.url, shown.decodeWidth));
          expect(st.keepAlive || (st.live && !st.pending), isTrue, reason: '비행 $i번째 프레임: 셔틀이 아직 디코드 전인 ${shown.decodeWidth} 버킷을 그림');
        }
      }
      await settle(tester);
      expect(sawFlight, isTrue, reason: '목록 칸에서 몰입 보기로 Hero가 날아야 함');
      expect((fetched[url] ?? 0) - before, lessThanOrEqualTo(1), reason: '비행 중 프레임마다 새 키로 다시 받던 것(수십 번) — 이제 화면 폭 버킷 하나만 더');
    });

    testWidgets('몰입 보기 → 목록 돌아가는 Hero 비행: 첫 프레임부터 셔틀 사진 버킷 ≥ 몰입 보기 버킷(선명하다 흐려지지 않음)', (tester) async {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      SessionImage.debugFetch = (url) => fakePhoto(url);
      PaperTileProvider.debugFetch = fakeTile;
      addTearDown(() {
        SessionImage.debugFetch = null;
        PaperTileProvider.debugFetch = null;
      });
      final api = FakeApi.fromFixtures();
      for (var i = 0; i < api.serverSaves.length; i++) {
        final id = api.serverSaves[i]['id'] as int;
        api.serverSaves[i] = {...api.serverSaves[i], 'frames': ['/api/saves/$id/frames/0']};
      }
      final app = await pumpApp(tester, api: api, location: '/places?view=list');
      await app.container.read(sessionProvider.notifier).refresh();
      await settle(tester);
      Future<void> decode() async {
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await decode();
      final first = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!.first;
      final url = frameUrl(first.frames.first);
      Iterable<int> bucketsIn(Finder scope) => find
          .descendant(of: scope, matching: find.byWidgetPredicate((w) => w is Image && w.image is SessionImage && (w.image as SessionImage).url == url))
          .evaluate()
          .map((e) => ((e.widget as Image).image as SessionImage).decodeWidth);
      unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [first.id]), initialIndex: 0));
      await settle(tester);
      await decode();
      final viewerBucket = bucketsIn(find.byType(ViewerScreen)).fold<int>(0, (a, b) => a > b ? a : b);
      expect(viewerBucket, decodeBucket(kPhone.width * 3), reason: '몰입 보기 사진 층 = 화면 폭 버킷');

      unawaited(Navigator.of(tester.element(find.byType(ViewerScreen))).maybePop());
      final seen = <int>[];
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final shuttle = find.byType(ReelFlight);
        if (shuttle.evaluate().isEmpty) continue;
        final shown = bucketsIn(shuttle.first).toList();
        expect(shown, hasLength(1));
        seen.add(shown.single);
        expect(shown.single, greaterThanOrEqualTo(viewerBucket), reason: '돌아가는 비행 $i번째 프레임: 셔틀이 카드 폭 버킷(${shown.single})을 그림');
      }
      await settle(tester);
      expect(seen, isNotEmpty, reason: '몰입 보기에서 목록 칸으로 Hero가 날아야 함');
    });

    testWidgets('SessionPhoto: 목표 버킷이 아직이면 같은 사진의 다른 버킷을 먼저 그림(빈 칸 없음)', (tester) async {
      PaintingBinding.instance.imageCache.clear();
      SessionImage.debugFetch = (url) => fakePhoto(url);
      addTearDown(() => SessionImage.debugFetch = null);
      setPhone(tester);
      const rel = '/api/saves/77/frames/0';
      // 작은 버킷을 먼저 디코드해 둔다
      await tester.pumpWidget(goldenApp(const SizedBox(width: 60, height: 100, child: SessionPhoto(rel, width: 60))));
      await _load(tester);
      expect(SessionImage.cachedNear(rel, width: 390, dpr: 3)?.decodeWidth, 240);
      // 큰 폭으로 새로 그리면 첫 프레임부터 240 버킷 이미지를 그림
      await tester.pumpWidget(goldenApp(const SizedBox(width: 390, height: 600, child: SessionPhoto(rel, key: ValueKey('big'), width: 390))));
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as SessionImage).decodeWidth, 240);
      expect(image.gaplessPlayback, isTrue);
      await _load(tester);
      expect((tester.widget<Image>(find.byType(Image)).image as SessionImage).decodeWidth, 1440, reason: '목표 버킷이 오면 바꿈');
    });
  });

  group('캡션 원문 = 일본어 글꼴(§3.3)', () {
    const jp = '渋谷の牛かつ 맛집 🍖';

    Save withCaption(Save s) => Save.fromJson({...s.toJson(), 'caption': jp});

    bool isJa(Text t) => t.style?.locale == const Locale('ja', 'JP') && (t.style?.fontFamilyFallback ?? const []).contains('Hiragino Sans');

    testWidgets('몰입 보기 덮개 캡션 · 캡션 시트 · 장소 면 캡션 상자', (tester) async {
      final api = FakeApi.fromFixtures();
      api.serverSaves[0] = {...api.serverSaves[0], 'caption': jp};
      PaperTileProvider.debugFetch = fakeTile;
      addTearDown(() => PaperTileProvider.debugFetch = null);
      final app = await pumpApp(tester, api: api, location: '/places?view=list');
      await app.container.read(sessionProvider.notifier).refresh();
      await settle(tester);
      final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
      final s = saves.firstWhere((x) => x.caption == jp);
      final ctx = saveViewerContext(filter: null, orderSaveIds: [s.id]);
      unawaited(openViewer(app.branchContext(0), ctx, initialIndex: 0));
      await settle(tester);
      final overlay = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains('渋谷'));
      expect(overlay, findsWidgets);
      for (final e in overlay.evaluate()) {
        expect(isJa(e.widget as Text), isTrue, reason: '덮개 캡션');
      }

      unawaited(showCaptionSheet(app.rootContext, withCaption(s)));
      await settle(tester);
      final inSheet = find.descendant(of: find.byType(AppSheetBody), matching: find.text(jp));
      expect(inSheet, findsOneWidget);
      expect(isJa(tester.widget<Text>(inSheet)), isTrue, reason: '캡션 시트');
      SheetScope.close<void>(tester.element(inSheet));
      await settle(tester);

      unawaited(openPlaceFace(app.branchContext(0), ctx, ViewerItem(save: s)));
      await settle(tester);
      final face = find.text(jp);
      expect(face, findsWidgets);
      for (final e in face.evaluate()) {
        expect(isJa(e.widget as Text), isTrue, reason: '장소 면 캡션 상자');
      }
      expect(TripinText.ja(const TextStyle()).locale, const Locale('ja', 'JP'));
    });
  });

  group('상태 표시줄 영역', () {
    testWidgets('base 안의 몰입 보기 = 밝은 글자 · base 없으면 아무것도 덮어쓰지 않음 · base는 테마 따라', (tester) async {
      setPhone(tester);
      SystemUiOverlayStyle? styleOf(Finder f) => tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(f).value;
      Finder ours() => find.descendant(of: find.byType(StatusBarRegion).first, matching: find.byWidgetPredicate((w) => w is AnnotatedRegion<SystemUiOverlayStyle>));
      await tester.pumpWidget(goldenApp(const StatusBarRegion.base(child: StatusBarRegion.viewer(child: SizedBox.expand()))));
      final regions = ours();
      expect(regions, findsNWidgets(2));
      expect(styleOf(regions.first), SystemUiOverlayStyle.dark, reason: '라이트 테마 base');
      expect(styleOf(regions.last), SystemUiOverlayStyle.light, reason: '몰입 보기');

      await tester.pumpWidget(goldenApp(const StatusBarRegion.base(child: SizedBox.expand()), dark: true));
      await tester.pump(const Duration(milliseconds: 400)); // 테마 전환 애니메이션이 끝나게
      expect(styleOf(ours()), SystemUiOverlayStyle.light, reason: '다크 테마 base');

      await tester.pumpWidget(goldenApp(const StatusBarRegion.viewer(child: SizedBox.expand())));
      expect(ours(), findsNothing, reason: 'base가 없으면 되돌릴 곳이 없어 덮어쓰지 않음');
    });

    testWidgets('앱 전체: 모든 화면 틀(CoveredScope)이 base를 둠 → 장소(라이트) 어두운 글자 · 몰입 보기 밝은 글자 · 나오면 다시 어두운 글자', (tester) async {
      PaperTileProvider.debugFetch = fakeTile;
      addTearDown(() => PaperTileProvider.debugFetch = null);
      final app = await pumpApp(tester, location: '/places?view=list');
      await app.container.read(sessionProvider.notifier).refresh();
      await settle(tester);
      expect(SystemChrome.latestStyle, SystemUiOverlayStyle.dark, reason: '라이트 장소 화면');
      final saves = app.container.read(cacheProvider).peek<List<Save>>(ResKey.saves)!;
      unawaited(openViewer(app.branchContext(0), saveViewerContext(filter: null, orderSaveIds: [saves.first.id]), initialIndex: 0));
      await settle(tester);
      expect(SystemChrome.latestStyle, SystemUiOverlayStyle.light, reason: '몰입 보기(바탕 검정)');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(SystemChrome.latestStyle, SystemUiOverlayStyle.dark, reason: '나오면 아래 화면의 base가 되돌림');
    });
  });
}
