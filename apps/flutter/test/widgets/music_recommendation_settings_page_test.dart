import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/soda_fixtures.dart';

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

  testWidgets('在线推荐设置页：默认本地，切换汽水公开源可测试，切换自定义源后保存 / 测试 / 清除', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/platform/client/token/get/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('car_client_token.json'),
        );
      }
      if (uri.path.endsWith('/platform/feed/song-tab/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('car_feed.json'),
        );
      }
      if (uri.path.endsWith('/luna/discover')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('discover.json'),
        );
      }
      if (uri.path.endsWith('/luna/feed/radio/tracks')) {
        final body = jsonDecode(request.body!) as Map<String, dynamic>;
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('radio_${body['radio_id']}.json'),
        );
      }
      if (uri.path.endsWith('/luna/playlist/detail')) {
        final body = jsonDecode(request.body!) as Map<String, dynamic>;
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('playlist_${body['playlist_id']}.json'),
        );
      }
      if (request.url.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
        );
      }
      if (request.url.contains('/discover/mix')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      return fakeFeedJson({
        'items': [fakeFeedItemJson('t1')],
        'nextCursor': null,
        'hasMore': false,
      });
    });
    await pumpPage(tester, store, transport);
    expect(find.text('当前使用：本地'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-feed-url')), findsNothing);
    expect(find.byKey(const ValueKey('music-feed-test')), findsNothing);

    // 内置汽水公开源无需配置即可测试连接，默认读取车机官方推荐流（匿名 client_token）。
    await tester.tap(find.byKey(const ValueKey('music-feed-source-soda')));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedSource, 'soda');
    expect(find.byKey(const ValueKey('music-feed-test')), findsOneWidget);
    expect(find.text('默认加载官方推荐流；登录后按账号推荐，未登录也可匿名使用。'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-feed-test')));
    await tester.pumpAndSettle();
    expect(find.text('连接成功，已返回 1 首推荐歌曲'), findsOneWidget);
    expect(transport.requests, hasLength(2));
    expect(
      transport.requests.first.url,
      contains('/platform/client/token/get/'),
    );
    expect(
      transport.requests.first.headers['User-Agent'],
      'LunaOpenSDK/1.0.10',
    );
    expect(transport.requests.last.url, contains('/platform/feed/song-tab/'));
    expect(transport.requests.last.headers['access-token'], 'clt.test.token');
    for (final request in transport.requests) {
      for (final key in request.headers.keys) {
        expect(key.toLowerCase(), isNot('cookie'));
      }
    }

    // 切换到自定义授权音源后出现地址 / Token 表单。
    await tester.tap(find.byKey(const ValueKey('music-feed-source-custom')));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedSource, 'custom');
    expect(find.text('当前来源：自定义授权音源（未配置完整）'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-feed-url')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('music-feed-url')),
      'https://feed.example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('music-feed-token')),
      'secret-token',
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-enabled')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('music-feed-test')));
    await tester.pumpAndSettle();
    expect(find.text('连接成功，已返回 1 首推荐歌曲'), findsOneWidget);
    expect(
      transport.requests.last.headers['Authorization'],
      'Bearer secret-token',
    );

    await tester.tap(find.byKey(const ValueKey('music-feed-save')));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedEnabled, isTrue);
    expect(store.settings.musicFeedUrl, 'https://feed.example.com');
    expect(store.settings.musicFeedToken, 'secret-token');
    expect(find.text('当前使用：自定义授权音源'), findsOneWidget);
    expect(find.text('已保存自定义授权音源'), findsOneWidget);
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
    expect(store.settings.musicFeedSource, 'local');
    expect(find.text('当前使用：本地'), findsOneWidget);
    expect(find.text('已清除自定义授权音源配置'), findsOneWidget);
  });

  testWidgets('在线推荐设置页：自定义源拒绝非 HTTPS 地址，测试连接失败显示原因', (tester) async {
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
    await tester.tap(find.byKey(const ValueKey('music-feed-source-custom')));
    await tester.pumpAndSettle();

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

  testWidgets('在线推荐设置页：网易云音乐无需登录可测试连接，登录后可同步收藏与歌单', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    String fixture(String name) =>
        File('test/fixtures/music_feed/netease/$name').readAsStringSync();
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/v3/discovery/recommend/songs')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: fixture('daily_songs.json'),
        );
      }
      if (uri.path.endsWith('/api/personalized/newsong')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: fixture('new_songs.json'),
        );
      }
      if (uri.path.endsWith('/api/v6/playlist/detail')) {
        return MusicFeedHttpResponse(status: 200, body: fixture('chart.json'));
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    await pumpPage(tester, store, transport);
    await tester.tap(find.byKey(const ValueKey('music-feed-source-netease')));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedSource, 'netease');
    expect(find.text('当前使用：网易云音乐'), findsOneWidget);
    expect(
      find.text('无需登录即可播放免费歌曲与试听片段；登录后可播放账号权益内完整歌曲并同步收藏与歌单。'),
      findsOneWidget,
    );
    expect(find.text('网易云音乐账号（可选）'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-feed-netease-login')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('music-feed-test')));
    await tester.pumpAndSettle();
    expect(find.text('连接成功，已返回 1 首推荐歌曲'), findsOneWidget);
    expect(transport.requests, hasLength(3));
    for (final request in transport.requests) {
      expect(request.headers.containsKey('Cookie'), isFalse);
    }
  });
}
