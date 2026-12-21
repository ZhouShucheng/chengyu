import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_car_crypto.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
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

    await _pump(tester, PlatformLoginPage(controller: controller));
    expect(find.text('平台登录管理'), findsOneWidget);
    expect(find.text('汽水音乐'), findsOneWidget);
    expect(find.text('未登录'), findsOneWidget);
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
    await _pump(tester, PlatformLoginPage(controller: controller));
    expect(find.text('已登录：已有用户'), findsOneWidget);
    expect(find.text('账号 ID：u1'), findsOneWidget);
    expect(find.text('会员账号'), findsOneWidget);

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
    expect(find.text('汽水音乐账号：未登录（点击登录）'), findsOneWidget);
    await tester.tap(find.text('汽水音乐账号：未登录（点击登录）'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(createCount, 1);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('platform-qr-image')), findsNothing);
  });
}
