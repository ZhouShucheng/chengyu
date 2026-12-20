import 'dart:convert';

import '../../music_feed_http.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_validation.dart';

/// 用户配置的授权在线推荐服务（`/v1/recommendations` + `/v1/tracks/{id}/playback`）。
class CustomContractSource implements MusicFeedSource {
  CustomContractSource({
    required String baseUrl,
    required String token,
    MusicFeedTransport? transport,
    this.timeout = const Duration(seconds: 15),
  }) : _baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       _token = token.trim(),
       _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null;

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'custom',
    name: '自定义授权音源',
    description: '连接你配置的授权推荐接口，需要服务地址与访问 Token',
    requiresConfig: true,
  );

  final String _baseUrl;
  final String _token;
  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final Duration timeout;

  @override
  MusicFeedSourceInfo get info => CustomContractSource.sourceInfo;

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async {
    _validateConfig();
    final payload = await _send(
      'POST',
      '/v1/recommendations',
      body: {
        if (query.cursor != null && query.cursor!.isNotEmpty)
          'cursor': query.cursor,
        'limit': query.limit.clamp(1, 50),
        'excludeIds': query.excludeIds.take(200).toList(),
        'recentTrackIds': query.recentTrackIds.take(100).toList(),
        'likedTrackIds': query.likedTrackIds.take(100).toList(),
      },
    );
    final rawItems = payload['items'];
    if (rawItems is! List) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐服务响应格式不正确');
    }
    final items = <MusicFeedItem>[];
    for (final raw in rawItems) {
      if (raw is! Map) {
        throw const MusicFeedException('BAD_RESPONSE', '推荐服务返回了无效的歌曲条目');
      }
      items.add(_parseItem(raw.cast<String, dynamic>()));
    }
    final rawCursor = payload['nextCursor'];
    final nextCursor = rawCursor is String && rawCursor.trim().isNotEmpty
        ? rawCursor.trim()
        : null;
    final rawHasMore = payload['hasMore'];
    return MusicFeedPage(
      items: List.unmodifiable(items),
      nextCursor: nextCursor,
      hasMore: rawHasMore is bool ? rawHasMore : nextCursor != null,
    );
  }

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async {
    _validateConfig();
    final id = trackId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌曲标识不能为空');
    }
    final payload = await _send(
      'POST',
      '/v1/tracks/${Uri.encodeComponent(id)}/playback',
    );
    return _parsePlayback(payload, label: '播放地址');
  }

  void _validateConfig() {
    final urlError = validateMusicFeedBaseUrl(_baseUrl);
    if (urlError != null) throw MusicFeedException('INVALID_CONFIG', urlError);
    if (_token.isEmpty) {
      throw const MusicFeedException('INVALID_CONFIG', '请填写访问 Token');
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await _transport.send(
      MusicFeedHttpRequest(
        method: method,
        url: '$_baseUrl$path',
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
          if (body != null) 'Content-Type': 'application/json',
        },
        body: body == null ? null : jsonEncode(body),
        timeout: timeout,
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        feedHttpFailureMessage(response.status),
      );
    }
    return decodeMusicFeedObject(response.body);
  }

  MusicFeedItem _parseItem(Map<String, dynamic> json) {
    final id = musicFeedString(json['id']);
    final title = musicFeedString(json['title']);
    final artist = musicFeedString(json['artist']);
    if (id == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少 id');
    }
    if (title == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少标题');
    }
    if (artist == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少作者');
    }
    final streamUrl = musicFeedString(json['streamUrl']);
    if (streamUrl != null) {
      final streamError = validateMusicFeedMediaUrl(streamUrl, label: '播放地址');
      if (streamError != null) {
        throw MusicFeedException('BAD_RESPONSE', streamError);
      }
    }
    final coverUrl = musicFeedString(json['coverUrl']);
    if (coverUrl != null) {
      final coverError = validateMusicFeedMediaUrl(coverUrl, label: '封面地址');
      if (coverError != null) {
        throw MusicFeedException('BAD_RESPONSE', coverError);
      }
    }
    final rawDuration = json['durationMs'];
    final duration = rawDuration is num && rawDuration > 0
        ? Duration(milliseconds: rawDuration.round())
        : null;
    return MusicFeedItem(
      id: id,
      title: title,
      artist: artist,
      album: musicFeedString(json['album']),
      duration: duration,
      coverUrl: coverUrl,
      streamUrl: streamUrl ?? '',
      source: musicFeedString(json['source']),
      expiresAt: parseMusicFeedDate(json['expiresAt']),
      headers: parseMusicFeedHeaders(json['headers']),
      preview: json['preview'] == true,
    );
  }

  MusicFeedPlayback _parsePlayback(
    Map<String, dynamic> json, {
    required String label,
  }) {
    final streamUrl = musicFeedString(json['streamUrl']);
    if (streamUrl == null) {
      throw MusicFeedException('BAD_RESPONSE', '$label缺少播放地址');
    }
    final error = validateMusicFeedMediaUrl(streamUrl, label: label);
    if (error != null) throw MusicFeedException('BAD_RESPONSE', error);
    return MusicFeedPlayback(
      streamUrl: streamUrl,
      expiresAt: parseMusicFeedDate(json['expiresAt']),
      headers: parseMusicFeedHeaders(json['headers']),
      preview: json['preview'] == true,
    );
  }

  @override
  Future<void> close() async {
    if (_ownsTransport) await _transport.close();
  }
}
