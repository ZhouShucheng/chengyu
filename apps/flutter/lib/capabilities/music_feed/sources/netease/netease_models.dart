import '../../music_feed_types.dart';
import 'netease_endpoints.dart';
import 'netease_protocol.dart';

/// 解析后的网易云音乐曲目。
class NeteaseTrack {
  const NeteaseTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.duration,
    this.coverUrl,
    this.fee = 0,
  });

  /// 歌曲数字 id 的字符串形式，作为推荐流与播放解析的稳定标识。
  final String id;
  final String title;
  final String artist;
  final String? album;
  final Duration? duration;
  final String? coverUrl;
  final int fee;

  /// 匿名标准音质可播放：免费（0 / 8）与会员歌曲公开试听（1）；
  /// 付费专辑（4）等无公开地址的条目排除。
  bool get isAnonymouslyPlayable => fee == 0 || fee == 1 || fee == 8;

  MusicFeedItem toFeedItem() => MusicFeedItem(
    id: id,
    title: title,
    artist: artist,
    album: album,
    duration: duration,
    coverUrl: coverUrl,
    coverHeaders: const {'User-Agent': neteaseUserAgent},
    source: '网易云音乐',
  );
}

NeteaseTrack? parseNeteaseTrack(Object? raw) {
  final map = neteaseMap(raw);
  if (map == null) return null;
  final id = neteaseIdString(map['id']);
  final title = neteaseString(map['name']) ?? neteaseString(map['title']);
  if (id == null || title == null) return null;

  final artistRaw = map['ar'] ?? map['artists'];
  final artists = <String>[];
  if (artistRaw is List) {
    for (final item in artistRaw) {
      if (item is String) {
        final value = neteaseString(item);
        if (value != null) artists.add(value);
        continue;
      }
      final artist = neteaseMap(item);
      final name =
          neteaseString(artist?['name']) ?? neteaseString(artist?['title']);
      if (name != null) artists.add(name);
    }
  } else if (artistRaw is String) {
    final value = neteaseString(artistRaw);
    if (value != null) artists.add(value);
  }
  final artist = artists.isEmpty ? '未知歌手' : artists.join(' / ');

  final albumMap = neteaseMap(map['al']) ?? neteaseMap(map['album']);
  final album = neteaseString(albumMap?['name']);
  final coverUrl = _neteaseTrackCoverUrl(albumMap, map);

  final rawDuration =
      neteaseInt(map['dt']) ??
      neteaseInt(map['duration']) ??
      neteaseInt(map['interval']);
  // 网易云曲目时长字段统一为毫秒；兼容个别接口返回秒值。
  final durationMs = rawDuration == null || rawDuration <= 0
      ? null
      : rawDuration < 1000
      ? rawDuration * 1000
      : rawDuration;
  final duration = durationMs == null
      ? null
      : Duration(milliseconds: durationMs);
  final fee = neteaseInt(map['fee']) ?? 0;

  return NeteaseTrack(
    id: id,
    title: title,
    artist: artist,
    album: album,
    duration: duration,
    coverUrl: coverUrl,
    fee: fee,
  );
}

List<NeteaseTrack> parseNeteaseTracks(Object? raw) {
  final list = neteaseList(raw);
  if (list == null) return const [];
  final result = <NeteaseTrack>[];
  final seen = <String>{};
  for (final item in list) {
    final track = parseNeteaseTrack(item);
    if (track != null && seen.add(track.id)) result.add(track);
  }
  return result;
}

/// 网易云账号歌单。
class NeteaseAccountPlaylist {
  const NeteaseAccountPlaylist({
    required this.id,
    required this.title,
    this.ownerId = '',
    this.ownerName = '',
    this.coverUrl,
    this.trackCount,
    this.isOwned = true,
    this.isLiked = false,
    this.description = '',
  });

  final String id;
  final String title;
  final String ownerId;
  final String ownerName;
  final String? coverUrl;
  final int? trackCount;
  final bool isOwned;
  final bool isLiked;
  final String description;

  /// 「我喜欢的音乐」和自建歌单可写；收藏的歌单只读。
  bool get isEditable => isOwned && !isLiked;

  bool get isReadOnly => !isEditable;

  NeteaseAccountPlaylist copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    String? description,
  }) => NeteaseAccountPlaylist(
    id: id,
    title: title ?? this.title,
    ownerId: ownerId,
    ownerName: ownerName,
    coverUrl: coverUrl ?? this.coverUrl,
    trackCount: trackCount ?? this.trackCount,
    isOwned: isOwned,
    isLiked: isLiked,
    description: description ?? this.description,
  );
}

class NeteaseAccountPlaylistPage {
  const NeteaseAccountPlaylistPage({
    required this.items,
    required this.hasMore,
    required this.nextOffset,
  });

  final List<NeteaseAccountPlaylist> items;
  final bool hasMore;
  final int nextOffset;
}

class NeteaseAccountTrackPage {
  const NeteaseAccountTrackPage({
    required this.tracks,
    required this.hasMore,
    required this.nextOffset,
    this.playlist,
  });

  final List<NeteaseTrack> tracks;
  final bool hasMore;
  final int nextOffset;
  final NeteaseAccountPlaylist? playlist;
}

String? _neteaseTrackCoverUrl(
  Map<String, dynamic>? album,
  Map<String, dynamic> track,
) {
  final candidates = <Object?>[
    album?['picUrl'],
    album?['blurPicUrl'],
    track['picUrl'],
    track['blurPicUrl'],
  ];
  for (final raw in candidates) {
    final url = neteaseCoverUrl(raw);
    if (url != null) return url;
  }
  return null;
}
