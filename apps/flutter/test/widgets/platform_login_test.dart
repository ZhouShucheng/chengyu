import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_page.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/shared/music_player_source_picker.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=';
const _qrDataUrl = 'data:image/png;base64,$_pngBase64';

MusicFeedHttpResponse _json(
  Object body, {
  List<String> setCookies = const [],
}) => MusicFeedHttpResponse(
  status: 200,
  body: jsonEncode(body),
  setCookies: setCookies,
);

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('平台登录管理：扫码弹窗展示二维码，轮询确认后保存登录并显示账号', (tester) async {
    var createCount = 0;
    var pollCount = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/passport/web/get_qrcode/')) {
        createCount += 1;
        return _json(
          {
            'message': 'success',
            'data': {
              'token': 'qr-$createCount',
              'qrcode': _qrDataUrl,
              'expire_time':
                  DateTime.now()
                      .add(const Duration(minutes: 5))
                      .millisecondsSinceEpoch ~/
                  1000,
              'copywriting': jsonEncode({
                'title': '请使用已登录账号的设备扫码',
                'desc': '请使用「抖音 APP」扫码验证',
              }),
            },
          },
          setCookies: const ['passport_csrf_token=csrf; Path=/'],
        );
      }
      if (uri.path.endsWith('/passport/web/check_qrconnect/')) {
        pollCount += 1;
        if (pollCount == 1) {
          return _json({
            'data': {'status': 'scanned'},
          });
        }
        return _json(
          {
            'data': {'status': 'confirmed'},
          },
          setCookies: const ['sessionid=abc123; Path=/; HttpOnly'],
        );
      }
      if (uri.path.endsWith('/luna/pc/me')) {
        return _json({
          'my_info': {'id': 'u1', 'nickname': '测试昵称'},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    await controller.init();

    await _pump(tester, PlatformLoginPage(controller: controller));
    expect(find.text('平台登录管理'), findsOneWidget);
    expect(find.text('汽水音乐'), findsOneWidget);
    expect(find.text('未登录'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('platform-login-soda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(find.text('等待扫码'), findsOneWidget);
    expect(find.textContaining('二维码有效期'), findsOneWidget);
    expect(createCount, 1);

    // 轮询只查询状态，不重新创建二维码。
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('已扫码，请在手机上确认'), findsOneWidget);
    expect(createCount, 1);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
    expect(find.text('已登录：测试昵称'), findsOneWidget);
    expect(controller.isLoggedIn('soda'), isTrue);
    expect(controller.sessionFor('soda'), 'abc123');
    expect(vault.values['platform_login:soda'], contains('abc123'));
    expect(createCount, 1);
  });

  testWidgets('扫码二维码过期后不自动刷新，手动点刷新才重新获取', (tester) async {
    var createCount = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/passport/web/get_qrcode/')) {
        createCount += 1;
        return _json(
          {
            'data': {
              'token': 'qr-$createCount',
              'qrcode': _qrDataUrl,
              'expire_time':
                  DateTime.now()
                      .add(const Duration(minutes: 5))
                      .millisecondsSinceEpoch ~/
                  1000,
            },
          },
          setCookies: const ['passport_csrf_token=csrf; Path=/'],
        );
      }
      if (uri.path.endsWith('/passport/web/check_qrconnect/')) {
        return _json({
          'data': {'status': 'expired'},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final controller = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    await controller.init();

    await _pump(tester, PlatformLoginPage(controller: controller));
    await tester.tap(find.byKey(const ValueKey('platform-login-soda')));
    await tester.pumpAndSettle();
    expect(createCount, 1);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-expired')), findsOneWidget);
    expect(find.text('二维码已过期'), findsOneWidget);
    expect(createCount, 1);

    // 再等待也不会自动刷新二维码。
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(createCount, 1);

    await tester.tap(find.byKey(const ValueKey('platform-qr-refresh')));
    await tester.pumpAndSettle();
    expect(createCount, 2);
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
  });

  testWidgets('已登录账号可退出登录，退出后移除保险库记录', (tester) async {
    final vault = MemoryCredentialVault();
    vault.values['platform_login:soda'] = jsonEncode({
      'sessionId': 'abc123',
      'nickname': '已有用户',
      'accountId': 'u1',
      'isVip': true,
    });
    final controller = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
        ),
      ],
    );
    addTearDown(controller.dispose);
    await controller.init();
    await _pump(tester, PlatformLoginPage(controller: controller));
    expect(find.text('已登录：已有用户'), findsOneWidget);
    expect(find.text('账号 ID：u1'), findsOneWidget);
    expect(find.text('会员账号'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('platform-login-logout-soda')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出登录').last);
    await tester.pumpAndSettle();
    expect(find.text('未登录'), findsOneWidget);
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values.containsKey('platform_login:soda'), isFalse);
  });

  testWidgets('在线推荐设置页汽水区块显示账号状态与登录入口', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final controller = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [
        SodaLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
        ),
      ],
    );
    addTearDown(controller.dispose);
    await controller.init();

    await _pump(
      tester,
      MusicRecommendationSettingsPage(store: store, platformLogin: controller),
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-source-soda')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('music-feed-soda-account-status')),
      findsOneWidget,
    );
    expect(find.text('未登录'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-feed-soda-login')), findsOneWidget);
    expect(find.text('默认加载发现页电台与推荐歌单；登录为可选。'), findsOneWidget);
  });
  testWidgets('推荐源面板显示汽水账号入口，未登录点击打开扫码登录弹窗', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('soda');
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/passport/web/get_qrcode/')) {
        return _json(
          {
            'data': {
              'token': 'qr-token',
              'qrcode': _qrDataUrl,
              'expire_time':
                  DateTime.now()
                      .add(const Duration(minutes: 5))
                      .millisecondsSinceEpoch ~/
                  1000,
            },
          },
          setCookies: const ['passport_csrf_token=csrf; Path=/'],
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(login.dispose);
    await login.init();
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final recommendations = MusicRecommendationController(
      session: session,
      settings: store,
      platformLogin: login,
    );
    addTearDown(recommendations.dispose);

    await _pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: PixelButton(
              key: const ValueKey('open-picker'),
              label: '打开推荐源',
              onTap: () => unawaited(
                showMusicFeedSourcePicker(context, recommendations),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();
    expect(find.text('汽水音乐账号：未登录（点击登录）'), findsOneWidget);
    await tester.tap(find.text('汽水音乐账号：未登录（点击登录）'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
  });
}
