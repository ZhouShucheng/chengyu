import 'dart:async';
import 'dart:convert';

import 'music_feed_types.dart';
import 'music_feed_transport.dart';

/// 校验推荐服务地址：只允许 HTTPS；本机联调允许 localhost / 127.0.0.1。
String? validateMusicFeedBaseUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '请填写服务地址';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '服务地址格式不正确';
  if (uri.userInfo.isNotEmpty) return '服务地址不能包含账号信息';
  if (uri.hasQuery || uri.hasFragment) return '服务地址不能带查询参数或片段';
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && _isLoopback(uri.host)) return null;
  return '服务地址必须使用 HTTPS（本机联调可用 localhost）';
}

/// 校验媒体 / 封面地址：拒绝 file、javascript 等非网络地址。
String? validateMusicFeedMediaUrl(String raw, {required String label}) {
  final value = raw.trim();
  if (value.isEmpty) return '$label不能为空';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '$label格式不正确';
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && _isLoopback(uri.host)) return null;
  return '$label必须使用 HTTPS';
}

bool _isLoopback(String host) {
  final lower = host.toLowerCase();
  return lower == 'localhost' || lower == '127.0.0.1' || lower == '::1';
}

class MusicFeedClient {
  MusicFeedClient({
    required String baseUrl,
    required String token,
    MusicFeedTransport? transport,
    this.timeout = const Duration(seconds: 15),
  }) : _baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       _token = token.trim(),
       _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null;

  final String _baseUrl;
  final String _token;
  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final Duration timeout;

  Future<MusicFeedPage> fetchRecommendations({
    String? cursor,
    int limit = 20,
    List<String> excludeIds = const [],
    List<String> recentTrackIds = const [],
    List<String> likedTrackIds = const [],
  }) async {
    _validateConfig();
    final payload = await _send(
      'POST',
      '/v1/recommendations',
      body: {
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        'limit': limit.clamp(1, 50),
        'excludeIds': excludeIds.take(200).toList(),
        'recentTrackIds': recentTrackIds.take(100).toList(),
        'likedTrackIds': likedTrackIds.take(100).toList(),
      },
    );
    final items = <MusicFeedItem>[];
    final rawItems = payload['items'];
    if (rawItems is! List) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐服务响应格式不正确');
    }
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

  Future<int> testConnection() async {
    final page = await fetchRecommendations(limit: 1);
    return page.items.length;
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
        _statusMessage(response.status),
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐服务响应不是合法 JSON');
    }
    if (decoded is! Map) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐服务响应格式不正确');
    }
    return decoded.cast<String, dynamic>();
  }

  static String _statusMessage(int status) => switch (status) {
    401 || 403 => '鉴权失败，请检查访问 Token',
    404 => '接口地址不存在，请检查服务地址',
    408 => '推荐服务响应超时，请稍后重试',
    429 => '请求过于频繁，请稍后重试',
    >= 500 => '推荐服务暂时不可用，请稍后重试',
    _ => '请求失败（$status）',
  };

  static MusicFeedItem _parseItem(Map<String, dynamic> json) {
    final id = _string(json['id']);
    final title = _string(json['title']);
    final artist = _string(json['artist']);
    if (id == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少 id');
    }
    if (title == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少标题');
    }
    if (artist == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少作者');
    }
    final streamUrl = _string(json['streamUrl']);
    if (streamUrl == null) {
      throw const MusicFeedException('BAD_RESPONSE', '推荐歌曲缺少播放地址');
    }
    final streamError = validateMusicFeedMediaUrl(streamUrl, label: '播放地址');
    if (streamError != null) {
      throw MusicFeedException('BAD_RESPONSE', streamError);
    }
    final coverUrl = _string(json['coverUrl']);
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
      album: _string(json['album']),
      duration: duration,
      coverUrl: coverUrl,
      streamUrl: streamUrl,
      source: _string(json['source']),
      expiresAt: _parseDate(json['expiresAt']),
      headers: _parseHeaders(json['headers']),
    );
  }

  static MusicFeedPlayback _parsePlayback(
    Map<String, dynamic> json, {
    required String label,
  }) {
    final streamUrl = _string(json['streamUrl']);
    if (streamUrl == null) {
      throw MusicFeedException('BAD_RESPONSE', '$label缺少播放地址');
    }
    final error = validateMusicFeedMediaUrl(streamUrl, label: label);
    if (error != null) throw MusicFeedException('BAD_RESPONSE', error);
    return MusicFeedPlayback(
      streamUrl: streamUrl,
      expiresAt: _parseDate(json['expiresAt']),
      headers: _parseHeaders(json['headers']),
    );
  }

  static String? _string(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  static Map<String, String> _parseHeaders(Object? raw) {
    if (raw == null) return const {};
    if (raw is! Map) {
      throw const MusicFeedException('BAD_RESPONSE', '播放请求头格式不正确');
    }
    if (raw.length > 32) {
      throw const MusicFeedException('BAD_RESPONSE', '播放请求头数量过多');
    }
    final headers = <String, String>{};
    for (final entry in raw.entries) {
      final name = entry.key;
      final value = entry.value;
      if (name is! String ||
          name.trim().isEmpty ||
          value is! String ||
          name.contains('\n') ||
          name.contains('\r') ||
          value.contains('\n') ||
          value.contains('\r')) {
        throw const MusicFeedException('BAD_RESPONSE', '播放请求头格式不正确');
      }
      headers[name.trim()] = value;
    }
    return headers;
  }

  Future<void> close() async {
    if (_ownsTransport) await _transport.close();
  }
}
