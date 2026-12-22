import 'dart:async';

import '../../music_feed_http.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import 'netease_endpoints.dart';
import 'netease_identity.dart';
import 'netease_lyrics.dart';
import 'netease_models.dart';
import 'netease_protocol.dart';

/// 网易云音乐公开匿名推荐源。
///
/// 推荐池匿名读取每日推荐、推荐新歌与轮换榜单，过滤无法匿名播放的付费专辑；
/// 播放地址走公开匿名接口：免费歌曲完整播放，会员歌曲返回公开 30 秒试听片段
/// 并标记「试听」。不携带账号登录态，不调用 VIP 整曲接口，不做签名或解密。
class NeteaseMusicFeedSource implements MusicFeedSource, MusicFeedLyricsSource {
  NeteaseMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    NeteaseIdentityStore? identityStore,
    this.timeout = const Duration(seconds: 15),
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _identityStore = identityStore ?? MemoryNeteaseIdentityStore(),
       _pool = MusicFeedPool(now: now);

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'netease',
    name: '网易云音乐',
    description: '每日推荐、推荐新歌与榜单；免费歌曲完整播放，会员歌曲仅播放试听片段',
    requiresConfig: false,
    supportsLyrics: true,
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final NeteaseIdentityStore _identityStore;
  final MusicFeedPool _pool;
  final Duration timeout;

  final Map<String, MusicFeedLyrics?> _lyrics = {};
  final Map<String, Future<MusicFeedLyrics?>> _lyricRequests = {};
  Future<void>? _poolLoading;
  NeteaseClient? _client;

  @override
  MusicFeedSourceInfo get info => NeteaseMusicFeedSource.sourceInfo;

  NeteaseClient _getClient() {
    return _client ??= NeteaseClient(transport: _transport, timeout: timeout);
  }

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async {
    await _ensurePool();
    return _pool.page(
      cursor: query.cursor,
      limit: query.limit,
      excludeIds: [...query.excludeIds, ...query.recentTrackIds],
    );
  }

  Future<void> _ensurePool() async {
    if (_pool.isFresh) return;
    final pending = _poolLoading;
    if (pending != null) return pending;
    final future = _loadPool();
    _poolLoading = future;
    try {
      await future;
    } finally {
      if (identical(_poolLoading, future)) _poolLoading = null;
    }
  }

