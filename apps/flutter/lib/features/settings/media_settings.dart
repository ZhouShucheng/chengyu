import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/music_cache/music_cache_types.dart';
import '../../capabilities/parse/parse_types.dart';
import '../../capabilities/vault/vault.dart';
import '../platform_login/platform_login_controller.dart';

/// 解析相关设置：画质、文件名模板、第三方兜底，以及供平台登录管理页使用的
/// 平台 Cookie。
///
/// 普通字段写 `<support>/media-settings.json`；Cookie 与第三方密钥只进
/// `CredentialVault`（Android Keystore），不写明文文件。
class MediaSettings {
  const MediaSettings({
    this.maxHeight,
    this.videoTemplate = '',
    this.imagesTemplate = '',
    this.liveTemplate = '',
    this.thirdPartyEnabled = false,
    this.thirdPartyUrl = '',
    this.thirdPartyKey = '',
    this.musicFeedSource = 'local',
    this.musicFeedEnabled = false,
    this.musicFeedUrl = '',
    this.musicFeedToken = '',
    this.youtubeSignUrl = '',
    this.youtubeSignToken = '',
    this.cookies = const {},
    this.downloadConcurrency = 2,
    this.downloadFolder = defaultDownloadFolder,
    this.recentLimit = 500,
    this.onlineCacheLimit = 100,
    this.cacheFolder = defaultMusicCacheFolder,
  });

  /// 主视频短边上限；null 表示取平台最高档。
  final int? maxHeight;
  final String videoTemplate;
  final String imagesTemplate;
  final String liveTemplate;
  final bool thirdPartyEnabled;
  final String thirdPartyUrl;
  final String thirdPartyKey;

  /// 推荐音源：当前来源 id（默认本地音乐 + 已下载音频）+ 自定义授权源配置。
  /// 普通字段写 JSON，访问 Token 只存保险库。
  final String musicFeedSource;
  final bool musicFeedEnabled;
  final String musicFeedUrl;
  final String musicFeedToken;

  /// YouTube 签名服务：补上客户端无法计算的 `n` 签名（纯计算，不上传 Cookie）。
  final String youtubeSignUrl;
  final String youtubeSignToken;
  final Map<String, String> cookies;

  /// 签名服务可用：地址与 Token 都填好。
  bool get hasYoutubeSign =>
      youtubeSignUrl.trim().isNotEmpty && youtubeSignToken.trim().isNotEmpty;

  /// 同时执行的下载任务数（1–4）；默认 2。
  final int downloadConcurrency;

  /// 媒体下载目录（存储内的相对文件夹名）；默认 `chengyu`。
  final String downloadFolder;

  /// 最近播放最多记录多少首（0 表示关闭）；默认 500。
  final int recentLimit;

  /// 在线缓存最多保存多少首（0 表示关闭）；默认 100。
  final int onlineCacheLimit;

  /// 在线缓存目录（公共 Download 下的相对路径）；默认 `chengyu/Cache`。
  final String cacheFolder;

  bool get hasMusicFeed =>
      musicFeedEnabled &&
      musicFeedUrl.trim().isNotEmpty &&
      musicFeedToken.trim().isNotEmpty;

  bool get hasCustomTemplates =>
      videoTemplate.trim().isNotEmpty ||
      imagesTemplate.trim().isNotEmpty ||
      liveTemplate.trim().isNotEmpty;

