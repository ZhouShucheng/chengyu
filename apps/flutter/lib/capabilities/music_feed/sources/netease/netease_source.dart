import 'dart:async';
import 'dart:convert';

import '../../music_feed_http.dart';
import '../../music_feed_charts.dart';
import '../../music_feed_playlists.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import 'netease_credential.dart';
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
class NeteaseMusicFeedSource
    implements
        MusicFeedSource,
        MusicFeedLyricsSource,
        MusicFeedPlaylistSource,
        MusicFeedChartSource {
  NeteaseMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    NeteaseIdentityStore? identityStore,
    this.neteaseCredential = '',
    this.credentialProvider,
    this.timeout = const Duration(seconds: 15),
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _identityStore = identityStore ?? MemoryNeteaseIdentityStore(),
       _pool = MusicFeedPool(now: now);

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'netease',
    name: '网易云音乐',
    description: '每日推荐、推荐新歌与榜单；免费歌曲与试听片段无需登录，登录后可听账号权益内完整歌曲',
    requiresConfig: false,
    supportsLyrics: true,
    coverHeaders: {'User-Agent': neteaseUserAgent},
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final NeteaseIdentityStore _identityStore;
  final String neteaseCredential;

  /// 动态读取当前登录凭据；登录 / 退出后无需重建音源实例。
  final String Function()? credentialProvider;
  final MusicFeedPool _pool;
  final Duration timeout;

  NeteaseCredential? get _credential {
    final raw = credentialProvider?.call() ?? neteaseCredential;
    final parsed = NeteaseCredential.tryParse(raw);
    return parsed != null && parsed.isValid ? parsed : null;
  }

  String get _credentialKey {
    final credential = _credential;
    if (credential == null) return '';
    return '${credential.uid}:${credential.musicU.hashCode}';
  }

  String _lastPoolCredentialKey = '';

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
    if (_pool.isFresh && _lastPoolCredentialKey == _credentialKey) return;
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

    final credential = _credential;
    _lastPoolCredentialKey = _credentialKey;
    final daily = <NeteaseTrack>[];
    Future<List<NeteaseTrack>> loadDaily(String? cookie) async {
      final data = await client.getJson(
        '/api/v3/discovery/recommend/songs',
        cookie: cookie,
      );
      final rows = neteaseList(neteaseMap(data['data'])?['dailySongs']);
      return parseNeteaseTracks(rows)
          .where((track) => track.isAnonymouslyPlayable)
          .toList();
    }

    try {
      final cookie = credential?.cookieHeader;
      if (cookie != null) {
        try {
          daily.addAll(await loadDaily(cookie));
        } catch (error) {
          lastError ??= error;
          daily.addAll(await loadDaily(null));
        }
      } else {
        daily.addAll(await loadDaily(null));
      }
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
    final credential = _credential;
    if (credential != null) {
      try {
        final playback = await _requestPlayback(
          id,
          cookie: credential.playbackCookieHeader,
        );
        if (playback != null) return playback;
      } on MusicFeedException catch (error) {
        if (error.code != 'AUTH_EXPIRED' && error.code != 'UNSUPPORTED') {
          rethrow;
        }
      }
    }
    final playback = await _requestPlayback(id);
    if (playback == null) {
      throw const MusicFeedException('UNSUPPORTED', '该歌曲需要会员或暂无版权，暂不支持播放');
    }
    return playback;
  }

  Future<MusicFeedPlayback?> _requestPlayback(
    String id, {
    String? cookie,
  }) async {
    final data = await _getClient().getJson(
      '/api/song/enhance/player/url',
      query: {'id': id, 'ids': '[$id]', 'br': '128000'},
      playback: true,
      cookie: cookie,
    );
    final rows = neteaseList(data['data']);
    final item = rows == null || rows.isEmpty ? null : neteaseMap(rows.first);
    if (item == null) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐返回数据格式不正确');
    }
    final rawUrl = neteaseString(item['url']);
    if (rawUrl == null) return null;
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
  Future<MusicFeedChartPage> fetchCharts() async {
    final data = await _getClient().getJson('/api/toplist');
    final rows = neteaseList(data['list']) ?? const [];
    final items = <MusicFeedChart>[];
    final seen = <String>{};
    for (final raw in rows) {
      final row = neteaseMap(raw);
      if (row == null) continue;
      final id = neteaseIdString(row['id']);
      final title = neteaseString(row['name']) ?? neteaseString(row['title']);
      if (id == null || title == null || title.isEmpty || !seen.add(id)) {
        continue;
      }
      items.add(
        MusicFeedChart(
          id: id,
          title: title,
          coverUrl:
              neteaseCoverUrl(row['coverImgUrl']) ??
              neteaseCoverUrl(row['coverImageUrl']),
          coverHeaders: sourceInfo.coverHeaders,
          trackCount: neteaseInt(row['trackCount']),
          playCount: neteaseInt(row['playCount']),
          updateFrequency: neteaseString(row['updateFrequency']),
          description: neteaseString(row['description']),
        ),
      );
    }
    if (items.isEmpty) {
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时没有榜单，请稍后重试');
    }
    final byId = {for (final item in items) item.id: item};
    final coreIds = <String>{};
    final ordered = <MusicFeedChart>[];
    for (final id in neteaseChartIds) {
      final key = '$id';
      final chart = byId[key];
      if (chart != null && coreIds.add(key)) ordered.add(chart);
    }
    for (final item in items) {
      if (!coreIds.contains(item.id)) ordered.add(item);
    }
    return MusicFeedChartPage(items: ordered);
  }

  @override
  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String chartId, {
    int offset = 0,
    int limit = 100,
  }) async {
    final id = chartId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐榜单标识不能为空');
    }
    final page = await fetchPlaylistTracks(id, offset: offset, limit: limit);
    final meta = page.playlist;
    return MusicFeedChartTrackPage(
      items: page.items,
      hasMore: page.hasMore,
      nextOffset: page.nextOffset,
      chart: meta == null
          ? null
          : MusicFeedChart(
              id: id,
              title: meta.title,
              coverUrl: meta.coverUrl,
              coverHeaders: meta.coverHeaders,
              trackCount: meta.trackCount,
              description: meta.description,
            ),
    );
  }

  @override
  Future<MusicFeedPlaylistPage> fetchPlaylists({
    int offset = 0,
    int limit = 20,
  }) async {
    final size = limit.clamp(1, 30);
    final data = await _getClient().getJson(
      '/api/personalized/playlist',
      query: {'limit': '$size', 'offset': '$offset'},
    );
    final rows = neteaseList(data['result']) ?? const [];
    final items = <MusicFeedPlaylist>[];
    final seen = <String>{};
    for (final raw in rows) {
      final row = neteaseMap(raw);
      if (row == null) continue;
      final id = neteaseIdString(row['id']);
      final title = neteaseString(row['name']) ?? neteaseString(row['title']);
      if (id == null || title == null || !seen.add(id)) continue;
      final creator = neteaseMap(row['creator']);
      items.add(
        MusicFeedPlaylist(
          id: id,
          title: title,
          coverUrl: neteaseCoverUrl(row['picUrl']),
          coverHeaders: sourceInfo.coverHeaders,
          trackCount: neteaseInt(row['trackNumber']),
          playCount: neteaseInt(row['playCount']),
          owner: neteaseString(creator?['nickname']),
          description: neteaseString(row['copywriter']),
        ),
      );
    }
    if (items.isEmpty) {
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时没有推荐歌单，请稍后重试');
    }
    return MusicFeedPlaylistPage(
      items: items,
      hasMore: rows.length >= size,
      nextOffset: offset + items.length,
    );
  }

  @override
  Future<MusicFeedPlaylistPage> searchPlaylists(
    String query, {
    int offset = 0,
    int limit = 20,
    String? cursor,
  }) async {
    final keyword = query.trim();
    if (keyword.isEmpty) return const MusicFeedPlaylistPage(items: []);
    final size = limit.clamp(1, 30);
    final data = await _getClient().getJson(
      '/api/search/get/web',
      query: {
        's': keyword,
        'type': '1000',
        'offset': '$offset',
        'limit': '$size',
        'total': 'true',
      },
    );
    final result = neteaseMap(data['result']);
    final rows = neteaseList(result?['playlists']) ?? const [];
    final items = <MusicFeedPlaylist>[];
    final seen = <String>{};
    for (final raw in rows) {
      final row = neteaseMap(raw);
      if (row == null) continue;
      final id = neteaseIdString(row['id']);
      final title = neteaseString(row['name']) ?? neteaseString(row['title']);
      if (id == null || title == null || !seen.add(id)) continue;
      final creator = neteaseMap(row['creator']);
      items.add(
        MusicFeedPlaylist(
          id: id,
          title: title,
          coverUrl:
              neteaseCoverUrl(row['coverImgUrl']) ??
              neteaseCoverUrl(row['picUrl']),
          coverHeaders: sourceInfo.coverHeaders,
          trackCount:
              neteaseInt(row['trackCount']) ?? neteaseInt(row['trackNumber']),
          playCount: neteaseInt(row['playCount']),
          owner: neteaseString(creator?['nickname']),
          description: neteaseString(row['description']),
        ),
      );
    }
    final total = neteaseInt(result?['playlistCount']);
    final hasMore =
        items.isNotEmpty &&
        (total != null ? offset + items.length < total : rows.length >= size);
    return MusicFeedPlaylistPage(
      items: items,
      hasMore: hasMore,
      nextOffset: offset + items.length,
    );
  }

  @override
  Future<MusicFeedPlaylistTrackPage> fetchPlaylistTracks(
    String playlistId, {
    int offset = 0,
    int limit = 100,
    String? cursor,
  }) async {
    final id = playlistId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌单标识不能为空');
    }
    final size = limit.clamp(1, 100);
    final client = _getClient();
    final detail = await client.getJson(
      '/api/v6/playlist/detail',
      query: {'id': id, 'n': '100000', 's': '8'},
    );
    final map = neteaseMap(detail['playlist']);
    if (map == null) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐歌单数据格式不正确');
    }
    final meta = _playlistFromDetail(map, fallbackId: id);
    final ids = <String>[];
    final seen = <String>{};
    for (final raw in neteaseList(map['trackIds']) ?? const <Object?>[]) {
      final value = neteaseIdString(neteaseMap(raw)?['id'] ?? raw);
      if (value != null && seen.add(value)) ids.add(value);
    }
    if (ids.isEmpty) {
      final inline = parseNeteaseTracks(map['tracks']);
      final start = offset.clamp(0, inline.length);
      final end = (start + size).clamp(0, inline.length);
      return MusicFeedPlaylistTrackPage(
        items: [
          for (final track in inline.sublist(start, end)) track.toFeedItem(),
        ],
        hasMore: end < inline.length,
        nextOffset: end,
        playlist: meta,
      );
    }
    final start = offset.clamp(0, ids.length);
    final end = (start + size).clamp(0, ids.length);
    final slice = ids.sublist(start, end);
    final songs = <String, NeteaseTrack>{};
    for (var i = 0; i < slice.length; i += 100) {
      final batch = slice.sublist(
        i,
        i + 100 > slice.length ? slice.length : i + 100,
      );
      final query = jsonEncode([
        for (final value in batch) {'id': int.tryParse(value) ?? value},
      ]);
      final root = await client.getJson(
        '/api/v3/song/detail',
        query: {'c': query},
      );
      for (final track in parseNeteaseTracks(root['songs'])) {
        songs[track.id] = track;
      }
    }
    final ordered = <NeteaseTrack>[];
    for (final value in slice) {
      final track = songs[value];
      if (track != null) ordered.add(track);
    }
    return MusicFeedPlaylistTrackPage(
      items: [for (final track in ordered) track.toFeedItem()],
      hasMore: end < ids.length,
      nextOffset: end,
      playlist: meta,
    );
  }

  MusicFeedPlaylist _playlistFromDetail(
    Map<String, dynamic> map, {
    required String fallbackId,
  }) {
    final creator = neteaseMap(map['creator']);
    return MusicFeedPlaylist(
      id: neteaseIdString(map['id']) ?? fallbackId,
      title:
          neteaseString(map['name']) ?? neteaseString(map['title']) ?? '网易云歌单',
      coverUrl:
          neteaseCoverUrl(map['coverImgUrl']) ?? neteaseCoverUrl(map['picUrl']),
      coverHeaders: sourceInfo.coverHeaders,
      trackCount:
          neteaseInt(map['trackCount']) ?? neteaseInt(map['trackNumber']),
      owner: neteaseString(creator?['nickname']),
      description: neteaseString(map['description']),
    );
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
