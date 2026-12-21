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

MusicFeedHttpResponse _json(Object body) =>
    MusicFeedHttpResponse(status: 200, body: jsonEncode(body));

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

Finder _credentialInput() => find.descendant(
  of: find.byKey(const ValueKey('platform-credential-input')),
  matching: find.byType(TextField),
);

void main() {
  testWidgets('平台登录管理：导入弹窗粘贴 Cookie 校验成功后保存并显示账号', (tester) async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/luna/pc/me')) {
        expect(request.headers['Cookie'], 'sessionid=abc123; sid_guard=guard;');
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
    expect(find.text('导入登录态'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('platform-login-soda')));
    await tester.pumpAndSettle();
    expect(find.text('汽水音乐导入登录态'), findsOneWidget);
    expect(_credentialInput(), findsOneWidget);

    await tester.enterText(
      _credentialInput(),
      'Cookie: sessionid=abc123; sid_guard=guard',
    );
    await tester.tap(find.byKey(const ValueKey('platform-credential-submit')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('platform-credential-input')),
      findsNothing,
    );
    expect(find.text('已登录：测试昵称'), findsOneWidget);
    expect(find.text('汽水音乐登录成功'), findsOneWidget);
    expect(controller.isLoggedIn('soda'), isTrue);
    expect(
      controller.credentialFor('soda'),
      'sessionid=abc123; sid_guard=guard',
    );
    expect(vault.values['platform_login:soda'], contains('sessionid=abc123'));
  });

  testWidgets('导入弹窗校验失败显示错误并保持弹窗，不保存登录态', (tester) async {
    final transport = FakeMusicFeedTransport(
      (_) => _json({'status_code': 1000016}),
    );
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    await controller.init();

    await _pump(tester, PlatformLoginPage(controller: controller));
    await tester.tap(find.byKey(const ValueKey('platform-login-soda')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('platform-credential-submit')));
    await tester.pumpAndSettle();
    expect(find.text('请粘贴登录信息'), findsOneWidget);

    await tester.enterText(_credentialInput(), 'sessionid=abc123');
    await tester.tap(find.byKey(const ValueKey('platform-credential-submit')));
    await tester.pumpAndSettle();
    expect(find.text('登录状态已失效，请重新导入'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-credential-input')),
      findsOneWidget,
    );
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values, isEmpty);
  });

  testWidgets('已登录账号可退出登录，退出后移除保险库记录', (tester) async {
    final vault = MemoryCredentialVault();
    vault.values['platform_login:soda'] = jsonEncode({
      'credential': 'sessionid=abc123',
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

  testWidgets('在线推荐设置页汽水区块显示账号状态与导入入口', (tester) async {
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
    expect(find.text('导入登录态'), findsOneWidget);
    expect(find.text('默认加载发现页电台与推荐歌单；登录为可选。'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-feed-soda-login')));
    await tester.pumpAndSettle();
    expect(find.text('汽水音乐导入登录态'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-credential-input')),
      findsOneWidget,
    );
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-credential-input')),
      findsNothing,
    );
  });

  testWidgets('推荐源面板显示汽水账号入口，未登录点击打开导入弹窗', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('soda');
    addTearDown(store.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [
        SodaLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
        ),
      ],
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
    expect(find.text('汽水音乐账号：未登录（点击导入）'), findsOneWidget);
    await tester.tap(find.text('汽水音乐账号：未登录（点击导入）'));
    await tester.pumpAndSettle();
    expect(find.text('汽水音乐导入登录态'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('platform-credential-input')),
      findsOneWidget,
    );
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-credential-input')),
      findsNothing,
    );
  });
}
