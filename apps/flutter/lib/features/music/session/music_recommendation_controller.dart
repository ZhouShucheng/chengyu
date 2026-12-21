import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../capabilities/music_feed/music_feed.dart';
import '../../settings/media_settings.dart';
import 'music_session.dart';
import 'music_track.dart';

enum MusicRecommendationStatus { idle, loading, ready, error }

/// 创建推荐音源的注入点：测试可返回固定样本 source，生产使用注册表。
typedef MusicFeedSourceBuilder = MusicFeedSource Function(
  MusicFeedSourceInfo descriptor,
  MediaSettings settings,
);

/// 在线推荐流控制器：通过 [MusicFeedSource] 分页拉取推荐、预取下一页、
/// 在播放时解析 / 刷新播放地址，并把结果交给 [MusicPlaybackSession] 作为当前队列。
///
/// 推荐歌曲只保留在内存会话中（不写最近播放 / 会话快照 / 已下载历史）；
/// 播放队列与上下滑交互由既有仿汽水播放器复用。
class MusicRecommendationController extends ChangeNotifier {
  MusicRecommendationController({
    required this.session,
    required this.settings,
    this.sourceFactory,
    this.localSource,
  }) {
    _lastObservedSource = settings.settings.musicFeedSource;
    _settingsWasReady = settings.loaded;
    settings.addListener(_onSettingsChanged);
    session.addListener(_onSessionChanged);
    session.refreshRemoteTrack = refreshTrack;
  }

  final MusicPlaybackSession session;
  final MediaSettingsStore settings;
  final MusicFeedSourceBuilder? sourceFactory;
  final LocalMusicFeedSource? localSource;

  MusicRecommendationStatus _status = MusicRecommendationStatus.idle;
  String? _error;
  String? _moreError;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _cursor;
  int _generation = 0;
  bool _disposed = false;
  final List<String> _seenIds = [];
  final Set<String> _seenIdSet = {};

  MusicFeedSource? _activeSource;
  late String _lastObservedSource;
  bool _settingsWasReady = false;
  bool _switchingSource = false;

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

  /// 当前会话是否正在播放当前来源的推荐队列。
  bool get active {
    final track = session.currentTrack;
    if (track == null) return false;
    if (isLocalSource) return !track.isRemote;
    return session.isRecommendationQueue && track.isRemote;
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
    if (!active ||
        _status != MusicRecommendationStatus.ready ||
        _loadingMore ||
        !_hasMore ||
        _moreError != null) {
      return;
    }
    final length = session.queue.length;
    if (length > 0 && session.index >= length - 3) {
      unawaited(loadMore());
    }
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
  Future<void> startFresh() async {
    if (_disposed || !ready) return;
    final generation = ++_generation;
    final current = settings.settings;
    final descriptor = MusicFeedRegistry.descriptor(current.musicFeedSource);
    if (descriptor.id == MusicFeedRegistry.localSourceInfo.id) {
      await _startLocalFresh(generation);
      return;
    }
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
        MusicFeedQuery(limit: 20, recentTrackIds: _recentTrackIds()),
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

    final tracks = _convertPage(page, sourceId: descriptor.id);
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
    notifyListeners();
    await session.playRecommendationQueue(tracks);
    if (_disposed || generation != _generation) return;
    _maybePrefetch();
  }

  Future<void> _startLocalFresh(int generation) async {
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
    notifyListeners();

    List<MusicTrack> tracks;
    try {
      final source = localSource;
      final items = source == null
          ? const <MusicFeedLocalItem>[]
          : await source.loadTracks();
      tracks = [
        for (final item in items)
          MusicTrack(
            title: item.title,
            location: item.location,
            artist: item.artist,
            source: item.source,
            duration: item.duration,
            cover: item.coverUrl,
            filePath: item.filePath,
          ),
      ];
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = MusicRecommendationStatus.error;
      _error = '本地推荐加载失败，请稍后重试';
      _hasMore = false;
      notifyListeners();
      if (session.hasTrack && session.isRecommendationQueue) {
        await session.close();
      }
      return;
    }
    if (_disposed || generation != _generation) return;
    if (tracks.isEmpty) {
      _status = MusicRecommendationStatus.ready;
      _error = null;
      _moreError = null;
      _hasMore = false;
      _cursor = null;
      notifyListeners();
      if (session.hasTrack && session.isRecommendationQueue) {
        await session.close();
      }
      return;
    }
    _status = MusicRecommendationStatus.ready;
    _error = null;
    _moreError = null;
    _hasMore = false;
    _cursor = null;
    notifyListeners();
    await session.playQueue(tracks, startIndex: 0);
  }

  /// 加载下一页并追加到队尾；失败时不打断当前播放，可再次调用重试。
  Future<void> loadMore() async {
    if (_disposed || _loadingMore) return;
    if (_status == MusicRecommendationStatus.loading) return;
    if (!active) return;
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
          limit: 20,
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

    final tracks = _convertPage(page, sourceId: source.info.id);
    _cursor = page.nextCursor;
    _hasMore = page.hasMore && page.items.isNotEmpty;
    _loadingMore = false;
    _moreError = null;
    if (tracks.isNotEmpty) {
      await session.appendToQueue(tracks, continueIfCompleted: true);
    }
    if (_disposed || generation != _generation) return;
    notifyListeners();
    _maybePrefetch();
  }

  Future<void> retryMore() async {
    if (_disposed) return;
    _moreError = null;
    if (!_hasMore) {
      await startFresh();
      return;
    }
    await loadMore();
  }

  void _maybePrefetch() {
    if (_disposed ||
        !active ||
        _status != MusicRecommendationStatus.ready ||
        _loadingMore ||
        !_hasMore ||
        _moreError != null) {
      return;
    }
    final length = session.queue.length;
    if (length > 0 && session.index >= length - 3) {
      unawaited(loadMore());
    }
  }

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
        source: item.source ?? '在线推荐',
        duration: item.duration,
        cover: item.coverUrl,
        remote: RemoteMusicInfo(
          id: item.id,
          sourceId: sourceId,
          streamUrl: item.streamUrl,
          album: item.album,
          expiresAt: item.expiresAt,
          headers: item.headers,
          preview: item.preview,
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
      ),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation += 1;
    settings.removeListener(_onSettingsChanged);
    session.removeListener(_onSessionChanged);
    if (session.refreshRemoteTrack == refreshTrack) {
      session.refreshRemoteTrack = null;
    }
    final source = _activeSource;
    _activeSource = null;
    if (source != null) unawaited(source.close());
    super.dispose();
  }
}
