import '../../music_feed_playlists.dart';
import '../../music_feed_types.dart';
import 'bilibili_endpoints.dart';
import 'bilibili_protocol.dart';

/// 解析后的 B 站视频曲目：一个视频（bvid）对应一首歌，播放第一 P。
class BilibiliVideo {
  const BilibiliVideo({
    required this.bvid,
    this.aid,
    this.cid,
    required this.title,
    required this.artist,
    this.duration,
    this.coverUrl,
    this.tid,
    this.tname,
    this.playCount,
    this.description,
  });

  final String bvid;
  final int? aid;
  final int? cid;
  final String title;
  final String artist;
  final Duration? duration;
  final String? coverUrl;
  final int? tid;
  final String? tname;
  final int? playCount;
  final String? description;

  MusicFeedItem toFeedItem() => MusicFeedItem(
    id: bvid,
    title: title,
    artist: artist.trim().isEmpty ? '未知 UP 主' : artist.trim(),
    duration: duration,
    coverUrl: coverUrl,
    coverHeaders: bilibiliCoverHeaders,
    source: 'B 站',
  );
}

BilibiliVideo? parseBilibiliVideo(Object? raw, {String? fallbackArtist}) {
  final map = bilibiliMap(raw);
  if (map == null) return null;
  final bvid =
      bilibiliString(map['bvid']) ??
      bilibiliString(map['bv_id']) ??
      bilibiliString(bilibiliMap(map['arc'])?['bvid']);
  if (bvid == null) return null;
  final title =
      bilibiliString(map['title']) ??
      bilibiliString(bilibiliMap(map['arc'])?['title']);
  if (title == null) return null;
  final aid =
      bilibiliInt(map['aid']) ??
      bilibiliInt(bilibiliMap(map['arc'])?['aid']) ??
      bilibiliInt(map['id']);
  final pages = bilibiliList(map['pages']);
  final cid =
      bilibiliInt(map['cid']) ??
      bilibiliInt(bilibiliMap(map['arc'])?['cid']) ??
      (pages == null || pages.isEmpty
          ? null
          : bilibiliInt(bilibiliMap(pages.first)?['cid']));
  final owner = bilibiliMap(map['owner']);
  final upper = bilibiliMap(map['upper']);
  final author = bilibiliMap(map['author']);
  final arc = bilibiliMap(map['arc']);
  final arcAuthor = bilibiliMap(arc?['author']);
  final artist =
      bilibiliString(owner?['name']) ??
      bilibiliString(upper?['name']) ??
      bilibiliString(map['author']) ??
      bilibiliString(author?['name']) ??
      bilibiliString(arcAuthor?['name']) ??
      bilibiliString(fallbackArtist) ??
      '';
  final coverRaw =
      map['pic'] ??
      map['cover'] ??
      arc?['pic'] ??
      bilibiliMap(map['cnt_info'])?['cover'];
  final coverUrl = bilibiliNormalizeMediaUrl(
    coverRaw is String ? coverRaw : null,
  );
  final duration = _parseDuration(map['duration'] ?? arc?['duration']);
  final tid = bilibiliInt(map['tid']) ?? bilibiliInt(arc?['type_id']);
  final tname =
      bilibiliString(map['tname']) ??
      bilibiliString(arc?['type_name']) ??
      bilibiliString(map['typename']);
  final stat = bilibiliMap(map['stat']);
  final cntInfo = bilibiliMap(map['cnt_info']);
  final playCount =
      bilibiliInt(stat?['view']) ??
      bilibiliInt(map['play']) ??
      bilibiliInt(cntInfo?['play']);
  final description =
      bilibiliString(map['desc']) ?? bilibiliString(map['description']);
  return BilibiliVideo(
    bvid: bvid,
    aid: aid,
    cid: cid,
    title: title,
    artist: artist,
    duration: duration,
    coverUrl: coverUrl,
    tid: tid,
    tname: tname,
    playCount: playCount,
    description: description,
  );
}

List<BilibiliVideo> parseBilibiliVideos(Object? raw, {String? fallbackArtist}) {
  final list = bilibiliList(raw);
  if (list == null) return const [];
  final result = <BilibiliVideo>[];
  final seen = <String>{};
  for (final item in list) {
    final video = parseBilibiliVideo(item, fallbackArtist: fallbackArtist);
    if (video != null && seen.add(video.bvid)) result.add(video);
  }
  return result;
}

Duration? _parseDuration(Object? raw) {
  if (raw is num) {
    final seconds = raw.toInt();
    return seconds > 0 ? Duration(seconds: seconds) : null;
  }
  if (raw is String) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final numeric = int.tryParse(text);
    if (numeric != null) {
      return numeric > 0 ? Duration(seconds: numeric) : null;
    }
    final parts = text.split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    var total = 0;
    for (final part in parts) {
      final value = int.tryParse(part.trim());
      if (value == null || value < 0) return null;
      total = total * 60 + value;
    }
    return total > 0 ? Duration(seconds: total) : null;
  }
  return null;
}

/// 公开视频合集（ugc_season）：作为 B 站的「歌单」。
class BilibiliSeason {
  const BilibiliSeason({
    required this.id,
    required this.mid,
    required this.title,
    this.coverUrl,
    this.ownerName,
    this.episodeCount,
    this.description,
  });

