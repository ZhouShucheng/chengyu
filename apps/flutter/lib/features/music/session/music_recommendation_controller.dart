import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../capabilities/music_feed/music_feed.dart';
import '../../platform_login/platform_login_controller.dart';
import '../../settings/media_settings.dart';
import 'music_lyrics.dart';
import 'music_online_cache_controller.dart';
import 'music_session.dart';
import 'music_track.dart';

enum MusicRecommendationStatus { idle, loading, ready, error }

/// 创建推荐音源的注入点：测试可返回固定样本 source，生产使用注册表。
typedef MusicFeedSourceBuilder = MusicFeedSource Function(
  MusicFeedSourceInfo descriptor,
  MediaSettings settings,
);

const _initialFeedBatch = 9;
const _refillFeedBatch = 6;

/// 在线推荐流控制器：通过 [MusicFeedSource] 按滑动窗口分批拉取推荐、在播放时
/// 解析 / 刷新播放地址，并把结果交给 [MusicPlaybackSession] 作为当前队列。
///
/// 仿汽水推荐流（本地 / 汽水 / 自定义）首次取 9 首，当前曲滑到倒数第三首时
/// 再取 6 首追加到队尾；向上滑会从当前播放列表移走当前曲，向下滑把历史曲目
/// 重新放回当前播放列表第一位。推荐歌曲只保留在内存会话中（不写最近播放 /
/// 会话快照 / 已下载历史）；本地源保留进度与最近播放，但不写会话快照。
class MusicRecommendationController extends ChangeNotifier {
  MusicRecommendationController({
    required this.session,
    this.normalSession,
    required this.settings,
    this.sourceFactory,
    this.localSource,
    this.sodaIdentityStore,
    this.qqIdentityStore,
    this.neteaseIdentityStore,
    this.bilibiliIdentityStore,
    this.youtubeIdentityStore,
    this.platformLogin,
    this.shouldAutoPlay,
    this.onlineCache,
  }) {
    _lastObservedSource = settings.settings.musicFeedSource;
    _settingsWasReady = settings.loaded;
    settings.addListener(_onSettingsChanged);
    platformLogin?.addListener(_onPlatformLoginChanged);
    session.addListener(_onSessionChanged);
    normalSession?.addListener(_onNormalSessionChanged);
    onlineCache?.addListener(_onOnlineCacheChanged);
    session.refreshRemoteTrack = refreshTrack;
  }

  final MusicPlaybackSession session;

  /// 普通播放器会话：播放缓存 / 账号库在线曲目时也触发歌词读取。
  final MusicPlaybackSession? normalSession;
  final MediaSettingsStore settings;
  final MusicFeedSourceBuilder? sourceFactory;
  final LocalMusicFeedSource? localSource;
  final SodaIdentityStore? sodaIdentityStore;
  final QqIdentityStore? qqIdentityStore;
  final NeteaseIdentityStore? neteaseIdentityStore;
  final BilibiliIdentityStore? bilibiliIdentityStore;
  final YoutubeIdentityStore? youtubeIdentityStore;
  final PlatformLoginController? platformLogin;

  /// 在线缓存控制器：用于优先读取已缓存歌词，并在离线时使用缓存歌词。
  final MusicOnlineCacheController? onlineCache;

  /// 自动加载推荐流时是否自动播放；返回 false 时只加载暂停态（普通播放器有歌时不抢播）。
  final bool Function()? shouldAutoPlay;

  MusicRecommendationStatus _status = MusicRecommendationStatus.idle;
  String? _error;
  String? _moreError;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _cursor;
  int _generation = 0;
  int? _preparingGeneration;
  bool _disposed = false;
  final List<String> _seenIds = [];
  final Set<String> _seenIdSet = {};
  List<MusicFeedLocalItem> _localCatalog = const [];
  String? _localPrefetchKey;

  MusicFeedSource? _activeSource;
  late String _lastObservedSource;
  bool _settingsWasReady = false;
  bool _switchingSource = false;

  /// 当前会话内按音源 + 曲目 id 缓存的歌词状态（仅内存，不落盘）。
  final Map<String, MusicLyricsState> _lyrics = {};
  final Map<String, MusicFeedSource> _lyricsSources = {};
  int _lyricsGeneration = 0;