  MediaSettings copyWith({
    Object? maxHeight = _unset,
    String? videoTemplate,
    String? imagesTemplate,
    String? liveTemplate,
    bool? thirdPartyEnabled,
    String? thirdPartyUrl,
    String? thirdPartyKey,
    String? musicFeedSource,
    bool? musicFeedEnabled,
    String? musicFeedUrl,
    String? musicFeedToken,
    String? youtubeSignUrl,
    String? youtubeSignToken,
    Map<String, String>? cookies,
    int? downloadConcurrency,
    String? downloadFolder,
    int? recentLimit,
    int? onlineCacheLimit,
    String? cacheFolder,
  }) {
    return MediaSettings(
      maxHeight: identical(maxHeight, _unset)
          ? this.maxHeight
          : maxHeight as int?,
      videoTemplate: videoTemplate ?? this.videoTemplate,
      imagesTemplate: imagesTemplate ?? this.imagesTemplate,
      liveTemplate: liveTemplate ?? this.liveTemplate,
      thirdPartyEnabled: thirdPartyEnabled ?? this.thirdPartyEnabled,
      thirdPartyUrl: thirdPartyUrl ?? this.thirdPartyUrl,
      thirdPartyKey: thirdPartyKey ?? this.thirdPartyKey,
      musicFeedSource: musicFeedSource ?? this.musicFeedSource,
      musicFeedEnabled: musicFeedEnabled ?? this.musicFeedEnabled,
      musicFeedUrl: musicFeedUrl ?? this.musicFeedUrl,
      musicFeedToken: musicFeedToken ?? this.musicFeedToken,
      youtubeSignUrl: youtubeSignUrl ?? this.youtubeSignUrl,
      youtubeSignToken: youtubeSignToken ?? this.youtubeSignToken,
      cookies: cookies ?? this.cookies,
      downloadConcurrency: downloadConcurrency ?? this.downloadConcurrency,
      downloadFolder: downloadFolder ?? this.downloadFolder,
      recentLimit: recentLimit ?? this.recentLimit,
      onlineCacheLimit: onlineCacheLimit ?? this.onlineCacheLimit,
      cacheFolder: cacheFolder ?? this.cacheFolder,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    if (maxHeight != null) 'maxHeight': maxHeight,
    if (videoTemplate.trim().isNotEmpty) 'videoTemplate': videoTemplate,
    if (imagesTemplate.trim().isNotEmpty) 'imagesTemplate': imagesTemplate,
    if (liveTemplate.trim().isNotEmpty) 'liveTemplate': liveTemplate,
    'thirdPartyEnabled': thirdPartyEnabled,
    if (thirdPartyUrl.isNotEmpty) 'thirdPartyUrl': thirdPartyUrl,
    'musicFeedSource': musicFeedSource,
    'musicFeedEnabled': musicFeedEnabled,
    if (musicFeedUrl.trim().isNotEmpty) 'musicFeedUrl': musicFeedUrl.trim(),
    if (youtubeSignUrl.trim().isNotEmpty)
      'youtubeSignUrl': youtubeSignUrl.trim(),
    'downloadConcurrency': downloadConcurrency,
    'downloadFolder': downloadFolder,
    'recentLimit': recentLimit,
    'onlineCacheLimit': onlineCacheLimit,
    'cacheFolder': cacheFolder,
  };

  factory MediaSettings.fromJson(Map<String, dynamic> json) {
    final savedFolder = json['downloadFolder'] is String
        ? normalizeDownloadFolder(json['downloadFolder'] as String)
        : defaultDownloadFolder;
    final rawCacheFolder = json['cacheFolder'];
    final cacheFolder = rawCacheFolder is String
        ? normalizeMusicCacheFolder(rawCacheFolder) ?? defaultMusicCacheFolder
        : defaultMusicCacheFolder;
    final rawMusicFeedSource = json['musicFeedSource'];
    final legacyCustomSource =
        json['musicFeedEnabled'] == true &&
        '${json['musicFeedUrl'] ?? ''}'.trim().isNotEmpty;
    return MediaSettings(
      maxHeight: (json['maxHeight'] as num?)?.toInt(),
      videoTemplate: '${json['videoTemplate'] ?? ''}',
      imagesTemplate: '${json['imagesTemplate'] ?? ''}',
      liveTemplate: '${json['liveTemplate'] ?? ''}',
      thirdPartyEnabled: json['thirdPartyEnabled'] == true,
      thirdPartyUrl: '${json['thirdPartyUrl'] ?? ''}',
      musicFeedSource:
          rawMusicFeedSource is String && rawMusicFeedSource.trim().isNotEmpty
          ? rawMusicFeedSource.trim()
          : legacyCustomSource
          ? 'custom'
          : 'local',
      musicFeedEnabled: json['musicFeedEnabled'] == true,
      musicFeedUrl: '${json['musicFeedUrl'] ?? ''}',
      youtubeSignUrl: '${json['youtubeSignUrl'] ?? ''}',
      downloadConcurrency: ((json['downloadConcurrency'] as num?)?.toInt() ?? 2)
          .clamp(1, 4),
      downloadFolder: savedFolder,
      recentLimit: ((json['recentLimit'] as num?)?.toInt() ?? 500).clamp(
        0,
        9999,
      ),
      onlineCacheLimit: ((json['onlineCacheLimit'] as num?)?.toInt() ?? 100)
          .clamp(0, 9999),
      cacheFolder: cacheFolder,
    );
  }

  /// 注入 Dart 解析引擎的主机配置。
  ParseHostConfig hostConfig() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final credentials = <String, Map<String, dynamic>>{
      for (final entry in cookies.entries)
        if (entry.value.trim().isNotEmpty)
          entry.key: {
            'cookie': entry.value.trim(),
            'updatedAt': now,
            'source': 'file',
          },
    };
    final thirdParty =
        thirdPartyEnabled &&
            thirdPartyUrl.trim().isNotEmpty &&
            thirdPartyKey.trim().isNotEmpty
        ? {
            'enabled': true,
            'baseUrl': thirdPartyUrl.trim(),
            'apiKey': thirdPartyKey.trim(),
          }
        : null;
    return ParseHostConfig(credentials: credentials, thirdParty: thirdParty);
  }

