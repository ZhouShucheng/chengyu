import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../capabilities/music_feed/music_feed_client.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../settings/media_settings.dart';
import 'music_session.dart';
import 'music_track.dart';

enum MusicRecommendationStatus { idle, loading, ready, error }

/// 在线推荐流控制器：调用配置的授权音源分页拉取推荐、预取下一页、
/// 刷新过期播放地址，并把结果交给 [MusicPlaybackSession] 作为当前队列。
///
/// 推荐歌曲只保留在内存会话中（不写最近播放 / 会话快照 / 已下载历史）；
/// 播放队列与上下滑交互由既有仿汽水播放器复用。
class MusicRecommendationController extends ChangeNotifier {
  MusicRecommendationController({
    required this.session,
    required this.settings,
    this.clientBuilder,
  }) {
    settings.addListener(_onSettingsChanged);
    session.addListener(_onSessionChanged);
    session.refreshRemoteTrack = refreshTrack;
  }

  final MusicPlaybackSession session;
  final MediaSettingsStore settings;
  final MusicFeedClient Function(String baseUrl, String token)? clientBuilder;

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

  MusicFeedClient? _client;
  String _clientKey = '';

  MusicRecommendationStatus get status => _status;

  bool get loading => _status == MusicRecommendationStatus.loading;

  String? get error => _error;

  String? get moreError => _moreError;

  bool get loadingMore => _loadingMore;

  bool get hasMore => _hasMore;

  /// 当前会话是否正在播放在线推荐流。
  bool get active =>
      session.isRecommendationQueue && session.currentTrack?.isRemote == true;

  bool get configured => settings.settings.hasMusicFeed;

  MusicFeedClient? _ensureClient() {
    final current = settings.settings;
    if (!current.hasMusicFeed) return null;
    final baseUrl = current.musicFeedUrl.trim();
    final token = current.musicFeedToken.trim();
    final key = '$baseUrl|$token';
    if (_client != null && _clientKey == key) return _client;
    final previous = _client;
    if (previous != null) unawaited(previous.close());
    final builder = clientBuilder;
    _client = builder != null
        ? builder(baseUrl, token)
        : MusicFeedClient(baseUrl: baseUrl, token: token);
    _clientKey = key;
    return _client;
  }

  void _onSettingsChanged() {
    if (_disposed) return;
    notifyListeners();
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

  /// 重新开始一批推荐：清空已见记录并替换当前播放队列。
  Future<void> startFresh() async {
    if (_disposed) return;
    final generation = ++_generation;
    final client = _ensureClient();
    if (client == null) {
      _status = MusicRecommendationStatus.error;
      _error = '请先在设置中配置在线推荐音源';
      _moreError = null;
      _loadingMore = false;
      _hasMore = false;
      notifyListeners();
      return;
    }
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
      page = await client.fetchRecommendations(
        limit: 20,
        recentTrackIds: _recentTrackIds(),
      );
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _status = MusicRecommendationStatus.error;
      _error = failure.message;
      _hasMore = false;
      notifyListeners();
      return;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = MusicRecommendationStatus.error;
      _error = '推荐加载失败，请稍后重试';
      _hasMore = false;
      notifyListeners();
      return;
    }
    if (_disposed || generation != _generation) return;

    final tracks = _convertPage(page);
    _cursor = page.nextCursor;
    _hasMore = page.hasMore && page.items.isNotEmpty;
    if (tracks.isEmpty) {
      _status = MusicRecommendationStatus.error;
      _error = '暂时没有推荐歌曲，请稍后再试';
      _hasMore = false;
      notifyListeners();
      return;
    }
    _status = MusicRecommendationStatus.ready;
    _error = null;
    _moreError = null;
    notifyListeners();
    await session.playRecommendationQueue(tracks);
    if (_disposed || generation != _generation) return;
    _maybePrefetch();
  }

  /// 加载下一页并追加到队尾；失败时不打断当前播放，可再次调用重试。
  Future<void> loadMore() async {
    if (_disposed || _loadingMore) return;
    if (_status == MusicRecommendationStatus.loading) return;
    if (!active) return;
    if (!_hasMore && _moreError == null) return;
    final generation = _generation;
    final client = _ensureClient();
    if (client == null) {
      _moreError = '请先在设置中配置在线推荐音源';
      notifyListeners();
      return;
    }
    _loadingMore = true;
    _moreError = null;
    notifyListeners();

    MusicFeedPage page;
    try {
      page = await client.fetchRecommendations(
        cursor: _cursor,
        limit: 20,
        excludeIds: List<String>.of(_seenIds),
        recentTrackIds: _recentTrackIds(),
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

    final tracks = _convertPage(page);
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

  List<MusicTrack> _convertPage(MusicFeedPage page) {
    final tracks = <MusicTrack>[];
    for (final item in page.items) {
      if (_seenIdSet.add(item.id)) _seenIds.add(item.id);
      if (_seenIds.length > 200) {
        _seenIds.removeRange(0, _seenIds.length - 200);
      }
      tracks.add(_toTrack(item));
    }
    return tracks;
  }

  MusicTrack _toTrack(MusicFeedItem item) => MusicTrack(
    title: item.title,
    artist: item.artist,
    source: item.source ?? '在线推荐',
    duration: item.duration,
    cover: item.coverUrl,
    remote: RemoteMusicInfo(
      id: item.id,
      streamUrl: item.streamUrl,
      album: item.album,
      expiresAt: item.expiresAt,
      headers: item.headers,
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

  /// 播放地址过期或打开失败时向授权音源刷新当前曲目的播放地址。
  Future<MusicTrack?> refreshTrack(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null) return null;
    final client = _ensureClient();
    if (client == null) {
      throw const MusicFeedException('INVALID_CONFIG', '请先在设置中配置在线推荐音源');
    }
    final playback = await client.resolvePlayback(remote.id);
    return track.copyWith(
      remote: RemoteMusicInfo(
        id: remote.id,
        streamUrl: playback.streamUrl,
        album: remote.album,
        expiresAt: playback.expiresAt,
        headers: playback.headers,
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
    final client = _client;
    _client = null;
    if (client != null) unawaited(client.close());
    super.dispose();
  }
}
