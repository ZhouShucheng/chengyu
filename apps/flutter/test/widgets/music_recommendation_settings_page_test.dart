import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';

void main() {
  Future<void> pumpPage(
    WidgetTester tester,
    MediaSettingsStore store,
    FakeMusicFeedTransport transport,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: MusicRecommendationSettingsPage(
            store: store,
            transport: transport,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('在线推荐设置页：保存地址与 Token、测试连接、清除配置', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({
        'items': [fakeFeedItemJson('t1')],
        'nextCursor': null,
        'hasMore': false,
      }),
    );
    await pumpPage(tester, store, transport);
    expect(find.text('当前未启用在线推荐音源'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-feed-test')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('music-feed-url')),
      'https://feed.example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('music-feed-token')),
      'secret-token',
    );
    await tester.tap(find.text('启用在线推荐'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('music-feed-test')));
    await tester.pumpAndSettle();
    expect(find.text('连接成功，已返回 1 首推荐歌曲'), findsOneWidget);
    expect(
      transport.requests.single.headers['Authorization'],
      'Bearer secret-token',
    );

    await tester.tap(find.byKey(const ValueKey('music-feed-save')));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedEnabled, isTrue);
    expect(store.settings.musicFeedUrl, 'https://feed.example.com');
    expect(store.settings.musicFeedToken, 'secret-token');
    expect(find.text('当前已启用在线推荐音源'), findsOneWidget);
    expect(find.text('已保存在线推荐音源，回到音乐页即可上下滑推荐歌曲'), findsOneWidget);
    // Token 保存后清空输入框，不再明文回显。
    final tokenField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('music-feed-token')),
        matching: find.byType(TextField),
      ),
    );
    expect(tokenField.controller?.text, isEmpty);

    await tester.tap(find.byKey(const ValueKey('music-feed-clear')));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedEnabled, isFalse);
    expect(store.settings.musicFeedUrl, isEmpty);
    expect(store.settings.musicFeedToken, isEmpty);
    expect(find.text('已清除在线推荐音源配置'), findsOneWidget);
  });

  testWidgets('在线推荐设置页：拒绝非 HTTPS 地址，测试连接失败显示原因', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({'error': 'unauthorized'}, status: 401),
    );
    await pumpPage(tester, store, transport);

    await tester.enterText(
      find.byKey(const ValueKey('music-feed-url')),
      'http://feed.example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('music-feed-token')),
      'token',
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-test')));
    await tester.pumpAndSettle();
    expect(find.text('服务地址必须使用 HTTPS（本机联调可用 localhost）'), findsOneWidget);
    expect(transport.requests, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('music-feed-url')),
      'https://feed.example.com',
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-test')));
    await tester.pumpAndSettle();
    expect(find.text('鉴权失败，请检查访问 Token'), findsOneWidget);
    expect(transport.requests, hasLength(1));
  });
}