  /// 传给解析引擎的文件名模板；没自定义时不传，使用默认模板。
  Map<String, String> templates() => {
    if (videoTemplate.trim().isNotEmpty) 'video': videoTemplate.trim(),
    if (imagesTemplate.trim().isNotEmpty) 'images': imagesTemplate.trim(),
    if (liveTemplate.trim().isNotEmpty) 'live': liveTemplate.trim(),
  };
}

const _unset = Object();

abstract interface class MediaSettingsSink {
  Future<MediaSettings> load();
  Future<void> save(MediaSettings settings);
}

/// `<support>/media-settings.json`：只存非敏感设置。
class JsonMediaSettingsSink implements MediaSettingsSink {
  JsonMediaSettingsSink(this.files);

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/media-settings.json';

  @override
  Future<MediaSettings> load() async {
    try {
      final text = await files.readText(await _filePath());
      if (text == null || text.isEmpty) return const MediaSettings();
      final decoded = jsonDecode(text);
      if (decoded is! Map) return const MediaSettings();
      return MediaSettings.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return const MediaSettings();
    }
  }

  @override
  Future<void> save(MediaSettings settings) async {
    try {
      await files.writeText(await _filePath(), jsonEncode(settings.toJson()));
    } catch (_) {
      // 设置写失败不影响解析；内存里的值仍然生效
    }
  }
}

/// 解析设置的运行时状态：读取 / 保存普通字段与凭据。
class MediaSettingsStore extends ChangeNotifier {
  MediaSettingsStore({
    required this.sink,
    required this.vault,
    MediaSettings initial = const MediaSettings(),
  }) : _settings = initial;

  final MediaSettingsSink sink;
  final CredentialVault vault;

  MediaSettings _settings;
  bool _loaded = false;
  bool _disposed = false;
  static const _thirdPartyKey = 'thirdparty';
  static const _musicFeedTokenKey = 'music_feed';
  static const _youtubeSignTokenKey = 'youtube_sign';

  MediaSettings get settings => _settings;

  /// 是否已完成磁盘设置与保险库读取；推荐控制器会等它为 true 后再自动加载。
  bool get loaded => _loaded;
  bool get vaultSupported => vault.supported;

  Future<void> init() async {
    final loaded = await sink.load();
    final secrets = await vault.loadAll();
    if (_disposed) return;
    final cookies = <String, String>{
      for (final entry in secrets.entries)
        if (entry.key != _thirdPartyKey &&
            entry.key != _musicFeedTokenKey &&
            entry.key != _youtubeSignTokenKey &&
            !entry.key.startsWith(platformLoginVaultPrefix) &&
            entry.value.trim().isNotEmpty)
          entry.key: entry.value,
    };
    _settings = loaded.copyWith(
      cookies: cookies,
      thirdPartyKey: secrets[_thirdPartyKey] ?? '',
      musicFeedToken: secrets[_musicFeedTokenKey] ?? '',
      youtubeSignToken: secrets[_youtubeSignTokenKey] ?? '',
    );
    _loaded = true;
    notifyListeners();
  }

