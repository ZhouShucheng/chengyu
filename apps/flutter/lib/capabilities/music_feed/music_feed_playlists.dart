import 'music_feed_types.dart';

/// 平台公开推荐歌单：只保留列表卡片与详情头部需要的字段。
class MusicFeedPlaylist {
  const MusicFeedPlaylist({
    required this.id,
    required this.title,
    this.coverUrl,
    this.coverHeaders = const {},
    this.trackCount,
    this.playCount,
    this.owner,
    this.description,
  });

  final String id;
  final String title;
  final String? coverUrl;

  /// 加载封面图时附加的请求头（例如网易云要求浏览器 UA）。
  final Map<String, String> coverHeaders;

  /// 歌单歌曲数；平台没有返回时为空。
  final int? trackCount;

  /// 播放量；目前只有网易云匿名推荐歌单返回。
  final int? playCount;

  /// 歌单作者 / 维护者昵称；平台没有返回时为空。
  final String? owner;

  final String? description;

  MusicFeedPlaylist copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    int? playCount,
    String? owner,
    String? description,
  }) => MusicFeedPlaylist(
    id: id,
    title: title ?? this.title,
    coverUrl: coverUrl ?? this.coverUrl,
    coverHeaders: coverHeaders,
    trackCount: trackCount ?? this.trackCount,
    playCount: playCount ?? this.playCount,
    owner: owner ?? this.owner,
    description: description ?? this.description,
  );
}

/// 一页推荐歌单。
class MusicFeedPlaylistPage {
  const MusicFeedPlaylistPage({
    required this.items,
    this.hasMore = false,
    this.nextOffset = 0,
    this.nextCursor,
  });

  final List<MusicFeedPlaylist> items;

  /// 是否还有下一批（用于「换一批」与「查看更多」）。
  final bool hasMore;
  final int nextOffset;

  /// 平台使用游标翻页时的下一页游标（例如汽水搜索、QQ 搜索页号）。
  final String? nextCursor;
}

/// 歌单歌曲的一页；[playlist] 是平台随详情返回的歌单信息（例如 QQ 的
/// `dirinfo`），用于给列表卡片补封面与歌曲数。
class MusicFeedPlaylistTrackPage {
  const MusicFeedPlaylistTrackPage({
    required this.items,
    this.hasMore = false,
    this.nextOffset = 0,
    this.nextCursor,
    this.playlist,
  });

  final List<MusicFeedItem> items;
  final bool hasMore;
  final int nextOffset;

  /// 汽水 App 歌单详情使用游标翻页；其它平台为空。
  final String? nextCursor;

  final MusicFeedPlaylist? playlist;
}

/// 可选能力：平台公开匿名推荐歌单列表与歌单歌曲。
///
/// 只有支持在线推荐的音源实现该接口；本地 / 自定义音源不实现，界面按不可用
/// 处理。实现必须只使用平台公开数据，不携带账号私有接口。
abstract interface class MusicFeedPlaylistSource {
  Future<MusicFeedPlaylistPage> fetchPlaylists({
    int offset = 0,
    int limit = 20,
  });

  /// 平台公开匿名歌单搜索（搜平台全部公开歌单，不读账号私有歌单）。
  Future<MusicFeedPlaylistPage> searchPlaylists(
    String query, {
    int offset = 0,
    int limit = 20,
    String? cursor,
  });

  Future<MusicFeedPlaylistTrackPage> fetchPlaylistTracks(
    String playlistId, {
    int offset = 0,
    int limit = 100,
    String? cursor,
  });
}
