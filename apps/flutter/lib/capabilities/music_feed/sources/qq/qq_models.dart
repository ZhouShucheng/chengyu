import '../../music_feed_types.dart';
import 'qq_endpoints.dart';
import 'qq_protocol.dart';

/// 解析后的 QQ 音乐曲目。
class QqTrack {
  const QqTrack({
    required this.id,
    required this.songId,
    required this.songType,
    required this.title,
    required this.artist,
    this.album,
    this.durationSeconds = 0,
    this.coverUrl,
    this.mediaMid,
    this.sizeTry,
    this.payPlay = false,
    this.collected = false,
  });

  /// 歌曲 MID，作为推荐流与账号库的稳定 id。
  final String id;
  final String songId;
  final int songType;
  final String title;
  final String artist;
  final String? album;
  final int durationSeconds;
  final String? coverUrl;
  final String? mediaMid;

  /// 平台公开试听文件大小（字节）；`0` 表示没有试听文件，`null` 表示未知。
  final int? sizeTry;
  final bool payPlay;
  final bool collected;

  String get resolvedMediaMid {
    final value = mediaMid?.trim() ?? '';
    return value.isEmpty ? id : value;
  }

  MusicFeedItem toFeedItem() => MusicFeedItem(
    id: id,
    title: title,
    artist: artist,
    album: album,
    duration: durationSeconds > 0 ? Duration(seconds: durationSeconds) : null,
    coverUrl: coverUrl,
    coverHeaders: qqCoverHeaders,
    source: 'QQ 音乐',
    collected: collected,
  );
}

QqTrack? parseQqTrack(Object? raw) {
  var map = qqMap(raw);
  if (map == null) return null;
  final wrapped = qqMap(map['track']) ?? qqMap(map['songInfo']);
  if (wrapped != null) {
    // 包装对象可能带 media_state / collected，合并后优先内层曲目字段。
    map = {...map, ...wrapped};
  }
  final mid = qqString(map['mid']) ?? qqString(map['songmid']);
  if (mid == null) return null;
  final title =
      qqString(map['name']) ??
      qqString(map['title']) ??
      qqString(map['songname']);
  if (title == null) return null;

  final singerRaw = map['singer'] ?? map['singers'];
  final artists = <String>[];
  if (singerRaw is List) {
    for (final item in singerRaw) {
      if (item is String) {
        final value = qqString(item);
        if (value != null) artists.add(value);
        continue;
      }
      final singer = qqMap(item);
      if (singer == null) continue;
      final name = qqString(singer['name']) ?? qqString(singer['title']);
      if (name != null) artists.add(name);
    }
  } else if (singerRaw is String) {
    final value = qqString(singerRaw);
    if (value != null) artists.add(value);
  }
  final artist = artists.isEmpty ? '未知歌手' : artists.join(' / ');

  final albumMap = qqMap(map['album']);
  final album =
      qqString(albumMap?['name']) ??
      qqString(albumMap?['title']) ??
      qqString(map['albumname']) ??
      qqString(map['albumName']);
  final albumMid = qqString(albumMap?['mid']) ?? qqString(map['albummid']);
  var coverUrl = qqString(map['cover']) ?? qqString(map['coverUrl']);
  if (coverUrl == null && albumMid != null) {
    coverUrl = qqAlbumCoverUrl(albumMid);
  }

  final file = qqMap(map['file']);
  final mediaMid =
      qqString(file?['media_mid']) ??
      qqString(map['media_mid']) ??
      qqString(map['strMediaMid']) ??
      qqString(map['mediaMid']);
  final sizeTry = qqInt(file?['size_try']) ?? qqInt(map['size_try']);

  final interval = qqInt(map['interval']) ?? qqInt(map['duration']);
  var durationSeconds = interval ?? 0;
  // 部分接口返回毫秒；QQ 常规 interval 为秒。
  if (durationSeconds > 100000) durationSeconds = durationSeconds ~/ 1000;

  final songId = qqIdString(map['id']) ?? '';
  final songType =
      qqInt(map['songtype']) ??
      qqInt(map['songType']) ??
      qqInt(map['type']) ??
      0;
  final pay = qqMap(map['pay']);
  final payPlay =
      (qqInt(pay?['pay_play']) ?? qqInt(map['payplay']) ?? 0) != 0 ||
      map['vip'] == true;
  final collected =
      map['collected'] == true ||
      qqMap(map['media_state'])?['is_collected'] == true;

  return QqTrack(
    id: mid,
    songId: songId,
    songType: songType,
    title: title,
    artist: artist,
    album: album,
    durationSeconds: durationSeconds,
    coverUrl: coverUrl,
    mediaMid: mediaMid,
    sizeTry: sizeTry,
    payPlay: payPlay,
    collected: collected,
  );
}

List<QqTrack> parseQqTracks(Object? raw) {
  final list = qqList(raw);
  if (list == null) return const [];
  final result = <QqTrack>[];
  final seen = <String>{};
  for (final item in list) {
    final track = parseQqTrack(item);
    if (track != null && seen.add(track.id)) result.add(track);
  }
  return result;
}

/// 账号歌单。
class QqAccountPlaylist {
  const QqAccountPlaylist({
    required this.id,
    required this.title,
    this.dirId,
    this.ownerId = '',
    this.ownerName = '',
    this.coverUrl,
    this.trackCount,
    this.isOwned = true,
    this.isLiked = false,
    this.description = '',
  });

  /// 歌单 tid（歌单详情接口的 disstid）。
  final String id;
  final String? dirId;
  final String title;
  final String ownerId;
  final String ownerName;
  final String? coverUrl;
  final int? trackCount;
  final bool isOwned;
  final bool isLiked;
  final String description;

  bool get isEditable => isOwned && !isLiked;

  bool get isReadOnly => !isEditable;

  QqAccountPlaylist copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    String? description,
  }) => QqAccountPlaylist(
    id: id,
    title: title ?? this.title,
    dirId: dirId,
    ownerId: ownerId,
    ownerName: ownerName,
    coverUrl: coverUrl ?? this.coverUrl,
    trackCount: trackCount ?? this.trackCount,
    isOwned: isOwned,
    isLiked: isLiked,
    description: description ?? this.description,
  );
}

class QqAccountPlaylistPage {
  const QqAccountPlaylistPage({
    required this.items,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<QqAccountPlaylist> items;
  final bool hasMore;
  final String nextCursor;
}

class QqAccountTrackPage {
  const QqAccountTrackPage({
    required this.tracks,
    required this.hasMore,
    required this.nextCursor,
    this.playlist,
  });

  final List<QqTrack> tracks;
  final bool hasMore;
  final String nextCursor;
  final QqAccountPlaylist? playlist;
}
