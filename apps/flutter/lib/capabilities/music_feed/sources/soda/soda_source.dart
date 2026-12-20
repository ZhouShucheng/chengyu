import 'dart:convert';

import '../../music_feed_http.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import '../../shared/music_feed_validation.dart';
import 'soda_endpoints.dart';
import 'soda_models.dart';

/// 汽水音乐公开推荐音源：只访问公开匿名榜单、发现页推荐歌单与公开歌曲详情 /
/// 播放信息接口，不携带 Cookie，不使用签名器、VIP 整曲接口或音频解密。
class SodaMusicFeedSource implements MusicFeedSource {
  SodaMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 15),
    this.maxPlaylists = 2,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _pool = MusicFeedPool(now: now);

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'soda',
    name: '汽水音乐',
    description: '热歌榜与推荐歌单；免费歌曲完整播放，会员歌曲仅试听片段',
    requiresConfig: false,
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final MusicFeedPool _pool;
  final Duration timeout;
  final int maxPlaylists;

  Future<void>? _poolLoading;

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
    List<SodaTrack> hot = const [];
    Object? hotError;
    try {
      final json = await _getJson(
        sodaChartUrl(sodaHotChartId, now: _now()),
        sodaPcHeaders(),
      );
      hot = parseSodaChartTracks(json);
    } catch (error) {
      hotError = error;
    }

    final playlistTracks = <SodaTrack>[];
    Object? playlistError;
    try {
      final discover = await _postJson(
        sodaDiscoverMixUrl(now: _now()),
        sodaPcHeaders(jsonBody: true),
        const {
          'block_type': 'discover_playlist_mix',
          'feed_discover_extra': <String, dynamic>{},
          'latest_douyin_liked_playlist_show_ts': 0,
          'sub_channel_id': 0,
        },
      );
      final playlistIds = parseSodaDiscoverPlaylistIds(discover);
      for (final playlistId in playlistIds.take(maxPlaylists.clamp(0, 5))) {
        try {
          final detail = await _getJson(
            sodaPlaylistDetailUrl(playlistId, now: _now()),
            sodaPcHeaders(),
          );
          playlistTracks.addAll(parseSodaPlaylistTracks(detail));
        } catch (error) {
          playlistError ??= error;
        }
      }
    } catch (error) {
      playlistError = error;
    }

    final mixed = _mixTracks(hot, playlistTracks);
    if (mixed.isEmpty) {
      final error = hotError ?? playlistError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', '汽水音乐推荐暂时不可用，请稍后重试');
    }
    _pool.replace(mixed.map((track) => track.toFeedItem()).toList());
  }

  List<SodaTrack> _mixTracks(List<SodaTrack> hot, List<SodaTrack> playlists) {
    final result = <SodaTrack>[];
    final seen = <String>{};
    void add(SodaTrack track) {
      if (seen.add(track.id)) result.add(track);
    }

    var hotIndex = 0;
    var playlistIndex = 0;
    while (hotIndex < hot.length || playlistIndex < playlists.length) {
      for (var i = 0; i < 2 && hotIndex < hot.length; i += 1) {
        add(hot[hotIndex]);
        hotIndex += 1;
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
      final seo = await _getJson(sodaSeoTrackUrl(id), sodaWebHeaders());
      payload = parseSodaTrackPayload(seo);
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

  @override
  Future<void> close() async {
    _pool.clear();
    if (_ownsTransport) await _transport.close();
  }
}
