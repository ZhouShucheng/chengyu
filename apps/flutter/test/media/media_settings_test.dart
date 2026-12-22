import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

void main() {
  test('设置 JSON 只保存非敏感字段，Cookie 进保险库', () async {
    final files = _MemoryFiles();
    final vault = _FakeVault();
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: vault,
    );
    await store.init();

    await store.setMaxHeight(720);
    await store.setTemplates(
      video: '{platform}_{title}',
      images: '{title}_{index}',
      live: '',
    );
    await store.saveCookie('bilibili', 'SESSDATA=secret');
    await store.setThirdParty(
      enabled: true,
      url: 'https://third.example/api',
      key: 'third-secret',
    );

    final json = files.files.values.single;
    expect(json, contains('720'));
    expect(json, contains('{platform}_{title}'));
    expect(json, isNot(contains('SESSDATA')));
    expect(json, isNot(contains('third-secret')));
    expect(vault.values['bilibili'], 'SESSDATA=secret');
    expect(vault.values['thirdparty'], 'third-secret');

    final host = store.settings.hostConfig();
    expect(host.credentials['bilibili']?['cookie'], 'SESSDATA=secret');
    expect(host.thirdParty?['baseUrl'], 'https://third.example/api');
    expect(host.thirdParty?['apiKey'], 'third-secret');

    // 重新读取：普通字段来自 JSON，密钥来自保险库。
    final reloaded = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: vault,
    );
    await reloaded.init();
    expect(reloaded.settings.maxHeight, 720);
    expect(reloaded.settings.videoTemplate, '{platform}_{title}');
    expect(reloaded.settings.cookies['bilibili'], 'SESSDATA=secret');
    expect(reloaded.settings.thirdPartyKey, 'third-secret');

    await reloaded.removeCookie('bilibili');
    expect(reloaded.settings.cookies.containsKey('bilibili'), isFalse);
    expect(vault.values.containsKey('bilibili'), isFalse);
  });

  test('在线推荐音源地址写 JSON，Token 只进保险库且不混入平台 Cookie', () async {
    final files = _MemoryFiles();
    final vault = _FakeVault();
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: vault,
    );
    await store.init();
    await store.setMusicFeed(
      enabled: true,
      url: 'https://feed.example.com',
      token: 'feed-secret',
    );
    final json = files.files.values.single;
    expect(json, contains('https://feed.example.com'));
    expect(json, contains('"musicFeedEnabled":true'));
    expect(json, isNot(contains('feed-secret')));
    expect(vault.values['music_feed'], 'feed-secret');

    final reloaded = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: vault,
    );
    await reloaded.init();
    expect(reloaded.settings.musicFeedEnabled, isTrue);
    expect(reloaded.settings.musicFeedUrl, 'https://feed.example.com');
    expect(reloaded.settings.musicFeedToken, 'feed-secret');
    expect(reloaded.settings.hasMusicFeed, isTrue);
    expect(reloaded.settings.cookies.containsKey('music_feed'), isFalse);

    // 留空 Token 保存时保持已保存的 Token。
    await reloaded.setMusicFeed(
      enabled: true,
      url: 'https://feed.example.com',
      token: '',
    );
    expect(reloaded.settings.musicFeedToken, 'feed-secret');

    await reloaded.clearMusicFeed();
    expect(reloaded.settings.musicFeedEnabled, isFalse);
    expect(reloaded.settings.musicFeedUrl, isEmpty);
    expect(reloaded.settings.hasMusicFeed, isFalse);
    expect(vault.values.containsKey('music_feed'), isFalse);
    expect(files.files.values.single, isNot(contains('feed-secret')));

    store.dispose();
    reloaded.dispose();
  });

  test('推荐来源默认本地，可持久化切换，旧版已配置自定义源自动迁移', () async {
    expect(const MediaSettings().musicFeedSource, 'local');
    expect(
      MediaSettings.fromJson({
        'musicFeedEnabled': true,
        'musicFeedUrl': 'https://feed.example.com',
      }).musicFeedSource,
      'custom',
    );
    expect(MediaSettings.fromJson({}).musicFeedSource, 'local');
    expect(
      MediaSettings.fromJson({'musicFeedSource': 'local'}).musicFeedSource,
      'local',
    );
    expect(
      MediaSettings.fromJson({
        'musicFeedSource': 'soda',
        'musicFeedEnabled': true,
        'musicFeedUrl': 'https://feed.example.com',
      }).musicFeedSource,
      'soda',
    );

    final files = _MemoryFiles();
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: _FakeVault(),
    );
    await store.init();
    await store.setMusicFeedSource('custom');
    expect(store.settings.musicFeedSource, 'custom');
    expect(files.files.values.single, contains('"musicFeedSource":"custom"'));

    final reloaded = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: _FakeVault(),
    );
    await reloaded.init();
    expect(reloaded.settings.musicFeedSource, 'custom');
    expect(reloaded.loaded, isTrue);
    await reloaded.setMusicFeedSource('soda');
    expect(reloaded.settings.musicFeedSource, 'soda');
    await reloaded.setMusicFeedSource('');
    expect(reloaded.settings.musicFeedSource, 'local');
    store.dispose();
    reloaded.dispose();
  });

  test('音乐设置默认 500 / 100 与 chengyu/Cache，可持久化并校验范围', () async {
    const defaults = MediaSettings();
    expect(defaults.recentLimit, 500);
    expect(defaults.onlineCacheLimit, 100);
    expect(defaults.cacheFolder, 'chengyu/Cache');

    final files = _MemoryFiles();
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: _FakeVault(),
    );
    await store.init();
    await store.setRecentLimit(1200);
    await store.setOnlineCacheLimit(35);
    await store.setCacheFolder('music/Cache');
    expect(store.settings.recentLimit, 1200);
    expect(store.settings.onlineCacheLimit, 35);
    expect(store.settings.cacheFolder, 'music/Cache');

    await store.setRecentLimit(-5);
    await store.setOnlineCacheLimit(99999);
    expect(store.settings.recentLimit, 0);
    expect(store.settings.onlineCacheLimit, 9999);

    final reloaded = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: _FakeVault(),
    );
    await reloaded.init();
    expect(reloaded.settings.recentLimit, 0);
    expect(reloaded.settings.onlineCacheLimit, 9999);
    expect(reloaded.settings.cacheFolder, 'music/Cache');

    // 损坏 / 非法缓存目录回退默认。
    expect(
      MediaSettings.fromJson({'cacheFolder': '../escape'}).cacheFolder,
      'chengyu/Cache',
    );
    expect(
      MediaSettings.fromJson({'cacheFolder': '/abs/path'}).cacheFolder,
      'chengyu/Cache',
    );
    store.dispose();
    reloaded.dispose();
  });

  test('下载目录默认 chengyu，可自定义并持久化，拒绝路径逃逸', () async {
    const defaults = MediaSettings();
    expect(defaults.downloadFolder, defaultDownloadFolder);
    final storage = createDownloadStorage();
    expect(storage.displayPath(defaults.downloadFolder), 'Download/chengyu/');
    expect(normalizeDownloadFolder(' 我的视频/抖音 '), '我的视频/抖音');
    expect(normalizeDownloadFolder(''), '');
    expect(normalizeDownloadFolder('../外面'), defaultDownloadFolder);
    expect(storage.displayPath(''), 'Download/');

    final files = _MemoryFiles();
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: _FakeVault(),
    );
    await store.init();
    await store.setDownloadFolder('我的视频/抖音');
    expect(store.settings.downloadFolder, '我的视频/抖音');
    expect(files.files.values.single, contains('我的视频/抖音'));

    final reloaded = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: _FakeVault(),
    );
    await reloaded.init();
    expect(reloaded.settings.downloadFolder, '我的视频/抖音');
  });

  test('下载目录读取自定义值，缺省回退 chengyu', () {
    expect(
      MediaSettings.fromJson({'downloadFolder': '我的视频/抖音'}).downloadFolder,
      '我的视频/抖音',
    );
    expect(MediaSettings.fromJson({}).downloadFolder, defaultDownloadFolder);
  });

  test('模板为空时不传给解析引擎', () {
    const settings = MediaSettings();
    expect(settings.hasCustomTemplates, isFalse);
    expect(settings.templates(), isEmpty);
    expect(settings.hostConfig().thirdParty, isNull);
    expect(settings.hostConfig().credentials, isEmpty);
  });
}

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/settings';

  @override
  Future<String> downloadsDir() async => '/tmp/settings/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}

class _FakeVault implements CredentialVault {
  final Map<String, String> values = {};

  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => Map.of(values);

  @override
  Future<void> save(String platform, String value) async {
    values[platform] = value;
  }

  @override
  Future<void> remove(String platform) async {
    values.remove(platform);
  }
}
