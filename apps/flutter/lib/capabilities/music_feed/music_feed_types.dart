import '../files/app_files.dart';

/// 推荐音源的网络层与数据契约。
///
/// 内置音源默认读取平台公开匿名数据与平台允许的试听片段；用户主动扫码登录后
/// 可携带本机保险库里的登录态，自定义音源只连接用户配置的授权接口。客户端
/// 不包含签名器、VIP 整曲或音频解密逻辑。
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
  const MusicFeedHttpResponse({
    required this.status,
    required this.body,
    this.setCookies = const [],
  });

  final int status;
  final String body;

  /// 响应里的 `Set-Cookie` 原始值（每个头一项）；扫码登录用它保存临时
  /// passport Cookie 并提取登录后的 `sessionid`。
  final List<String> setCookies;
}

/// 可替换的网络层：设备端用 `HttpClient`，测试注入固定样本。
abstract interface class MusicFeedTransport {
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request);

  Future<void> close();
}

class MusicFeedQuery {
  const MusicFeedQuery({
    this.cursor,
    this.limit = 20,
    this.excludeIds = const [],
    this.recentTrackIds = const [],
    this.likedTrackIds = const [],
  });

  final String? cursor;
  final int limit;
  final List<String> excludeIds;
  final List<String> recentTrackIds;
  final List<String> likedTrackIds;
}

class MusicFeedItem {
  const MusicFeedItem({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.duration,
    this.coverUrl,
    this.streamUrl = '',
    this.source,
    this.expiresAt,
    this.headers = const {},
    this.preview = false,
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final Duration? duration;
  final String? coverUrl;

  /// 推荐列表通常不预取播放地址；播放时通过 `resolvePlayback` 获取。
  final String streamUrl;
  final String? source;
  final DateTime? expiresAt;
  final Map<String, String> headers;
  final bool preview;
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
    this.preview = false,
  });

  final String streamUrl;
  final DateTime? expiresAt;
  final Map<String, String> headers;

  /// true 表示平台只返回试听片段（例如会员歌曲的公开试听流）。
  final bool preview;
}

/// 本地推荐条目的播放信息：本地音乐库与已下载音频共用，不经过网络。
class MusicFeedLocalItem {
  const MusicFeedLocalItem({
    required this.id,
    required this.title,
    required this.location,
    this.artist,
    this.album,
    this.source,
    this.duration,
    this.coverUrl,
    this.filePath,
  });

  final String id;
  final String title;
  final String? artist;
  final String? album;
  final String? source;
  final Duration? duration;
  final String? coverUrl;
  final DownloadLocation location;
  final String? filePath;

  /// 与 `MusicTrack.progressKey` 一致：有规范路径按路径，否则按位置。
  String get progressKey {
    final path = filePath?.trim() ?? '';
    if (path.isNotEmpty) return 'file:$path';
    return '${location.kind.name}:${location.value}';
  }
}