  Future<void> _loadPool() async {
    final identity = await _identityStore.load();
    final rotation = identity.rotation;
    try {
      await _identityStore.advanceRotation();
    } catch (_) {
      // 轮换计数写入失败不影响本次加载
    }
    final client = _getClient();
    Object? lastError;

    final daily = <NeteaseTrack>[];
    try {
      final data = await client.getJson('/api/v3/discovery/recommend/songs');
      final rows = neteaseList(neteaseMap(data['data'])?['dailySongs']);
      daily.addAll(
        parseNeteaseTracks(rows).where((track) => track.isAnonymouslyPlayable),
      );
    } catch (error) {
      lastError ??= error;
    }

    final newSongs = <NeteaseTrack>[];
    try {
      final data = await client.getJson(
        '/api/personalized/newsong',
        query: const {'limit': '100'},
      );
      final rows = neteaseList(data['result']) ?? const [];
      final songs = <Object?>[];
      for (final row in rows) {
        final song = neteaseMap(row)?['song'];
        if (song != null) songs.add(song);
      }
      newSongs.addAll(
        parseNeteaseTracks(songs).where((track) => track.isAnonymouslyPlayable),
      );
    } catch (error) {
      lastError ??= error;
    }

    final chart = <NeteaseTrack>[];
    try {
      final chartId = neteaseChartIds[rotation % neteaseChartIds.length];
      final data = await client.getJson(
        '/api/v6/playlist/detail',
        query: {'id': '$chartId', 'n': '100'},
      );
      final rows = neteaseList(neteaseMap(data['playlist'])?['tracks']);
      chart.addAll(
        parseNeteaseTracks(rows).where((track) => track.isAnonymouslyPlayable),
      );
    } catch (error) {
      lastError ??= error;
    }

    var mixed = _mixTracks(daily, newSongs, chart);
    if (mixed.isEmpty) {
      final error = lastError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    final offset = (rotation * 9) % mixed.length;
    if (offset > 0) {
      mixed = [...mixed.sublist(offset), ...mixed.sublist(0, offset)];
    }
    _pool.replace(mixed.map((track) => track.toFeedItem()).toList());
  }

  List<NeteaseTrack> _mixTracks(
    List<NeteaseTrack> daily,
    List<NeteaseTrack> newSongs,
    List<NeteaseTrack> chart,
  ) {
    final result = <NeteaseTrack>[];
    final seen = <String>{};
    void add(NeteaseTrack track) {
      if (seen.add(track.id)) result.add(track);
    }

    var dailyIndex = 0;
    var newIndex = 0;
    var chartIndex = 0;
    while (dailyIndex < daily.length ||
        newIndex < newSongs.length ||
        chartIndex < chart.length) {
      for (var i = 0; i < 2 && dailyIndex < daily.length; i += 1) {
        add(daily[dailyIndex]);
        dailyIndex += 1;
      }
      if (newIndex < newSongs.length) {
        add(newSongs[newIndex]);
        newIndex += 1;
      }
      if (chartIndex < chart.length) {
        add(chart[chartIndex]);
        chartIndex += 1;
      }
    }
    return result;
  }

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async {
    final id = trackId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌曲标识不能为空');
    }
    final data = await _getClient().getJson(
      '/api/song/enhance/player/url',
      query: {'id': id, 'ids': '[$id]', 'br': '128000'},
      playback: true,
    );
    final rows = neteaseList(data['data']);
    final item = rows == null || rows.isEmpty ? null : neteaseMap(rows.first);
    if (item == null) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐返回数据格式不正确');
    }
    final rawUrl = neteaseString(item['url']);
    if (rawUrl == null) {
      throw const MusicFeedException('UNSUPPORTED', '该歌曲需要会员或暂无版权，暂不支持播放');
    }
    final streamUrl = neteaseNormalizeMediaUrl(rawUrl);
    if (!isValidNeteaseMediaUrl(streamUrl)) {
      throw const MusicFeedException('BAD_RESPONSE', '播放地址不合法');
    }
    final expi = neteaseInt(item['expi']);
    final expiresAt = expi != null && expi > 0
        ? _now().add(Duration(seconds: expi))
        : null;
    return MusicFeedPlayback(
      streamUrl: streamUrl,
      expiresAt: expiresAt,
      headers: const {},
      preview: _isPreview(item),
    );
  }

  bool _isPreview(Map<String, dynamic> item) {
    final trial = item['freeTrialInfo'] ?? item['freetrialinfo'];
    if (trial is Map && trial.isNotEmpty) return true;
    if (trial is List && trial.isNotEmpty) return true;
    if (trial is String && trial.trim().isNotEmpty) return true;
    final fee = neteaseInt(item['fee']);
    final time = neteaseInt(item['time']);
    return fee == 1 && time != null && time > 0 && time <= 61000;
  }

  @override
  Future<MusicFeedLyrics?> fetchLyrics(String trackId) async {
    final id = trackId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌曲标识不能为空');
    }
    if (_lyrics.containsKey(id)) return _lyrics[id];
    final pending = _lyricRequests[id];
    if (pending != null) return pending;
    final future = _loadLyrics(id);
    _lyricRequests[id] = future;
    try {
      return await future;
    } finally {
      _lyricRequests.remove(id);
    }
  }

  Future<MusicFeedLyrics?> _loadLyrics(String id) async {
    final data = await _getClient().getJson(
      '/api/song/lyric',
      query: {'id': id, 'lv': '1', 'kv': '1', 'tv': '-1'},
    );
    final parsed = parseNeteaseLyrics(data);
    if (parsed != null && parsed.lines.isNotEmpty) {
      _lyrics.remove(id);
      _lyrics[id] = parsed;
      while (_lyrics.length > 24) {
        _lyrics.remove(_lyrics.keys.first);
      }
    }
    return parsed;
  }

  @override
  Future<void> close() async {
    _pool.clear();
    _lyrics.clear();
    _lyricRequests.clear();
    _client = null;
    if (_ownsTransport) await _transport.close();
  }
}
