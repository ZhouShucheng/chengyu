import 'dart:typed_data';

import '../files/app_files.dart';

/// 推荐音源的网络层与数据契约。
///
/// 内置音源只读取平台公开匿名数据与平台允许的试听片段；自定义音源只连接用户
/// 配置的授权接口。客户端不包含账号 Cookie、签名器、VIP 整曲或音频解密逻辑。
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
    this.followRedirects = true,
    this.maxRedirects = 5,
    this.maxBodyBytes,
  });

  final String method;
  final String url;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;

  /// 登录 OAuth 等流程需要读取 302 Location，不能自动跟随跳转。
  final bool followRedirects;
  final int maxRedirects;

  /// 单次响应体大小上限（字节）；为空时使用传输层默认值（JSON 2 MB）。
  /// 封面等二进制下载可单独放宽，不影响普通接口限制。
  final int? maxBodyBytes;
}

class MusicFeedHttpResponse {
  const MusicFeedHttpResponse({
    required this.status,
    required this.body,
    this.headers = const {},
    this.bodyBytes,
    this.setCookies = const [],
  });

  final int status;
  final String body;

  /// 响应头（名称小写）；平台登录换票等场景需要读取指定响应头。
  final Map<String, String> headers;

  /// 原始响应字节；QQ 登录二维码图片与 ag-1 响应解码需要。
  final Uint8List? bodyBytes;

  /// 原始 Set-Cookie 列表（保留多条同名字段）。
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
    this.coverHeaders = const {},
    this.streamUrl = '',
    this.source,
    this.expiresAt,
    this.headers = const {},
    this.preview = false,
    this.collected = false,
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final Duration? duration;
  final String? coverUrl;

  /// 加载封面图时附加的请求头（例如平台 CDN 要求浏览器 UA）。
  final Map<String, String> coverHeaders;

  /// 推荐列表通常不预取播放地址；播放时通过 `resolvePlayback` 获取。
  final String streamUrl;
  final String? source;
  final DateTime? expiresAt;
  final Map<String, String> headers;
  final bool preview;

  /// 平台返回的账号收藏状态；仅汽水车机账号等支持收藏同步的来源有值。
  final bool collected;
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

/// 歌词的一行：行级时间轴与去标签后的正文。
class MusicFeedLyricLine {
  const MusicFeedLyricLine({
    required this.start,
    required this.text,
    this.duration,
  });

  final Duration start;
  final Duration? duration;
  final String text;
}

/// 平台公开接口返回的歌词；目前用于汽水推荐的 KRC 行级时间轴。
class MusicFeedLyrics {
  const MusicFeedLyrics({required this.lines, this.type = ''});

  final List<MusicFeedLyricLine> lines;
  final String type;

  bool get isEmpty => lines.isEmpty;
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