  final String id;
  final String mid;
  final String title;
  final String? coverUrl;
  final String? ownerName;
  final int? episodeCount;
  final String? description;

  String get playlistId => '$mid:$id';

  MusicFeedPlaylist toPlaylist() => MusicFeedPlaylist(
    id: playlistId,
    title: title,
    coverUrl: coverUrl,
    coverHeaders: bilibiliCoverHeaders,
    trackCount: episodeCount,
    owner: ownerName,
    description: description,
  );
}

BilibiliSeason? parseBilibiliSeasonFromView(Object? viewData) {
  final data = bilibiliMap(viewData);
  if (data == null) return null;
  final season = bilibiliMap(data['ugc_season']);
  if (season == null) return null;
  final id = bilibiliIdString(season['id']);
  if (id == null) return null;
  final owner = bilibiliMap(data['owner']);
  final mid =
      bilibiliIdString(season['mid']) ??
      bilibiliIdString(owner?['mid']) ??
      bilibiliIdString(data['mid']);
  final title = bilibiliString(season['title']);
  if (mid == null || title == null) return null;
  final sections = bilibiliList(season['sections']);
  var episodeCount = bilibiliInt(season['ep_count']);
  if (episodeCount == null && sections != null) {
    var count = 0;
    for (final section in sections) {
      count += bilibiliList(bilibiliMap(section)?['episodes'])?.length ?? 0;
    }
    if (count > 0) episodeCount = count;
  }
  String? coverRaw = bilibiliString(season['cover']);
  if (coverRaw == null && sections != null && sections.isNotEmpty) {
    final episodes = bilibiliList(bilibiliMap(sections.first)?['episodes']);
    if (episodes != null && episodes.isNotEmpty) {
      final ep = bilibiliMap(episodes.first);
      coverRaw =
          bilibiliString(ep?['cover']) ??
          bilibiliString(bilibiliMap(ep?['arc'])?['pic']);
    }
  }
  return BilibiliSeason(
    id: id,
    mid: mid,
    title: title,
    coverUrl: bilibiliNormalizeMediaUrl(coverRaw),
    ownerName: bilibiliString(owner?['name']),
    episodeCount: episodeCount,
    description: bilibiliString(season['intro']),
  );
}

/// B 站账号收藏夹。
class BilibiliFavoriteFolder {
  const BilibiliFavoriteFolder({
    required this.id,
    required this.title,
    this.coverUrl,
    this.trackCount,
    this.description = '',
  });

  final String id;
  final String title;
  final String? coverUrl;
  final int? trackCount;
  final String description;

  bool get isDefaultTitle => title.trim() == '默认收藏夹';

  BilibiliFavoriteFolder copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    String? description,
  }) => BilibiliFavoriteFolder(
    id: id,
    title: title ?? this.title,
    coverUrl: coverUrl ?? this.coverUrl,
    trackCount: trackCount ?? this.trackCount,
    description: description ?? this.description,
  );

  MusicFeedPlaylist toPlaylist() => MusicFeedPlaylist(
    id: id,
    title: title,
    coverUrl: coverUrl,
    coverHeaders: bilibiliCoverHeaders,
    trackCount: trackCount,
    description: description,
  );
}

BilibiliFavoriteFolder? parseBilibiliFolder(Object? raw) {
  final map = bilibiliMap(raw);
  if (map == null) return null;
  final id =
      bilibiliIdString(map['id']) ??
      bilibiliIdString(map['fid']) ??
      bilibiliIdString(map['media_id']);
  final title = bilibiliString(map['title']);
  if (id == null || title == null) return null;
  final coverRaw =
      bilibiliString(map['cover']) ??
      bilibiliString(map['pic']) ??
      bilibiliString(map['cover_url']);
  return BilibiliFavoriteFolder(
    id: id,
    title: title,
    coverUrl: bilibiliNormalizeMediaUrl(coverRaw),
    trackCount:
        bilibiliInt(map['media_count']) ??
        bilibiliInt(map['count']) ??
        bilibiliInt(map['trackCount']),
    description:
        bilibiliString(map['intro']) ??
        bilibiliString(map['description']) ??
        '',
  );
}

class BilibiliFolderPage {
  const BilibiliFolderPage({
    required this.items,
    this.hasMore = false,
    this.nextOffset = 0,
  });

  final List<BilibiliFavoriteFolder> items;
  final bool hasMore;
  final int nextOffset;
}

class BilibiliAccountTrackPage {
  const BilibiliAccountTrackPage({
    required this.videos,
    this.hasMore = false,
    this.nextOffset = 0,
    this.folder,
  });

  final List<BilibiliVideo> videos;
  final bool hasMore;
  final int nextOffset;
  final BilibiliFavoriteFolder? folder;
}

class BilibiliProfile {
  const BilibiliProfile({
    required this.mid,
    required this.nickname,
    this.avatarUrl = '',
    this.isVip = false,
    this.vipStage = '',
  });

  final String mid;
  final String nickname;
  final String avatarUrl;
  final bool isVip;
  final String vipStage;
}
