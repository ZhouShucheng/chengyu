/// 在线推荐音源的网络层与数据契约。
///
/// 契约见 `docs/music-recommendation.md`；客户端不包含任何平台抓取或解密，
/// 只连接用户配置的授权接口。
class MusicFeedException implements Exception {
  const MusicFeedException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

class MusicFeedHttpRequest {
  const MusicFeedHttpRequest({
    required this.method,
    required this.url,
    this.headers = const {},
    this.body,
    this.timeout = const Duration(seconds: 15),
  });

  final String method;
  final String url;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;
}

class MusicFeedHttpResponse {
  const MusicFeedHttpResponse({required this.status, required this.body});

  final int status;
  final String body;
}

/// 可替换的网络层：设备端用 `HttpClient`，测试注入固定样本。
abstract interface class MusicFeedTransport {
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request);

  Future<void> close();
}

class MusicFeedItem {
  const MusicFeedItem({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.duration,
    this.coverUrl,
    required this.streamUrl,
    this.source,
    this.expiresAt,
    this.headers = const {},
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final Duration? duration;
  final String? coverUrl;
  final String streamUrl;
  final String? source;
  final DateTime? expiresAt;
  final Map<String, String> headers;
}

class MusicFeedPage {
  const MusicFeedPage({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<MusicFeedItem> items;
  final String? nextCursor;
  final bool hasMore;
}

class MusicFeedPlayback {
  const MusicFeedPlayback({
    required this.streamUrl,
    this.expiresAt,
    this.headers = const {},
  });

  final String streamUrl;
  final DateTime? expiresAt;
  final Map<String, String> headers;
}
