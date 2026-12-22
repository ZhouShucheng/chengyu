import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/netease/netease_login_provider.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_car_crypto.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/music/player/shared/music_player_source_picker.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_page.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=';
const _carDeviceId = '1234567890123456789';
const _certPem =
    '-----BEGIN CERTIFICATE-----\nCERTDATA\n-----END CERTIFICATE-----\n';

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

String _validCredential() {
  final guard = generateSodaCarGuard(random: Random(3));
  return jsonEncode({
    'version': 1,
    'deviceId': _carDeviceId,
    'ticket': 'ticket-existing',
    'guardKey': guard.privateKeyB64,
    'guardCert': base64.encode(utf8.encode(_certPem)),
    'guardTsSign': 'ts-sign-existing',
    'accessCode': 'access-existing',
    'openId': 'open-existing',
    'userId': 'u1',
    'expiresAt': DateTime.now()
        .add(const Duration(hours: 6))
        .millisecondsSinceEpoch,
  });
}

/// 车机 OAuth 固定响应：二维码、状态轮询、换票与资料读取。
MusicFeedHttpResponse _carOAuthHandler(
  MusicFeedHttpRequest request, {
  required int Function() createCount,
  required int Function() pollCount,
  String nickname = '测试昵称',
}) {
  final uri = Uri.parse(request.url);
  if (uri.path == '/oauth/get_qrcode/') {
    final count = createCount();
    return _json({
      'message': 'success',
      'data': {'error_code': 0, 'token': 'qr-$count', 'qrcode': _pngBase64},
    });
  }
  if (uri.path == '/oauth/check_qrcode/') {
    final count = pollCount();
    if (count == 1) {
      return _json({
        'message': 'success',
        'data': {'error_code': 0, 'status': 'scanned'},
      });
    }
    return _json({
      'message': 'success',
      'data': {'error_code': 0, 'status': 'confirmed', 'code': 'auth-code-1'},
    });
  }
  if (uri.host == 'open.qishui.com' &&
      uri.path == '/api/luna/v1/platform/access/code/get/') {
    return _json({
      'err_no': 0,
      'data': {
        'access_code': 'access-1',
        'open_id': 'open-1',
        'expires_time':
            DateTime.now()
                .add(const Duration(hours: 6))
                .millisecondsSinceEpoch ~/
            1000,
      },
    });
  }
  if (uri.host == 'open-client.douyin.com' &&
      uri.path == '/passport/open/get_access_ticket/') {
    final serverData = base64.encode(
      utf8.encode(
        jsonEncode({
          'ticket': 'ticket-1',
          'ts_sign': 'ts-sign-1',
          'client_cert': _certPem,
        }),
      ),
    );
    return MusicFeedHttpResponse(
      status: 200,
      body: '{}',
      headers: {'bd-ticket-guard-server-data': serverData},
    );
  }
  if (uri.host == 'open.douyin.com' &&
      uri.path == '/api/luna/v1/platform/me/info/') {
    return _json({
      'err_no': 0,
      'data': {
        'my_info': {'id': 'u1', 'nickname': nickname},
      },
    });
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
}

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

Future<MediaSettingsStore> _settingsFor(CredentialVault vault) async {
  final store = MediaSettingsStore(
    sink: MemoryMediaSettingsSink(),
    vault: vault,
  );
  await store.init();
  addTearDown(store.dispose);
  return store;
}

void main() {
  testWidgets('平台登录管理：车机 OAuth 扫码弹窗展示二维码，确认后保存登录并显示账号', (tester) async {
    var createCount = 0;
    var pollCount = 0;
    final transport = FakeMusicFeedTransport(
      (request) => _carOAuthHandler(
        request,
        createCount: () => ++createCount,
        pollCount: () => ++pollCount,
      ),
    );
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(
          transport: transport,
          identityStore: MemorySodaIdentityStore(
            const SodaAnonymousIdentity(
              deviceId: '1000000000000001',
              installId: '1000000000000002',
              fp: '1000000000000001',
              carDeviceId: _carDeviceId,
            ),
          ),
        ),
      ],
    );
    addTearDown(controller.dispose);
    await controller.init();
    final store = await _settingsFor(vault);

    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );
    expect(find.text('平台登录管理'), findsOneWidget);
    expect(find.text('汽水音乐'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-login-status-soda')),
      findsOneWidget,
    );
    expect(find.text('扫码登录'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('platform-login-soda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(find.text('等待扫码'), findsOneWidget);
    expect(find.textContaining('二维码有效期'), findsOneWidget);
    expect(createCount, 1);
    final qrRequest = transport.requests.first;
    expect(qrRequest.url, contains('/oauth/get_qrcode/'));
    expect(qrRequest.url, contains('aid=1128'));
    expect(qrRequest.url, contains('client_key=aw4bbxfujo741d09'));
    expect(qrRequest.url, isNot(contains('passport')));

    // 轮询只查询状态，不重新创建二维码。
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('已扫码，请在手机上确认'), findsOneWidget);
    expect(createCount, 1);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
    expect(find.text('已登录：测试昵称'), findsOneWidget);
    expect(find.text('汽水音乐登录成功'), findsOneWidget);
    expect(controller.isLoggedIn('soda'), isTrue);
    final credential =
        jsonDecode(controller.credentialFor('soda')) as Map<String, dynamic>;
    expect(credential['ticket'], 'ticket-1');
    expect(credential['userId'], 'u1');
    expect(vault.values['platform_login:soda'], contains('测试昵称'));
    expect(vault.values['platform_login:soda'], isNot(contains('sessionid')));
    expect(createCount, 1);
    expect(pollCount, 2);
  });

  testWidgets('网易云扫码弹窗支持粘贴 Cookie 登录兜底，失败可重试', (tester) async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/eapi/login/qrcode/unikey') {
        return _json({'code': 200, 'unikey': 'unikey-widget'});
      }
      if (uri.path == '/eapi/login/qrcode/client/login') {
        return _json({'code': 801, 'message': '等待扫码'});
      }
      if (uri.path == '/api/nuser/account/get') {
        final cookie = request.headers['Cookie'] ?? '';
        if (cookie.contains('MUSIC_U=manual-token')) {
          return _json({
            'code': 200,
            'account': {'id': 42, 'userName': 'user', 'vipType': 11},
            'profile': {
              'userId': 42,
              'nickname': '网易云测试用户',
              'avatarUrl': 'http://p1.music.126.net/avatar.jpg',
              'vipType': 11,
            },
          });
        }
        return _json({'code': 200, 'account': null, 'profile': null});
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [NeteaseLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    await controller.init();
    final store = await _settingsFor(vault);

    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );
    await tester.tap(find.byKey(const ValueKey('platform-login-netease')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-qr-manual-login')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('platform-qr-manual-login')));
    await tester.pumpAndSettle();
    expect(find.text('粘贴 Cookie 登录'), findsWidgets);
    await tester.enterText(find.byType(TextField).last, 'bad-token');
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.text('Cookie 无效或已过期，请重新获取'), findsOneWidget);
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('platform-qr-manual-login')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'MUSIC_U=manual-token; __csrf=manual-csrf',
    );
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
    expect(find.text('已登录：网易云测试用户'), findsOneWidget);
    expect(find.text('网易云音乐登录成功'), findsOneWidget);
    expect(controller.isLoggedIn('netease'), isTrue);
    final credential =
        jsonDecode(controller.credentialFor('netease')) as Map<String, dynamic>;
    expect(credential['musicU'], 'manual-token');
    expect(credential['csrf'], 'manual-csrf');
    expect(vault.values['platform_login:netease'], contains('网易云测试用户'));
  });

  testWidgets('扫码二维码过期后不自动刷新，手动点刷新才重新获取', (tester) async {
    var createCount = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/oauth/get_qrcode/') {
        createCount += 1;
        return _json({
          'message': 'success',
          'data': {
            'error_code': 0,
            'token': 'qr-$createCount',
            'qrcode': _pngBase64,
          },
        });
      }
      if (uri.path == '/oauth/check_qrcode/') {
        return _json({
          'message': 'success',
          'data': {'error_code': 0, 'status': 'expired'},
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
    final store = await _settingsFor(vault);

    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );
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

  testWidgets('已登录账号可刷新资料与退出登录，退出后移除保险库记录', (tester) async {
    final vault = MemoryCredentialVault();
    vault.values['platform_login:soda'] = jsonEncode({
      'credential': _validCredential(),
      'nickname': '已有用户',
      'accountId': 'u1',
      'isVip': true,
    });
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/api/luna/v1/platform/me/info/') {
        return _json({
          'err_no': 0,
          'data': {
            'my_info': {'id': 'u1', 'nickname': '刷新后的昵称', 'is_vip': true},
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final controller = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    await controller.init();
    final store = await _settingsFor(vault);
    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );
    expect(find.text('汽水音乐'), findsOneWidget);
    expect(find.text('已登录：已有用户'), findsOneWidget);
    expect(find.text('账号 ID：u1'), findsOneWidget);
    expect(find.text('会员账号'), findsOneWidget);
    final refreshRect = tester.getRect(
      find.byKey(const ValueKey('platform-login-refresh-soda')),
    );
    final logoutRect = tester.getRect(
      find.byKey(const ValueKey('platform-login-logout-soda')),
    );
    expect((refreshRect.center.dy - logoutRect.center.dy).abs(), lessThan(0.5));
    expect(refreshRect.right, lessThan(logoutRect.left));

    await tester.tap(find.byKey(const ValueKey('platform-login-refresh-soda')));
    await tester.pumpAndSettle();
    expect(find.text('已登录：刷新后的昵称'), findsOneWidget);
    expect(find.text('账号资料已更新：刷新后的昵称'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('platform-login-logout-soda')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出登录').last);
    await tester.pumpAndSettle();
    expect(find.text('未登录'), findsOneWidget);
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values.containsKey('platform_login:soda'), isFalse);
  });

  testWidgets('在线推荐设置页汽水区块显示账号状态与登录入口，点击打开扫码弹窗', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    var createCount = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/oauth/get_qrcode/') {
        createCount += 1;
        return _json({
          'message': 'success',
          'data': {
            'error_code': 0,
            'token': 'qr-$createCount',
            'qrcode': _pngBase64,
          },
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
    expect(find.text('汽水音乐账号（可选）'), findsOneWidget);
    expect(find.text('未登录'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-feed-soda-login')), findsOneWidget);
    expect(find.text('默认加载官方推荐流；登录后按账号推荐，未登录也可匿名使用。'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('music-feed-soda-login')),
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-soda-login')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(createCount, 1);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
  });

  testWidgets('推荐源面板显示汽水账号入口，未登录点击打开扫码登录弹窗', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('soda');
    addTearDown(store.dispose);
    var createCount = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/oauth/get_qrcode/') {
        createCount += 1;
        return _json({
          'message': 'success',
          'data': {
            'error_code': 0,
            'token': 'qr-$createCount',
            'qrcode': _pngBase64,
          },
        });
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
    // 来源与账号分成两个 tab：默认只显示来源，账号入口在「登录可选」。
    expect(find.text('推荐源'), findsWidgets);
    expect(find.text('登录可选'), findsOneWidget);
    expect(find.text('未登录').hitTestable(), findsNothing);
    await tester.tap(find.text('登录可选'));
    await tester.pumpAndSettle();
    expect(find.text('本地').hitTestable(), findsNothing);
    expect(find.text('未登录').hitTestable(), findsOneWidget);
    await tester.tap(find.text('汽水音乐').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(createCount, 1);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
  });

  testWidgets('平台登录管理顶部 Tab 按全部 / 解析 / 音乐筛选条目', (tester) async {
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider()],
    );
    addTearDown(controller.dispose);
    await controller.init();
    final store = await _settingsFor(vault);
    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );

    expect(find.text('全部'), findsOneWidget);
    expect(find.text('解析'), findsOneWidget);
    expect(find.text('音乐'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-login-panel-soda')),
      findsOneWidget,
    );
    for (final id in ['douyin', 'kuaishou', 'bilibili']) {
      expect(find.byKey(ValueKey('platform-cookie-card-$id')), findsOneWidget);
    }

    await tester.tap(find.text('解析'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-soda')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('platform-cookie-card-douyin')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('platform-cookie-card-bilibili')),
      findsOneWidget,
    );

    await tester.tap(find.text('音乐'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-soda')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('platform-cookie-card-douyin')),
      findsNothing,
    );

    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-soda')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('platform-cookie-card-kuaishou')),
      findsOneWidget,
    );
  });

  testWidgets('平台登录管理解析 Tab 可保存、覆盖与清除平台 Cookie', (tester) async {
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: const [],
    );
    addTearDown(controller.dispose);
    await controller.init();
    final store = await _settingsFor(vault);
    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );
    expect(find.text('暂无可登录平台'), findsNothing);

    await tester.tap(find.text('解析'));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('platform-cookie-card-bilibili'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    expect(find.text('未配置'), findsNWidgets(3));

    final input = find.descendant(of: card, matching: find.byType(TextField));
    await tester.enterText(input, 'SESSDATA=abc; bili_jct=123');
    await tester.tap(
      find.byKey(const ValueKey('platform-cookie-save-bilibili')),
    );
    await tester.pumpAndSettle();
    expect(store.settings.cookies['bilibili'], 'SESSDATA=abc; bili_jct=123');
    expect(vault.values['bilibili'], 'SESSDATA=abc; bili_jct=123');
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('platform-cookie-status-bilibili')),
          )
          .data,
      '已配置',
    );
    expect(tester.widget<TextField>(input).controller?.text, isEmpty);
    expect(find.text('已保存，下次解析生效'), findsOneWidget);

    await tester.enterText(input, 'SESSDATA=updated');
    await tester.tap(
      find.byKey(const ValueKey('platform-cookie-save-bilibili')),
    );
    await tester.pumpAndSettle();
    expect(store.settings.cookies['bilibili'], 'SESSDATA=updated');
    expect(vault.values['bilibili'], 'SESSDATA=updated');

    await tester.tap(
      find.byKey(const ValueKey('platform-cookie-clear-bilibili')),
    );
    await tester.pumpAndSettle();
    expect(store.settings.cookies.containsKey('bilibili'), isFalse);
    expect(vault.values.containsKey('bilibili'), isFalse);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('platform-cookie-status-bilibili')),
          )
          .data,
      '未配置',
    );
    expect(find.text('已删除本机凭据'), findsOneWidget);
  });

  testWidgets('不支持安全存储时平台 Cookie 显示不可用提示', (tester) async {
    final vault = _UnsupportedVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider()],
    );
    addTearDown(controller.dispose);
    await controller.init();
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: vault,
    );
    await store.init();
    addTearDown(store.dispose);
    await _pump(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );

    expect(
      find.byKey(const ValueKey('platform-cookie-unsupported')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('platform-cookie-card-douyin')),
      findsNothing,
    );
    expect(find.text('当前平台不支持安全存储，平台 Cookie 不可用。'), findsOneWidget);
    expect(find.text('当前平台不支持安全保存登录状态。'), findsOneWidget);

    await tester.tap(find.text('解析'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-soda')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('platform-cookie-unsupported')),
      findsOneWidget,
    );
  });
}

class _UnsupportedVault implements CredentialVault {
  @override
  bool get supported => false;

  @override
  Future<Map<String, String>> loadAll() async => const {};

  @override
  Future<void> save(String platform, String value) async {}

  @override
  Future<void> remove(String platform) async {}
}