  Future<void> setMaxHeight(int? value) async {
    _settings = _settings.copyWith(maxHeight: value);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setTemplates({
    required String video,
    required String images,
    required String live,
  }) async {
    _settings = _settings.copyWith(
      videoTemplate: video,
      imagesTemplate: images,
      liveTemplate: live,
    );
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setDownloadConcurrency(int value) async {
    final next = value.clamp(1, 4);
    if (next == _settings.downloadConcurrency) return;
    _settings = _settings.copyWith(downloadConcurrency: next);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setDownloadFolder(String folder) async {
    final next = normalizeDownloadFolder(folder);
    if (next == _settings.downloadFolder) return;
    _settings = _settings.copyWith(downloadFolder: next);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setRecentLimit(int value) async {
    final next = value.clamp(0, 9999);
    if (next == _settings.recentLimit) return;
    _settings = _settings.copyWith(recentLimit: next);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setOnlineCacheLimit(int value) async {
    final next = value.clamp(0, 9999);
    if (next == _settings.onlineCacheLimit) return;
    _settings = _settings.copyWith(onlineCacheLimit: next);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setCacheFolder(String folder) async {
    final next = normalizeMusicCacheFolder(folder) ?? defaultMusicCacheFolder;
    if (next == _settings.cacheFolder) return;
    _settings = _settings.copyWith(cacheFolder: next);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setThirdParty({
    required bool enabled,
    required String url,
    required String key,
  }) async {
    _settings = _settings.copyWith(
      thirdPartyEnabled: enabled,
      thirdPartyUrl: url,
      thirdPartyKey: key,
    );
    if (key.trim().isNotEmpty) {
      await vault.save(_thirdPartyKey, key.trim());
    } else {
      await vault.remove(_thirdPartyKey);
    }
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setMusicFeedSource(String source) async {
    final next = source.trim().isEmpty ? 'local' : source.trim();
    if (next == _settings.musicFeedSource) return;
    _settings = _settings.copyWith(musicFeedSource: next);
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> setMusicFeed({
    required bool enabled,
    required String url,
    required String token,
    bool keepExistingTokenWhenEmpty = true,
  }) async {
    final trimmedUrl = url.trim();
    final trimmedToken = token.trim();
    final nextToken = trimmedToken.isEmpty && keepExistingTokenWhenEmpty
        ? _settings.musicFeedToken
        : trimmedToken;
    if (trimmedToken.isNotEmpty) {
      await vault.save(_musicFeedTokenKey, trimmedToken);
    } else if (!keepExistingTokenWhenEmpty && trimmedToken.isEmpty) {
      await vault.remove(_musicFeedTokenKey);
    }
    _settings = _settings.copyWith(
      musicFeedEnabled: enabled,
      musicFeedUrl: trimmedUrl,
      musicFeedToken: nextToken,
    );
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> clearMusicFeed() async {
    await vault.remove(_musicFeedTokenKey);
    _settings = _settings.copyWith(
      musicFeedEnabled: false,
      musicFeedUrl: '',
      musicFeedToken: '',
    );
    notifyListeners();
    await sink.save(_settings);
  }

  /// 保存 YouTube 签名服务地址与 Token；Token 只写保险库。
  Future<void> setYoutubeSign({
    required String url,
    required String token,
  }) async {
    final trimmedUrl = url.trim();
    final trimmedToken = token.trim();
    if (trimmedToken.isNotEmpty) {
      await vault.save(_youtubeSignTokenKey, trimmedToken);
    }
    _settings = _settings.copyWith(
      youtubeSignUrl: trimmedUrl,
      youtubeSignToken: trimmedToken.isEmpty
          ? _settings.youtubeSignToken
          : trimmedToken,
    );
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> clearYoutubeSign() async {
    await vault.remove(_youtubeSignTokenKey);
    _settings = _settings.copyWith(youtubeSignUrl: '', youtubeSignToken: '');
    notifyListeners();
    await sink.save(_settings);
  }

  Future<void> saveCookie(String platform, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      await removeCookie(platform);
      return;
    }
    await vault.save(platform, trimmed);
    _settings = _settings.copyWith(
      cookies: {..._settings.cookies, platform: trimmed},
    );
    notifyListeners();
  }

  Future<void> removeCookie(String platform) async {
    await vault.remove(platform);
    final cookies = {..._settings.cookies}..remove(platform);
    _settings = _settings.copyWith(cookies: cookies);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