  MusicRecommendationStatus get status => _status;

  bool get loading => _status == MusicRecommendationStatus.loading;

  String? get error => _error;

  String? get moreError => _moreError;

  bool get loadingMore => _loadingMore;

  bool get hasMore => _hasMore;

  /// 设置（含磁盘保存的来源）是否已读取完成；未完成前不自动加载。
  bool get ready => settings.loaded;

  /// 当前选中的来源是否为本地（本地音乐库 + 已下载音频）。
  bool get isLocalSource =>
      currentSourceInfo.id == MusicFeedRegistry.localSourceInfo.id;

  /// 当前会话是否正在播放当前来源的仿汽水推荐流队列。
  bool get active {
    final track = session.currentTrack;
    if (track == null || !session.isFeedQueue) return false;
    if (isLocalSource) return !track.isRemote;
    return track.isRemote && session.isRecommendationQueue;
  }

  /// 当前选中的音源是否可用：本地与内置汽水源始终可用，自定义源需要配置完整。
  bool get configured {
    final descriptor = MusicFeedRegistry.descriptor(
      settings.settings.musicFeedSource,
    );
    return !descriptor.requiresConfig || settings.settings.hasMusicFeed;
  }

  MusicFeedSourceInfo get currentSourceInfo =>
      MusicFeedRegistry.descriptor(settings.settings.musicFeedSource);

  /// 该曲目所属音源是否支持公开歌词。
  bool supportsLyricsFor(MusicTrack? track) {
    final remote = track?.remote;
    if (remote == null) return false;
    return MusicFeedRegistry.descriptor(remote.sourceId).supportsLyrics;
  }

  /// 当前会话内该曲目的歌词状态；未开始加载时为 idle。
  /// 已缓存的在线曲目优先返回缓存目录里的歌词。
  MusicLyricsState lyricsFor(MusicTrack? track) {
    final remote = track?.remote;
    if (remote == null) return const MusicLyricsState.idle();
    final offline = onlineCache?.cachedLyricsFor(remote);
    if (offline != null) return MusicLyricsState.ready(offline);
    final cached = _lyrics[_lyricsKey(remote)];
    if (cached != null) return cached;
    return const MusicLyricsState.idle();
  }

  String _lyricsKey(RemoteMusicInfo remote) =>
      '${remote.sourceId}:${remote.id}';

  void _clearLyrics() {
    _lyricsGeneration += 1;
    _lyrics.clear();
  }

