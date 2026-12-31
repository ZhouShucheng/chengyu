import 'dart:convert';

import 'package:chengyu_app/capabilities/subtitle_online/subtitle_online.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/capabilities/video_remote/video_remote_types.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/video/pages/video_settings_page.dart';
import 'package:chengyu_app/features/video/player/video_extra_panels.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_online_subtitles.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/video_fakes.dart';

class _FakeVault implements CredentialVault {
  final Map<String, String> values = {};

  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => Map<String, String>.of(values);

  @override
  Future<void> save(String platform, String value) async {
    values[platform] = value;
  }

  @override
  Future<void> remove(String platform) async {
    values.remove(platform);
  }
}

class _SearchTransport implements SubtitleHttpTransport {
  final List<SubtitleHttpRequest> requests = [];
  Future<SubtitleHttpResponse> Function(SubtitleHttpRequest request)? handler;

  @override
  Future<SubtitleHttpResponse> send(SubtitleHttpRequest request) async {
    requests.add(request);
    return handler!(request);
  }

  @override
  Future<void> close() async {}
}

void main() {
  Future<void> pumpPage(
    WidgetTester tester, {
    required VideoPrefsController prefs,
    required FakeSubtitleFiles files,
    required CredentialVault vault,
    RemoteVideoCacheController? cache,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: VideoSettingsPage(
              prefs: prefs,
              files: files,
              vault: vault,
              cache: cache,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(TextField),
  );

  testWidgets('播放器设置页：模式 / 后台播放 / 手势设置 / HUD 编排与恢复默认', (tester) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final files = FakeSubtitleFiles();
    final vault = _FakeVault();
    addTearDown(prefs.dispose);
    await pumpPage(tester, prefs: prefs, files: files, vault: vault);

    expect(find.text('播放器'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('video-settings-playback-singleLoop')),
    );
    await tester.pump();
    expect(prefs.playbackMode, VideoPlaybackMode.singleLoop);

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-background')),
    );
    await tester.tap(find.byKey(const ValueKey('video-settings-background')));
    await tester.pump();
    expect(prefs.backgroundPlayback, isTrue);

    await tester.tap(find.byKey(const ValueKey('video-settings-gesture')));
    await tester.pumpAndSettle();
    expect(find.text('手势设置'), findsWidgets);
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-gesture-双击左侧-togglePlay')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-gesture-双击左侧-togglePlay')),
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-gesture-seconds-15')),
    );
    await tester.tap(find.byKey(const ValueKey('video-gesture-seconds-15')));
    await tester.pump();
    expect(prefs.gesture.leftAction, VideoDoubleTapAction.togglePlay);
    expect(prefs.gesture.seekSeconds, 15);
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-gesture-done')),
    );
    await tester.tap(find.byKey(const ValueKey('video-gesture-done')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('video-settings-hud')));
    await tester.pumpAndSettle();
    expect(find.text('HUD 编排'), findsWidgets);
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-hud-move-screenshot')),
    );
    await tester.tap(find.byKey(const ValueKey('video-hud-move-screenshot')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('右上'));
    await tester.pumpAndSettle();
    expect(prefs.hud.topRight, [VideoHudControl.screenshot]);
    await tester.ensureVisible(find.byKey(const ValueKey('video-hud-reset')));
    await tester.tap(find.byKey(const ValueKey('video-hud-reset')));
    await tester.pump();
    expect(prefs.hud, VideoHudArrangement.defaults);
    await tester.ensureVisible(find.byKey(const ValueKey('video-hud-done')));
    await tester.tap(find.byKey(const ValueKey('video-hud-done')));
    await tester.pumpAndSettle();

    prefs.setHud(
      prefs.hud.moveTo(VideoHudControl.screenshot, VideoHudSlot.hidden),
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-hud-reset')),
    );
    await tester.tap(find.byKey(const ValueKey('video-settings-hud-reset')));
    await tester.pump();
    expect(prefs.hud, VideoHudArrangement.defaults);
  });

  testWidgets('在线字幕来源校验 HTTPS、密钥写入保险库，设置备份导出 / 导入 / 重置', (tester) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final files = FakeSubtitleFiles();
    final vault = _FakeVault();
    addTearDown(prefs.dispose);
    await pumpPage(tester, prefs: prefs, files: files, vault: vault);

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-custom-url')),
    );
    await tester.enterText(
      field('video-settings-custom-url'),
      'http://bad.example.com',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-online-save')),
    );
    await tester.tap(find.byKey(const ValueKey('video-settings-online-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('HTTPS'), findsWidgets);
    expect(prefs.onlineSubtitles.customSourceUrl, isEmpty);
    expect(vault.values, isEmpty);

    await tester.enterText(field('video-settings-custom-name'), '我的字幕源');
    await tester.enterText(
      field('video-settings-custom-url'),
      'https://sub.example.com/list',
    );
    await tester.enterText(
      field('video-settings-opensubtitles-key'),
      'api-key',
    );
    await tester.enterText(
      field('video-settings-opensubtitles-token'),
      'token-1',
    );
    await tester.enterText(
      field('video-settings-custom-token'),
      'custom-token',
    );
    await tester.tap(find.byKey(const ValueKey('video-settings-lang-en')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-settings-online-save')));
    await tester.pumpAndSettle();
    expect(prefs.onlineSubtitles.customSourceName, '我的字幕源');
    expect(
      prefs.onlineSubtitles.customSourceUrl,
      'https://sub.example.com/list',
    );
    expect(prefs.onlineSubtitles.preferredLanguage, 'en');
    expect(vault.values[openSubtitlesApiKeySecret], 'api-key');
    expect(vault.values[openSubtitlesTokenSecret], 'token-1');
    expect(vault.values[customSubtitleTokenSecret], 'custom-token');
    expect(find.text('在线字幕设置已保存'), findsOneWidget);

    await tester.enterText(field('video-settings-opensubtitles-key'), '');
    await tester.tap(find.byKey(const ValueKey('video-settings-online-save')));
    await tester.pumpAndSettle();
    expect(vault.values.containsKey(openSubtitlesApiKeySecret), isFalse);

    prefs.setPlaybackMode(VideoPlaybackMode.shuffle);
    prefs.setBackgroundPlayback(true);
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-backup')),
    );
    await tester.tap(find.byKey(const ValueKey('video-settings-backup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-backup-export')));
    await tester.pumpAndSettle();
    expect(files.savedToDownloads, hasLength(1));
    expect(
      files.savedToDownloads.single.name,
      startsWith('chengyu-video-settings-'),
    );
    final backupRaw =
        files.texts['/tmp/video-subtitles/video-settings-backup.json']!;
    expect(backupRaw, contains('"playbackMode": "shuffle"'));
    await tester.tap(find.byKey(const ValueKey('video-backup-done')));
    await tester.pumpAndSettle();

    prefs.setPlaybackMode(VideoPlaybackMode.sequence);
    prefs.setBackgroundPlayback(false);
    await tester.tap(find.byKey(const ValueKey('video-settings-backup')));
    await tester.pumpAndSettle();
    files.pickedFileBytes = utf8.encode(backupRaw);
    await tester.tap(find.byKey(const ValueKey('video-backup-import')));
    await tester.pumpAndSettle();
    expect(prefs.playbackMode, VideoPlaybackMode.shuffle);
    expect(prefs.backgroundPlayback, isTrue);
    expect(find.text('已恢复播放器设置'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-backup-reset')));
    await tester.pumpAndSettle();
    expect(prefs.playbackMode, VideoPlaybackMode.sequence);
    expect(prefs.backgroundPlayback, isFalse);
    expect(find.text('已恢复默认播放器设置'), findsOneWidget);
  });

  testWidgets('在线字幕面板：用户点击后才联网，搜索后下载并挂载到会话', (tester) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final files = FakeSubtitleFiles();
    final vault = _FakeVault()
      ..values[openSubtitlesApiKeySecret] = 'key-1'
      ..values[customSubtitleTokenSecret] = 'tok-1';
    final engine = FakeVideoEngine(supportsTracks: true);
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await collection.load();
    final series = fakeSeries('在线字幕片', index: 0);
    final session = VideoFeedSession(
      engine: engine,
      progress: MemoryVideoProgressStore(),
      collection: collection,
      prefs: prefs,
      resolvePlayback: (
        id,
        episode, {
        String? qualityId,
        void Function(double)? onProgress,
        CancelToken? cancel,
      }) async => VideoFeedPlayback(location: series.episodes[0].location),
    );
    addTearDown(session.dispose);
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    await session.playQueue([series]);
    prefs.setOnlineSubtitles(
      const VideoOnlineSubtitleSettings(
        customSourceName: '自定义源',
        customSourceUrl: 'https://sub.example.com/search',
      ),
    );

    final transport = _SearchTransport();
    transport.handler = (request) async {
      if (request.url == '$openSubtitlesApiBase/download') {
        expect(request.method, 'POST');
        expect(jsonDecode(request.body!), {'file_id': 88});
        return SubtitleHttpResponse(
          status: 200,
          bytes: utf8.encode(
            jsonEncode({'link': 'https://cdn.example.com/88.srt'}),
          ),
        );
      }
      if (request.url.startsWith(openSubtitlesApiBase)) {
        expect(request.headers['Api-Key'], 'key-1');
        return SubtitleHttpResponse(
          status: 200,
          bytes: utf8.encode(
            jsonEncode({
              'data': [
                {
                  'attributes': {
                    'language': 'zh-cn',
                    'release': '在线字幕片.1080p',
                    'download_count': 50,
                    'feature_details': {'title': '在线字幕片', 'year': 2024},
                    'files': [
                      {'file_id': 88, 'file_name': 'show.srt'},
                    ],
                  },
                },
              ],
            }),
          ),
        );
      }
      if (request.url == 'https://cdn.example.com/88.srt') {
        return SubtitleHttpResponse(
          status: 200,
          bytes: utf8.encode('1\n00:00:01,000 --> 00:00:03,000\n下载的字幕\n'),
        );
      }
      if (request.url.startsWith('https://sub.example.com/search')) {
        expect(request.headers['Authorization'], 'Bearer tok-1');
        return SubtitleHttpResponse(
          status: 200,
          bytes: utf8.encode(
            jsonEncode({
              'results': [
                {
                  'id': 'c1',
                  'title': '自定义字幕',
                  'language': 'zh',
                  'file_name': 'custom.ass',
                  'format': 'ass',
                  'url': 'https://sub.example.com/files/custom.ass',
                },
              ],
            }),
          ),
        );
      }
      return const SubtitleHttpResponse(status: 404);
    };
    final service = OnlineSubtitleSearchService(transport: transport);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => PixelButton(
                  key: const ValueKey('open-online'),
                  label: '打开在线字幕',
                  onTap: () => showVideoOnlineSubtitleSearchSheet(
                    context: context,
                    session: session,
                    prefs: prefs,
                    files: files,
                    vault: vault,
                    service: service,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-online')));
    await tester.pumpAndSettle();
    expect(find.text('在线字幕搜索'), findsOneWidget);
    expect(transport.requests, isEmpty);

    await tester.tap(find.byKey(const ValueKey('video-online-search')));
    await tester.pumpAndSettle();
    expect(transport.requests, hasLength(2));
    expect(find.textContaining('找到 1 条'), findsNWidgets(2));
    final result = find.byKey(
      const ValueKey('video-online-result-opensubtitles:88'),
    );
    await tester.ensureVisible(result);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(files.written, hasLength(1));
    expect(
      files.written.values.single,
      utf8.encode('1\n00:00:01,000 --> 00:00:03,000\n下载的字幕\n'),
    );
    expect(session.subtitleTracks.last.external, isTrue);
    expect(session.subtitleTracks.last.selected, isTrue);
    expect(
      engine.controllers.last.externalSubtitles.single['label'],
      'zh-cn · 2024 · show.srt',
    );
    expect(find.textContaining('已挂载字幕'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-online-done')));
    await tester.pumpAndSettle();
  });

  testWidgets('播放器设置页：在线视频缓存上限预设 / 自定义与手动清理', (tester) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final files = FakeSubtitleFiles();
    final vault = _FakeVault();
    final cache = _FakeSettingsVideoCache();
    addTearDown(prefs.dispose);
    addTearDown(cache.dispose);
    await pumpPage(
      tester,
      prefs: prefs,
      files: files,
      vault: vault,
      cache: cache,
    );

    expect(prefs.videoCacheLimitMb, 3072);
    expect(find.text('已用 256 MB · 2 集 · 私有缓存目录，不占下载目录'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-cache-limit-5120')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-settings-cache-limit-5120')),
    );
    await tester.pumpAndSettle();
    expect(prefs.videoCacheLimitMb, 5120);
    expect(cache.maxBytes, 5120 * 1024 * 1024);
    expect(find.text('缓存上限已设为 5 GB'), findsOneWidget);

    await tester.enterText(field('video-settings-cache-input'), '-5');
    await tester.tap(find.byKey(const ValueKey('video-settings-cache-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('之间的整数'), findsOneWidget);

    await tester.enterText(field('video-settings-cache-input'), '2048');
    await tester.tap(find.byKey(const ValueKey('video-settings-cache-save')));
    await tester.pumpAndSettle();
    expect(prefs.videoCacheLimitMb, 2048);
    expect(cache.maxBytes, 2048 * 1024 * 1024);
    expect(find.text('缓存上限已设为 2 GB'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-settings-cache-clear')),
    );
    await tester.tap(find.byKey(const ValueKey('video-settings-cache-clear')));
    await tester.pumpAndSettle();
    expect(find.text('清空视频缓存'), findsOneWidget);
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(cache.totalBytes, 0);
    expect(cache.entries, isEmpty);
    expect(find.text('已清空视频缓存'), findsOneWidget);
  });
}

class _FakeSettingsVideoCache extends RemoteVideoCacheController {
  int _maxBytes = defaultRemoteVideoCacheLimitMb * 1024 * 1024;
  List<RemoteVideoCacheEntry> _entries = [
    const RemoteVideoCacheEntry(
      key: 'k1',
      hash: 'h1',
      title: '剧一',
      cachedBytes: 128 * 1024 * 1024,
    ),
    const RemoteVideoCacheEntry(
      key: 'k2',
      hash: 'h2',
      title: '剧二',
      cachedBytes: 128 * 1024 * 1024,
    ),
  ];

  @override
  bool get supported => true;

  @override
  bool get loaded => true;

  @override
  List<RemoteVideoCacheEntry> get entries => _entries;

  @override
  int get totalBytes =>
      _entries.fold<int>(0, (sum, entry) => sum + entry.cachedBytes);

  @override
  int get maxBytes => _maxBytes;

  @override
  Future<void> load() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> setMaxBytes(int bytes) async {
    _maxBytes = bytes;
    notifyListeners();
  }

  @override
  Future<void> remove(String key) async {
    _entries = _entries.where((e) => e.key != key).toList();
    notifyListeners();
  }

  @override
  Future<void> clear() async {
    _entries = const [];
    notifyListeners();
  }
}
