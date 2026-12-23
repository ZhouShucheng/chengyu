import 'dart:convert';

import '../../music_feed_http.dart';
import '../../music_feed_playlists.dart';
import '../../music_feed_source.dart';
import '../../music_feed_charts.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import '../../shared/music_feed_validation.dart';
import 'soda_car_api.dart';
import 'soda_endpoints.dart';
import 'soda_identity.dart';
import 'soda_models.dart';

/// 汽水音乐公开推荐音源：默认读取车机官方推荐流（匿名 client_token，登录后
/// 附加账号标识），失败时回退发现页匿名电台 / 推荐歌单 / 热歌榜；播放地址
/// 仍走公开匿名歌曲详情 / 播放信息接口，不使用 VIP 整曲接口或音频解密。
class SodaMusicFeedSource
    implements
        MusicFeedSource,
        MusicFeedLyricsSource,
        MusicFeedPlaylistSource,
        MusicFeedChartSource {
  SodaMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    SodaIdentityStore? identityStore,
    this.sodaCredential = '',
    this.timeout = const Duration(seconds: 15),
    this.maxRadios = 2,
    this.maxPlaylists = 1,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _identityStore = identityStore ?? MemorySodaIdentityStore(),
       _pool = MusicFeedPool(now: now);

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'soda',
    name: '汽水音乐',
    description: '官方推荐流；不可用时回退发现页电台与推荐歌单；免费歌曲完整播放，会员歌曲仅试听片段',
    requiresConfig: false,
    supportsLyrics: true,
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final SodaIdentityStore _identityStore;
  final String sodaCredential;
  final MusicFeedPool _pool;
  final Duration timeout;
  final int maxRadios;
  final int maxPlaylists;

  Future<void>? _poolLoading;

  /// 当前音源实例内短期复用 `seo_track` 结果：播放地址解析与歌词读取共用一次请求。
  static const _detailCacheLimit = 24;
  final Map<String, SodaTrackPayload> _seoPayloads = {};
  final Map<String, Future<SodaTrackPayload>> _seoRequests = {};
  final Map<String, MusicFeedLyrics?> _lyrics = {};

  @override
  MusicFeedSourceInfo get info => SodaMusicFeedSource.sourceInfo;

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

    try {
      final car = SodaCarApi(
        transport: _transport,
        now: _now,
        deviceId: identity.resolvedCarDeviceId,
        timeout: timeout,
      );
      final tracks = await car.fetchFeedTracks(
        credential: sodaCredential,
        requestIndex: rotation,
      );
      if (tracks.isNotEmpty) {
        _pool.replace(tracks.map((track) => track.toFeedItem()).toList());
        return;
      }
    } catch (_) {
      // 车机推荐流失败时回退到发现页电台 / 推荐歌单 / 热歌榜
    }

    SodaDiscover discover = const SodaDiscover(radios: [], playlists: []);
    try {
      final json = await _postJson(
        sodaAppDiscoverUrl(),
        sodaAppHeaders(),
        const {'first_request': true},
      );
      discover = parseSodaDiscover(json);
    } catch (_) {
      // 发现页失败时继续尝试 PC 发现页与热歌榜兜底
    }

    final radios = _selectRotated(
      discover.radios,
      start: rotation * maxRadios,
      limit: maxRadios,
    );

    var playlistIds = [for (final playlist in discover.playlists) playlist.id];
    if (playlistIds.isEmpty) {
      try {
        final json = await _postJson(
          sodaDiscoverMixUrl(
            now: _now(),
            deviceId: identity.deviceId,
            installId: identity.installId,
            fp: identity.fp,
          ),
          sodaPcHeaders(jsonBody: true),
          const {
            'block_type': 'discover_playlist_mix',
            'feed_discover_extra': <String, dynamic>{},
            'latest_douyin_liked_playlist_show_ts': 0,
            'sub_channel_id': 0,
          },
        );
        playlistIds = parseSodaDiscoverPlaylistIds(json);
      } catch (_) {
        // 发现页歌单不可用时由热歌榜兜底
      }
    }
    final selectedPlaylistIds = _selectRotated(
      playlistIds,
      start: rotation,
      limit: maxPlaylists,
    );

    Object? radioError;
    Object? playlistError;
    Object? hotError;

    Future<List<SodaTrack>> fetchRadio(SodaStation radio) async {
      try {
        return await _fetchRadioTracks(radio.id);
      } catch (error) {
        radioError ??= error;
        return const [];
      }
    }

    Future<List<SodaTrack>> fetchPlaylist(String playlistId) async {
      try {
        return await _fetchPlaylistTracks(playlistId, identity);
      } catch (error) {
        playlistError ??= error;
        return const [];
      }
    }

    final fetched = await Future.wait<List<SodaTrack>>([
      for (final radio in radios) fetchRadio(radio),
      for (final playlistId in selectedPlaylistIds) fetchPlaylist(playlistId),
    ]);
    final radioTracks = <SodaTrack>[];
    final playlistTracks = <SodaTrack>[];
    for (var i = 0; i < fetched.length; i += 1) {
      if (i < radios.length) {
        radioTracks.addAll(fetched[i]);
      } else {
        playlistTracks.addAll(fetched[i]);
      }
    }

    var mixed = _mixTracks(radioTracks, playlistTracks);
    if (mixed.isEmpty) {
      try {
        final json = await _getJson(
          sodaChartUrl(
            sodaHotChartId,
            now: _now(),
            deviceId: identity.deviceId,
            installId: identity.installId,
            fp: identity.fp,
          ),
          sodaPcHeaders(),
        );
        final hot = parseSodaChartTracks(json);
        mixed = _mixTracks(const [], hot);
      } catch (error) {
        hotError = error;
      }
    }
    if (mixed.isEmpty) {
      final error = radioError ?? playlistError ?? hotError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
    }
    _pool.replace(mixed.map((track) => track.toFeedItem()).toList());
  }

  Future<List<SodaTrack>> _fetchRadioTracks(String radioId) async {
    final json = await _postJson(sodaAppRadioTracksUrl(), sodaAppHeaders(), {
      'radio_id': radioId,
      'count': 10,
      'cursor': '',
    });
    return parseSodaRadioTracks(json);
  }

  Future<List<SodaTrack>> _fetchPlaylistTracks(
    String playlistId,
    SodaAnonymousIdentity identity,
  ) async {
    try {
      final json = await _postJson(
        sodaAppPlaylistDetailUrl(),
        sodaAppHeaders(),
        {
          'playlist_id': playlistId,
          'playlist_type': 0,
          'cursor': '',
          'count': 100,
        },
      );
      return parseSodaPlaylistTracks(json);
    } catch (_) {
      final json = await _getJson(
        sodaPlaylistDetailUrl(
          playlistId,
          now: _now(),
          deviceId: identity.deviceId,
          installId: identity.installId,
          fp: identity.fp,
        ),
        sodaPcHeaders(),
      );
      return parseSodaPlaylistTracks(json);
    }
  }

  List<T> _selectRotated<T>(
    List<T> items, {
    required int start,
    required int limit,
  }) {
    if (items.isEmpty || limit <= 0) return const [];
    final normalized = start % items.length;
    final count = limit < items.length ? limit : items.length;
    return [
      for (var i = 0; i < count; i += 1) items[(normalized + i) % items.length],
    ];
  }

  List<SodaTrack> _mixTracks(List<SodaTrack> radio, List<SodaTrack> playlists) {
    final result = <SodaTrack>[];
    final seen = <String>{};
    void add(SodaTrack track) {
      if (seen.add(track.id)) result.add(track);
    }

    var radioIndex = 0;
    var playlistIndex = 0;
    while (radioIndex < radio.length || playlistIndex < playlists.length) {
      for (var i = 0; i < 2 && radioIndex < radio.length; i += 1) {
        add(radio[radioIndex]);
        radioIndex += 1;
      }
      if (playlistIndex < playlists.length) {
        add(playlists[playlistIndex]);
        playlistIndex += 1;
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
    SodaTrackPayload? payload;
    Object? lastError;
    try {
      payload = await _loadSeoTrackPayload(id);
      _rememberLyrics(id, payload.lyrics);
      if (payload.urlPlayerInfo == null) {
        lastError = const MusicFeedException('UPSTREAM', '暂时无法获取播放地址');
      }
    } catch (error) {
      lastError = error;
    }
    if (payload?.urlPlayerInfo == null) {
      try {
        final web = await _getJson(sodaWebTrackV2Url(id), sodaWebHeaders());
        final fallback = parseSodaTrackPayload(web);
        if (payload?.track == null && fallback.track != null) {
          payload = fallback;
        }
        if (fallback.urlPlayerInfo != null) payload = fallback;
        _rememberLyrics(id, fallback.lyrics);
      } catch (error) {
        lastError ??= error;
      }
    }
    final infoUrl = payload?.urlPlayerInfo;
    if (infoUrl == null) {
      if (lastError is MusicFeedException) throw lastError;
      throw const MusicFeedException('UPSTREAM', '暂时无法获取播放地址');
    }
    final playerJson = await _getJson(infoUrl, sodaWebHeaders());
    final candidates = parseSodaPlayerInfo(playerJson);
    final fullDurationSeconds = payload?.track?.durationSeconds ?? 0;
    final candidate = pickSodaPlaybackCandidate(
      candidates,
      fullDurationSeconds: fullDurationSeconds,
    );
    final url = candidate.url.trim();
    final urlError = validateMusicFeedMediaUrl(url, label: '播放地址');
    if (urlError != null) {
      throw MusicFeedException('BAD_RESPONSE', urlError);
    }
    return MusicFeedPlayback(
      streamUrl: url,
      headers: const {'User-Agent': sodaWebUserAgent},
      preview: candidate.isPreview(fullDurationSeconds),
    );
  }

  @override
  Future<MusicFeedLyrics?> fetchLyrics(String trackId) async {
    final id = trackId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌曲标识不能为空');
    }
    if (_lyrics.containsKey(id)) return _lyrics[id];
    final payload = await _loadSeoTrackPayload(id);
    final lyrics = payload.lyrics;
    _rememberLyrics(id, lyrics, overwrite: true);
    return lyrics;
  }

  Future<SodaTrackPayload> _loadSeoTrackPayload(String id) {
    final cached = _seoPayloads[id];
    if (cached != null) return Future.value(cached);
    final pending = _seoRequests[id];
    if (pending != null) return pending;
    final future = _getJson(sodaSeoTrackUrl(id), sodaWebHeaders())
        .then((json) {
          final payload = parseSodaTrackPayload(json);
          _rememberPayload(id, payload);
          return payload;
        })
        .whenComplete(() {
          _seoRequests.remove(id);
        });
    _seoRequests[id] = future;
    return future;
  }

  void _rememberPayload(String id, SodaTrackPayload payload) {
    _seoPayloads.remove(id);
    _seoPayloads[id] = payload;
    while (_seoPayloads.length > _detailCacheLimit) {
      _seoPayloads.remove(_seoPayloads.keys.first);
    }
    _rememberLyrics(id, payload.lyrics);
  }

  void _rememberLyrics(
    String id,
    MusicFeedLyrics? lyrics, {
    bool overwrite = false,
  }) {
    if (lyrics == null || lyrics.lines.isEmpty) return;
    if (!overwrite && _lyrics.containsKey(id)) return;
    _lyrics.remove(id);
    _lyrics[id] = lyrics;
    while (_lyrics.length > _detailCacheLimit) {
      _lyrics.remove(_lyrics.keys.first);
    }
  }

  Future<Map<String, dynamic>> _getJson(
    String url,
    Map<String, String> headers,
  ) => _send('GET', url, headers: headers);

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, String> headers,
    Map<String, dynamic> body,
  ) => _send('POST', url, headers: headers, body: jsonEncode(body));

  Future<Map<String, dynamic>> _send(
    String method,
    String url, {
    required Map<String, String> headers,
    String? body,
  }) async {
    final response = await _transport.send(
      MusicFeedHttpRequest(
        method: method,
        url: url,
        headers: headers,
        body: body,
        timeout: timeout,
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        feedHttpFailureMessage(
          response.status,
          authMessage: '汽水音乐暂时无法访问，请稍后重试',
          notFoundMessage: '汽水音乐接口暂时不可用，请稍后重试',
          serverMessage: '汽水音乐暂时不可用，请稍后重试',
          fallbackPrefix: '汽水音乐请求失败',
        ),
      );
    }
    try {
      return decodeMusicFeedObject(
        response.body,
        invalidJsonMessage: '汽水音乐返回数据格式不正确',
        invalidShapeMessage: '汽水音乐返回数据格式不正确',
      );
    } on MusicFeedException catch (error) {
      throw MusicFeedException('BAD_RESPONSE', error.message);
    }
  }

  static const _playlistHeaders = <String, String>{};

  @override
  Future<MusicFeedPlaylistPage> fetchPlaylists({
    int offset = 0,
    int limit = 20,
  }) async {
    final size = limit.clamp(1, 40);
    final identity = await _identityStore.load();
    Object? lastError;
    try {
      final json = await _postJson(
        sodaDiscoverMixUrl(
          now: _now(),
          deviceId: identity.deviceId,
          installId: identity.installId,
          fp: identity.fp,
        ),
        sodaPcHeaders(jsonBody: true),
        const {
          'block_type': 'discover_playlist_mix',
          'feed_discover_extra': <String, dynamic>{},
          'latest_douyin_liked_playlist_show_ts': 0,
          'sub_channel_id': 0,
        },
      );
      final infos = parseSodaDiscoverMixPlaylists(json);
      if (infos.isNotEmpty) {
        final items = _toPlaylists(infos.take(size).toList());
        return MusicFeedPlaylistPage(
          items: items,
          hasMore: json['has_more'] == true,
          nextOffset: offset + items.length,
        );
      }
    } catch (error) {
      lastError = error;
    }
    try {
      final json = await _postJson(
        sodaAppDiscoverUrl(),
        sodaAppHeaders(),
        const {'first_request': true},
      );
      final infos = sodaDiscoverPlaylistInfos(parseSodaDiscover(json));
      if (infos.isNotEmpty) {
        final items = _toPlaylists(infos.take(size).toList());
        return MusicFeedPlaylistPage(
          items: items,
          hasMore: infos.length > size,
          nextOffset: offset + items.length,
        );
      }
    } catch (error) {
      lastError = error;
    }
    if (lastError is MusicFeedException) throw lastError;
    throw const MusicFeedException('UPSTREAM', '汽水音乐推荐歌单暂时不可用，请稍后重试');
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
    final size = limit.clamp(1, 40);
    final json = await _getJson(
      sodaSearchPlaylistUrl(query: keyword, cursor: cursor ?? ''),
      sodaSearchHeaders(),
    );
    final page = parseSodaSearchPlaylists(json);
    final items = _toPlaylists(page.items.take(size).toList());
    final hasMore = page.hasMore && page.nextCursor != null;
    return MusicFeedPlaylistPage(
      items: items,
      hasMore: hasMore,
      nextOffset: offset + items.length,
      nextCursor: hasMore ? page.nextCursor : null,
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
    final count = limit.clamp(1, 200);
    final cursorValue = cursor ?? (offset > 0 ? '$offset' : '');
    try {
      final json = await _postJson(
        sodaAppPlaylistDetailUrl(),
        sodaAppHeaders(),
        {
          'playlist_id': id,
          'playlist_type': 0,
          'cursor': cursorValue,
          'count': count,
        },
      );
      return _toTrackPage(parseSodaPlaylistTrackPage(json), offset: offset);
    } catch (_) {
      final identity = await _identityStore.load();
      final json = await _getJson(
        sodaPlaylistDetailUrl(
          id,
          cursor: cursorValue,
          count: count,
          now: _now(),
          deviceId: identity.deviceId,
          installId: identity.installId,
          fp: identity.fp,
        ),
        sodaPcHeaders(),
      );
      return _toTrackPage(parseSodaPlaylistTrackPage(json), offset: offset);
    }
  }

  List<MusicFeedPlaylist> _toPlaylists(List<SodaPlaylistInfo> infos) => [
    for (final info in infos)
      MusicFeedPlaylist(
        id: info.id,
        title: info.title,
        coverUrl: info.coverUrl,
        coverHeaders: _playlistHeaders,
        trackCount: info.trackCount,
        description: info.description,
      ),
  ];

  MusicFeedPlaylistTrackPage _toTrackPage(
    SodaPlaylistTrackPage page, {
    required int offset,
  }) {
    final info = page.playlist;
    return MusicFeedPlaylistTrackPage(
      items: [for (final track in page.tracks) track.toFeedItem()],
      hasMore: page.nextCursor != null && page.tracks.isNotEmpty,
      nextOffset: offset + page.tracks.length,
      nextCursor: page.nextCursor,
      playlist: info == null
          ? null
          : MusicFeedPlaylist(
              id: info.id,
              title: info.title,
              coverUrl: info.coverUrl,
              coverHeaders: _playlistHeaders,
              trackCount: info.trackCount,
              description: info.description,
            ),
    );
  }

  @override
  Future<MusicFeedChartPage> fetchCharts() async => MusicFeedChartPage(
    items: [
      for (final chart in sodaOfficialCharts)
        MusicFeedChart(
          id: chart.id,
          title: chart.title,
          coverUrl: chart.coverUrl,
          coverHeaders: _playlistHeaders,
          description: chart.description,
        ),
    ],
  );

  @override
  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String chartId, {
    int offset = 0,
    int limit = 100,
  }) async {
    final id = chartId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '榜单标识不能为空');
    }
    final identity = await _identityStore.load();
    final json = await _getJson(
      sodaChartUrl(
        id,
        now: _now(),
        deviceId: identity.deviceId,
        installId: identity.installId,
        fp: identity.fp,
      ),
      sodaPcHeaders(),
    );
    final all = parseSodaChartTracks(json);
    final size = limit.clamp(1, 200);
    final start = offset.clamp(0, all.length);
    final end = (start + size).clamp(0, all.length);
    return MusicFeedChartTrackPage(
      items: [for (final track in all.sublist(start, end)) track.toFeedItem()],
      hasMore: end < all.length,
      nextOffset: end,
    );
  }

  @override
  Future<void> close() async {
    _pool.clear();
    _seoPayloads.clear();
    _seoRequests.clear();
    _lyrics.clear();
    if (_ownsTransport) await _transport.close();
  }
}
