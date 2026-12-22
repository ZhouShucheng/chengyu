import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/qq/qq_login_provider.dart';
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

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('推荐源面板显示 QQ 音乐与账号入口，在线推荐设置页显示 QQ 账号区块', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('local');
    addTearDown(store.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [
        QqLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
        ),
      ],
    );
    addTearDown(login.dispose);
    await login.init();
    final session = MusicPlaybackSession(
      engine: FakeMusicPlaybackEngine(),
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
    expect(find.text('QQ 音乐').hitTestable(), findsOneWidget);
    expect(find.text('未登录').hitTestable(), findsNothing);
    await tester.tap(find.text('登录可选'));
    await tester.pumpAndSettle();
    expect(find.text('QQ 音乐').hitTestable(), findsOneWidget);
    expect(find.text('未登录').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final settingsStore = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await settingsStore.init();
    addTearDown(settingsStore.dispose);
    await _pump(
      tester,
      MusicRecommendationSettingsPage(
        store: settingsStore,
        platformLogin: login,
        qqIdentityStore: MemoryQqIdentityStore(),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-source-qq')));
    await tester.pumpAndSettle();
    expect(find.text('当前使用：QQ 音乐'), findsOneWidget);
    expect(
      find.text('无需登录即可播放免费歌曲与试听片段；登录后可播放账号权益内完整歌曲并同步收藏与歌单。'),
      findsOneWidget,
    );
    expect(find.text('QQ 音乐账号（可选）'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-feed-qq-account-status')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('music-feed-qq-login')), findsOneWidget);
  });

  testWidgets('平台登录管理音乐 Tab 展示 QQ 音乐登录卡', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [
        QqLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
        ),
      ],
    );
    addTearDown(login.dispose);
    await login.init();
    await _pump(tester, PlatformLoginPage(controller: login, settings: store));
    expect(
      find.byKey(const ValueKey('platform-login-panel-qq')),
      findsOneWidget,
    );
    expect(find.text('QQ 音乐'), findsOneWidget);
    await tester.tap(find.text('音乐').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-qq')),
      findsOneWidget,
    );
  });
}