  Future<void> _maybeLoadLyrics([MusicTrack? target]) async {
    if (_disposed) return;
    final track = target ?? session.currentTrack;
    final remote = track?.remote;
    if (track == null || remote == null) return;
    if (!supportsLyricsFor(track)) return;
    final key = _lyricsKey(remote);
    final cachedLyrics = onlineCache?.cachedLyricsFor(remote);
    if (cachedLyrics != null) {
      final existing = _lyrics[key];
      if (existing?.status != MusicLyricsStatus.ready ||
          !identical(existing?.lyrics, cachedLyrics)) {
        _lyrics[key] = MusicLyricsState.ready(cachedLyrics);
        notifyListeners();
      }
      return;
    }
    if (_lyrics.containsKey(key)) return;
    final generation = _lyricsGeneration;
    final source = _lyricsSourceFor(remote.sourceId);
    if (source is! MusicFeedLyricsSource) {
      _lyrics[key] = const MusicLyricsState.empty();
      notifyListeners();
      return;
    }
    final lyricsSource = source as MusicFeedLyricsSource;
    _lyrics[key] = const MusicLyricsState.loading();
    notifyListeners();
    try {
      final lyrics = await lyricsSource.fetchLyrics(remote.id);
      if (_disposed || generation != _lyricsGeneration) return;
      _lyrics[key] = lyrics == null || lyrics.lines.isEmpty
          ? const MusicLyricsState.empty()
          : MusicLyricsState.ready(lyrics);
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _lyricsGeneration) return;
      _lyrics[key] = MusicLyricsState.error(failure.message);
    } catch (_) {
      if (_disposed || generation != _lyricsGeneration) return;
      _lyrics[key] = const MusicLyricsState.error('歌词加载失败，请稍后重试');
    } finally {
      if (!_disposed && generation == _lyricsGeneration) notifyListeners();
    }
  }

  MusicFeedSource _lyricsSourceFor(String sourceId) {
    final active = _activeSource;
    if (active != null && active.info.id == sourceId) return active;
    final existing = _lyricsSources[sourceId];
    if (existing != null) return existing;
    final descriptor = MusicFeedRegistry.descriptor(sourceId);
    final created = _createSource(descriptor, settings.settings);
    _lyricsSources[sourceId] = created;
    return created;
  }

  /// 重新加载当前曲目的歌词（例如网络失败后点按重试）。
  Future<void> retryLyrics(MusicTrack track) async {
    if (_disposed) return;
    final remote = track.remote;
    if (remote == null || !supportsLyricsFor(track)) return;
    _lyrics.remove(_lyricsKey(remote));
    notifyListeners();
    await _maybeLoadLyrics(track);
  }

  void _onPlatformLoginChanged() {
    if (_disposed) return;
    notifyListeners();
  }

  void _onSettingsChanged() {
    if (_disposed) return;
    final wasReady = _settingsWasReady;
    _settingsWasReady = settings.loaded;
    final nextSource = settings.settings.musicFeedSource;
    final sourceChanged = wasReady && nextSource != _lastObservedSource;
    _lastObservedSource = nextSource;
    notifyListeners();
    if (sourceChanged && !_switchingSource && settings.loaded) {
      unawaited(startFresh());
    }
  }

  void _onSessionChanged() {
    if (_disposed) return;
    _maybePrefetch();
    unawaited(_maybeLoadLyrics());
  }

  void _onNormalSessionChanged() {
    if (_disposed) return;
    unawaited(_maybeLoadLyrics(normalSession?.currentTrack));
  }

  void _onOnlineCacheChanged() {
    if (_disposed) return;
    notifyListeners();
  }

  MusicFeedSource _createSource(
    MusicFeedSourceInfo descriptor,
    MediaSettings current,
  ) {
    final builder = sourceFactory;
    if (builder != null) return builder(descriptor, current);
    return MusicFeedRegistry.create(
      descriptor.id,
      baseUrl: current.musicFeedUrl,
      token: current.musicFeedToken,
      sodaIdentityStore: sodaIdentityStore,
      sodaCredential: platformLogin?.credentialFor('soda') ?? '',
      qqIdentityStore: qqIdentityStore,
      qqCredential: platformLogin?.credentialFor('qq') ?? '',
      qqCredentialProvider: () => platformLogin?.credentialFor('qq') ?? '',
      neteaseIdentityStore: neteaseIdentityStore,
      neteaseCredential: platformLogin?.credentialFor('netease') ?? '',
      neteaseCredentialProvider: () =>
          platformLogin?.credentialFor('netease') ?? '',
      bilibiliIdentityStore: bilibiliIdentityStore,
      bilibiliCredential: platformLogin?.credentialFor('bilibili') ?? '',
      bilibiliCredentialProvider: () =>
          platformLogin?.credentialFor('bilibili') ?? '',
      youtubeIdentityStore: youtubeIdentityStore,
      youtubeCredential: platformLogin?.credentialFor('youtube') ?? '',
      youtubeCredentialProvider: () =>
          platformLogin?.credentialFor('youtube') ?? '',
      youtubeSignUrl: settings.settings.youtubeSignUrl,
      youtubeSignToken: settings.settings.youtubeSignToken,
    );
  }

  /// 切换推荐源：持久化来源并立即按新来源重新加载队列；重复选择当前来源
  /// 会重新加载（在线源即换一批推荐）。
  Future<void> switchSource(String id) async {
    if (_disposed) return;
    final descriptor = MusicFeedRegistry.descriptor(id);
    if (settings.settings.musicFeedSource != descriptor.id) {
      _switchingSource = true;
      try {
        await settings.setMusicFeedSource(descriptor.id);
      } finally {
        _switchingSource = false;
      }
    }
    if (_disposed) return;
    await startFresh();
  }

  /// 重新开始一批推荐：清空已见记录并替换当前播放队列。
  ///
  /// [autoPlay] 不传时由 [shouldAutoPlay] 决定（没有回调时默认自动播放）。
  Future<void> startFresh({bool? autoPlay}) async {
    if (_disposed || !ready) return;
    final play = autoPlay ?? (shouldAutoPlay?.call() ?? true);
    final generation = ++_generation;
    final current = settings.settings;
    final descriptor = MusicFeedRegistry.descriptor(current.musicFeedSource);
    if (descriptor.id == MusicFeedRegistry.localSourceInfo.id) {
      await _startLocalFresh(generation, autoPlay: play);
      return;
    }
    _localCatalog = const [];
    _localPrefetchKey = null;
    if (descriptor.requiresConfig && !current.hasMusicFeed) {
      _status = MusicRecommendationStatus.error;
      _error = '请先在设置中配置在线推荐音源';
      _moreError = null;
      _loadingMore = false;
      _hasMore = false;
      notifyListeners();
      return;
    }
    final source = _createSource(descriptor, current);
    _status = MusicRecommendationStatus.loading;
    _error = null;
    _moreError = null;
    _loadingMore = false;
    _hasMore = true;
    _cursor = null;
    _seenIds.clear();
    _seenIdSet.clear();
    notifyListeners();

    MusicFeedPage page;
    try {
      page = await source.fetchRecommendations(
        MusicFeedQuery(
          limit: _initialFeedBatch,
          recentTrackIds: _recentTrackIds(),
        ),
      );
    } on MusicFeedException catch (failure) {
      if (!identical(source, _activeSource)) unawaited(source.close());
      if (_disposed || generation != _generation) return;
      _status = MusicRecommendationStatus.error;
      _error = failure.message;
      _hasMore = false;
      notifyListeners();
      return;
    } catch (_) {
      if (!identical(source, _activeSource)) unawaited(source.close());
      if (_disposed || generation != _generation) return;
      _status = MusicRecommendationStatus.error;
      _error = '推荐加载失败，请稍后重试';
      _hasMore = false;
      notifyListeners();
      return;
    }
    if (_disposed || generation != _generation) {
      if (!identical(source, _activeSource)) unawaited(source.close());
      return;
    }

    final tracks = _convertPage(
      page,
      sourceId: descriptor.id,
    ).take(_initialFeedBatch).toList();
    if (tracks.isEmpty) {
      if (!identical(source, _activeSource)) unawaited(source.close());
      _status = MusicRecommendationStatus.error;
      _error = '暂时没有推荐歌曲，请稍后再试';
      _moreError = null;
      _hasMore = false;
      _cursor = null;
      notifyListeners();
      return;
    }
    final previous = _activeSource;
    _activeSource = source;
    if (previous != null && !identical(previous, source)) {
      unawaited(previous.close());
    }
    _cursor = page.nextCursor;
    _hasMore = page.hasMore && page.items.isNotEmpty;
    _status = MusicRecommendationStatus.ready;
    _error = null;
    _moreError = null;
    _clearLyrics();
    notifyListeners();
    _preparingGeneration = generation;
    try {
      await session.playFeedQueue(tracks, autoPlay: play);
    } finally {
      if (_preparingGeneration == generation) _preparingGeneration = null;
    }
    if (_disposed || generation != _generation) return;
    _maybePrefetch();
  }

  Future<void> _startLocalFresh(
    int generation, {
    required bool autoPlay,
  }) async {
    final previous = _activeSource;
    _activeSource = null;
    if (previous != null) unawaited(previous.close());
    _status = MusicRecommendationStatus.loading;
    _error = null;
    _moreError = null;
    _loadingMore = false;
    _hasMore = false;
    _cursor = null;
    _seenIds.clear();
    _seenIdSet.clear();
    _localCatalog = const [];
    _localPrefetchKey = null;
    notifyListeners();

    List<MusicFeedLocalItem> catalog;
    List<MusicFeedLocalItem> items;
    try {
      final source = localSource;
      catalog = source == null
          ? const <MusicFeedLocalItem>[]
          : await source.loadCatalog();
      items = source == null || catalog.isEmpty
          ? const <MusicFeedLocalItem>[]
          : await source.loadBatch(
              catalog: catalog,
              excludeKeys: const <String>{},
              limit: _initialFeedBatch,
            );
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = MusicRecommendationStatus.error;
      _error = '本地推荐加载失败，请稍后重试';
      _hasMore = false;
      notifyListeners();
      if (session.hasTrack &&
          (session.isFeedQueue || session.isRecommendationQueue)) {
        await session.close();
      }
      return;
    }
    if (_disposed || generation != _generation) return;
    _localCatalog = catalog;
    final tracks = _localTracks(items);
    if (tracks.isEmpty) {
      _status = MusicRecommendationStatus.ready;
      _error = null;
      _moreError = null;
      _hasMore = false;
      _cursor = null;
      notifyListeners();
      _clearLyrics();
      if (session.hasTrack &&
          (session.isFeedQueue || session.isRecommendationQueue)) {
        await session.close();
      }
      return;
    }
    _status = MusicRecommendationStatus.ready;
    _error = null;
    _moreError = null;
    _hasMore = false;
    _cursor = null;
    _clearLyrics();
    notifyListeners();
    _preparingGeneration = generation;
    try {
      await session.playFeedQueue(tracks, autoPlay: autoPlay);
    } finally {
      if (_preparingGeneration == generation) _preparingGeneration = null;
    }
    if (_disposed || generation != _generation) return;
    _maybePrefetch();
  }

  /// 补下一批推荐并追加到队尾；失败时不打断当前播放，可再次调用重试。
  Future<void> loadMore() async {
    if (_disposed || _loadingMore) return;
    if (_status == MusicRecommendationStatus.loading) return;
    if (!active) return;
    if (isLocalSource) {
      await _loadMoreLocal();
      return;
    }
    if (!_hasMore && _moreError == null) return;
    final generation = _generation;
    final source = _activeSource;
    if (source == null) {
      _moreError = '推荐来源已切换，请重新加载推荐';
      notifyListeners();
      return;
    }
    _loadingMore = true;
    _moreError = null;
    notifyListeners();

    MusicFeedPage page;
    try {
      page = await source.fetchRecommendations(
        MusicFeedQuery(
          cursor: _cursor,
          limit: _refillFeedBatch,
          excludeIds: List<String>.of(_seenIds),
          recentTrackIds: _recentTrackIds(),
        ),
      );
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _loadingMore = false;
      _moreError = failure.message;
      notifyListeners();
      return;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _loadingMore = false;
      _moreError = '推荐加载失败，请稍后重试';
      notifyListeners();
      return;
    }
    if (_disposed || generation != _generation) return;

    final tracks = _convertPage(
      page,
      sourceId: source.info.id,
    ).take(_refillFeedBatch).toList();
    _cursor = page.nextCursor;
    _hasMore = page.hasMore && page.items.isNotEmpty;
    _loadingMore = false;
    _moreError = null;
    if (tracks.isNotEmpty) {
      await session.appendToQueue(tracks, continueIfCompleted: true);
    }
    if (_disposed || generation != _generation) return;
    notifyListeners();
    if (tracks.isNotEmpty) _maybePrefetch();
  }

  Future<void> _loadMoreLocal() async {
    final source = localSource;
    final catalog = _localCatalog;
    if (source == null || catalog.isEmpty) return;
    final generation = _generation;
    _loadingMore = true;
    _moreError = null;
    notifyListeners();
    final activeKeys = session.activeQueue
        .map((track) => track.progressKey)
        .toSet();
    List<MusicFeedLocalItem> items;
    try {
      items = await source.loadBatch(
        catalog: catalog,
        excludeKeys: activeKeys,
        limit: _refillFeedBatch,
      );
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _loadingMore = false;
      _moreError = '本地推荐加载失败，请稍后重试';
      notifyListeners();
      return;
    }
    if (_disposed || generation != _generation) return;
    final tracks = _localTracks(items);
    _loadingMore = false;
    _moreError = null;
    if (tracks.isNotEmpty) {
      await session.appendToQueue(
        tracks,
        continueIfCompleted: true,
        allowActiveDuplicates: catalog.length == 1,
      );
    }
    if (_disposed || generation != _generation) return;
    notifyListeners();
    if (tracks.isNotEmpty) _maybePrefetch();
  }

  Future<void> retryMore() async {
    if (_disposed) return;
    _moreError = null;
    if (isLocalSource) {
      await loadMore();
      return;
    }
    if (!_hasMore) {
      await startFresh(autoPlay: session.playing);
      return;
    }
    await loadMore();
  }

  void _maybePrefetch() {
    if (_disposed ||
        _preparingGeneration != null ||
        !active ||
        _status != MusicRecommendationStatus.ready ||
        _loadingMore) {
      return;
    }
    final remaining = session.activeQueueLength;
    if (remaining <= 0) return;
    if (isLocalSource) {
      // 常规曲库在倒数第三首（剩 3 首）补 6 首；曲库不足 3 首时滑到剩 1 首补歌。
      if (remaining != 3 && remaining != 1) return;
      final key = '${session.index}:${session.queue.length}';
      if (key == _localPrefetchKey) return;
      _localPrefetchKey = key;
      unawaited(loadMore());
      return;
    }
    if (!_hasMore || _moreError != null) return;
    if (remaining > 3) return;
    unawaited(loadMore());
  }

  List<MusicTrack> _localTracks(List<MusicFeedLocalItem> items) => [
    for (final item in items)
      MusicTrack(
        title: item.title,
        location: item.location,
        artist: item.artist,
        album: item.album,
        source: item.source,
        duration: item.duration,
        cover: item.coverUrl,
        filePath: item.filePath,
      ),
  ];

  List<MusicTrack> _convertPage(
    MusicFeedPage page, {
    required String sourceId,
  }) {
    final tracks = <MusicTrack>[];
    for (final item in page.items) {
      if (_seenIdSet.add(item.id)) _seenIds.add(item.id);
      if (_seenIds.length > 200) {
        _seenIds.removeRange(0, _seenIds.length - 200);
      }
      tracks.add(_toTrack(item, sourceId: sourceId));
    }
    return tracks;
  }

  MusicTrack _toTrack(MusicFeedItem item, {required String sourceId}) =>
      MusicTrack(
        title: item.title,
        artist: item.artist,
        album: item.album,
        source: item.source ?? '在线推荐',
        duration: item.duration,
        cover: item.coverUrl,
        coverHeaders: item.coverHeaders,
        remote: RemoteMusicInfo(
          id: item.id,
          sourceId: sourceId,
          streamUrl: item.streamUrl,
          album: item.album,
          expiresAt: item.expiresAt,
          headers: item.headers,
          preview: item.preview,
          collected: item.collected,
        ),
      );

  List<String> _recentTrackIds() {
    final ids = <String>[];
    final queue = session.queue;
    final start = session.index < 0 ? 0 : session.index;
    for (var i = start; i < queue.length && ids.length < 20; i += 1) {
      final remote = queue[i].remote;
      if (remote != null && !ids.contains(remote.id)) ids.add(remote.id);
    }
    for (final track in session.recentTracks) {
      if (ids.length >= 20) break;
      final remote = track.remote;
      if (remote != null && !ids.contains(remote.id)) ids.add(remote.id);
    }
    return ids;
  }

  /// 播放时（地址为空 / 过期）或打开失败时向对应音源解析播放地址。
  Future<MusicTrack?> refreshTrack(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null) return null;
    var source = _activeSource;
    if (source == null || source.info.id != remote.sourceId) {
      if (_activeSource != null) {
        throw const MusicFeedException('SOURCE_CHANGED', '推荐来源已切换，请重新加载推荐');
      }
      final descriptor = MusicFeedRegistry.descriptor(remote.sourceId);
      source = _createSource(descriptor, settings.settings);
      _activeSource = source;
    }
    _reportPlaybackFailure(source, remote.streamUrl);
    final playback = await source.resolvePlayback(remote.id);
    return track.copyWith(
      remote: RemoteMusicInfo(
        id: remote.id,
        sourceId: remote.sourceId,
        streamUrl: playback.streamUrl,
        album: remote.album,
        expiresAt: playback.expiresAt,
        headers: playback.headers,
        preview: playback.preview,
        collected: remote.collected,
      ),
    );
  }

  void _reportPlaybackFailure(MusicFeedSource source, String streamUrl) {
    final url = streamUrl.trim();
    if (url.isEmpty) return;
    if (source is MusicFeedPlaybackFeedback) {
      (source as MusicFeedPlaybackFeedback).reportPlaybackFailure(url);
    }
  }

  MusicFeedSource? _libraryPlaybackSource;

  /// 为普通播放器里的在线曲目（例如汽水账号收藏 / 歌单曲目）解析播放地址；
  /// 使用匿名公开播放接口，与推荐流控制器分开缓存音源实例。
  Future<MusicTrack?> resolveLibraryPlayback(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null) return null;
    var source = _libraryPlaybackSource;
    if (source == null || source.info.id != remote.sourceId) {
      final previous = source;
      if (previous != null) unawaited(previous.close());
      final descriptor = MusicFeedRegistry.descriptor(remote.sourceId);
      final current = settings.settings;
      source = _createSource(descriptor, current);
      _libraryPlaybackSource = source;
    }
    _reportPlaybackFailure(source, remote.streamUrl);
    final playback = await source.resolvePlayback(remote.id);
    return track.copyWith(
      remote: RemoteMusicInfo(
        id: remote.id,
        sourceId: remote.sourceId,
        streamUrl: playback.streamUrl,
        album: remote.album,
        expiresAt: playback.expiresAt,
        headers: playback.headers,
        preview: playback.preview,
        collected: remote.collected,
      ),
    );
  }

  /// 为在线缓存主动抓取某个音源的公开歌词；不支持歌词或失败时返回 null。
  Future<MusicFeedLyrics?> fetchLyricsFor(
    String sourceId,
    String trackId,
  ) async {
    final descriptor = MusicFeedRegistry.descriptor(sourceId);
    if (!descriptor.supportsLyrics) return null;
    final source = _lyricsSourceFor(sourceId);
    try {
      if (source is! MusicFeedLyricsSource) return null;
      return await (source as MusicFeedLyricsSource).fetchLyrics(trackId);
    } catch (_) {
      return null;
    }
  }

  /// 推荐歌单能力使用的独立音源实例：列表与详情共用一条连接，和推荐流 /
  /// 账号库播放解析互不影响。
  final Map<String, MusicFeedSource> _playlistSources = {};

  /// 平台公开推荐歌单列表（匿名，不读账号数据）。
  Future<MusicFeedPlaylistPage> fetchRecommendedPlaylists(
    String sourceId, {
    int offset = 0,
    int limit = 20,
  }) =>
      _playlistSourceFor(sourceId).fetchPlaylists(offset: offset, limit: limit);

  /// 平台公开歌单搜索（匿名，搜平台全部公开歌单）。
  Future<MusicFeedPlaylistPage> searchPlaylists(
    String sourceId,
    String query, {
    int offset = 0,
    int limit = 20,
    String? cursor,
  }) =>
      _playlistSourceFor(sourceId)
          .searchPlaylists(query, offset: offset, limit: limit, cursor: cursor);

  /// 平台公开歌单歌曲；QQ 的详情还会带回歌单信息用于补卡片封面。
  Future<MusicFeedPlaylistTrackPage> fetchPlaylistTracks(
    String sourceId,
    String playlistId, {
    int offset = 0,
    int limit = 100,
    String? cursor,
  }) => _playlistSourceFor(sourceId).fetchPlaylistTracks(
    playlistId,
    offset: offset,
    limit: limit,
    cursor: cursor,
  );

  /// 榜单能力使用的独立音源实例：目录与详情共用一条连接，和推荐流 /
  /// 推荐歌单 / 账号库播放解析互不影响。
  final Map<String, MusicFeedSource> _chartSources = {};

  /// 平台公开榜单目录（匿名，不读账号数据）。
  Future<MusicFeedChartPage> fetchCharts(String sourceId) =>
      _chartSourceFor(sourceId).fetchCharts();

  /// 平台公开榜单歌曲。
  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String sourceId,
    String chartId, {
    int offset = 0,
    int limit = 100,
  }) =>
      _chartSourceFor(sourceId)
          .fetchChartTracks(chartId, offset: offset, limit: limit);

  MusicFeedChartSource _chartSourceFor(String sourceId) {
    final existing = _chartSources[sourceId];
    if (existing is MusicFeedChartSource) {
      return existing as MusicFeedChartSource;
    }
    final descriptor = MusicFeedRegistry.descriptor(sourceId);
    final created = _createSource(descriptor, settings.settings);
    _chartSources[sourceId] = created;
    if (created is MusicFeedChartSource) {
      return created as MusicFeedChartSource;
    }
    unawaited(created.close());
    throw const MusicFeedException('UNSUPPORTED', '该音源不支持榜单');
  }

  MusicFeedPlaylistSource _playlistSourceFor(String sourceId) {
    final existing = _playlistSources[sourceId];
    if (existing is MusicFeedPlaylistSource) {
      return existing as MusicFeedPlaylistSource;
    }
    final descriptor = MusicFeedRegistry.descriptor(sourceId);
    final created = _createSource(descriptor, settings.settings);
    _playlistSources[sourceId] = created;
    if (created is MusicFeedPlaylistSource) {
      return created as MusicFeedPlaylistSource;
    }
    unawaited(created.close());
    throw const MusicFeedException('UNSUPPORTED', '该音源不支持推荐歌单');
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation += 1;
    _preparingGeneration = null;
    settings.removeListener(_onSettingsChanged);
    platformLogin?.removeListener(_onPlatformLoginChanged);
    onlineCache?.removeListener(_onOnlineCacheChanged);
    session.removeListener(_onSessionChanged);
    normalSession?.removeListener(_onNormalSessionChanged);
    if (session.refreshRemoteTrack == refreshTrack) {
      session.refreshRemoteTrack = null;
    }
    final source = _activeSource;
    _activeSource = null;
    final librarySource = _libraryPlaybackSource;
    _libraryPlaybackSource = null;
    final lyricsSources = _lyricsSources.values.toList();
    _lyricsSources.clear();
    final playlistSources = _playlistSources.values.toList();
    _playlistSources.clear();
    final chartSources = _chartSources.values.toList();
    _chartSources.clear();
    _clearLyrics();
    if (source != null) unawaited(source.close());
    if (librarySource != null) unawaited(librarySource.close());
    for (final playlistSource in playlistSources) {
      if (!identical(playlistSource, source) &&
          !identical(playlistSource, librarySource) &&
          !lyricsSources.any((item) => identical(item, playlistSource))) {
        unawaited(playlistSource.close());
      }
    }
    for (final chartSource in chartSources) {
      if (!identical(chartSource, source) &&
          !identical(chartSource, librarySource) &&
          !playlistSources.any((item) => identical(item, chartSource))) {
        unawaited(chartSource.close());
      }
    }
    for (final lyricsSource in lyricsSources) {
      if (!identical(lyricsSource, source) &&
          !identical(lyricsSource, librarySource)) {
        unawaited(lyricsSource.close());
      }
    }
    super.dispose();
  }
}

/// 把在线推荐 / 歌词控制器提供给全屏播放页与全局浮层。
///
/// 控制器由 AppShell 创建，通过 [ValueNotifier] 注册到 MaterialApp 上层，
/// 保证 Navigator 推入的全屏播放页与根级迷你播放条都能读取到同一个实例。
class MusicRecommendationScope
    extends InheritedNotifier<ValueNotifier<MusicRecommendationController?>> {
  const MusicRecommendationScope({
    super.key,
    required ValueNotifier<MusicRecommendationController?> controller,
    required super.child,
  }) : super(notifier: controller);

  static MusicRecommendationController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<MusicRecommendationScope>()
      ?.notifier
      ?.value;

  static MusicRecommendationController of(BuildContext context) =>
      maybeOf(context) ??
      (throw FlutterError('MusicRecommendationScope not found in context'));
}
