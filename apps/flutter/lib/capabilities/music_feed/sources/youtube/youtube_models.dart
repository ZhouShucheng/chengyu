import '../../music_feed_playlists.dart';
import '../../music_feed_types.dart';
import 'youtube_endpoints.dart';
import 'youtube_protocol.dart';

/// 解析后的 YouTube 视频曲目：一个视频（videoId）对应一首歌。
class YoutubeVideo {
  const YoutubeVideo({
    required this.videoId,
    required this.title,
    required this.artist,
    this.duration,
    this.coverUrl,
    this.live = false,
    this.setVideoId,
  });

  final String videoId;
  final String title;
  final String artist;
  final Duration? duration;
  final String? coverUrl;

  /// 直播 / 首播等不可按需播放的条目；发现推荐时过滤。
  final bool live;

  /// 歌单曲目条目 id；移除重复视频时由平台接口使用。
  final String? setVideoId;

  MusicFeedItem toFeedItem() => MusicFeedItem(
    id: videoId,
    title: title,
    artist: artist.trim().isEmpty ? '未知频道' : artist.trim(),
    duration: duration,
    coverUrl: coverUrl,
    coverHeaders: youtubeCoverHeaders,
    source: 'YouTube',
  );
}

/// 公开 / 账号播放列表。
class YoutubePlaylist {
  const YoutubePlaylist({
    required this.id,
    required this.title,
    this.coverUrl,
    this.trackCount,
    this.owner,
    this.description,
  });

  final String id;
  final String title;
  final String? coverUrl;
  final int? trackCount;
  final String? owner;
  final String? description;

  MusicFeedPlaylist toPlaylist() => MusicFeedPlaylist(
    id: id,
    title: title,
    coverUrl: coverUrl,
    coverHeaders: youtubeCoverHeaders,
    trackCount: trackCount,
    owner: owner,
    description: description,
  );

  YoutubePlaylist copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    String? owner,
    String? description,
  }) => YoutubePlaylist(
    id: id,
    title: title ?? this.title,
    coverUrl: coverUrl ?? this.coverUrl,
    trackCount: trackCount ?? this.trackCount,
    owner: owner ?? this.owner,
    description: description ?? this.description,
  );
}

class YoutubeProfile {
  const YoutubeProfile({
    required this.channelId,
    required this.nickname,
    this.avatarUrl = '',
  });

  final String channelId;
  final String nickname;
  final String avatarUrl;
}

class YoutubeVideoPage {
  const YoutubeVideoPage({
    required this.videos,
    this.hasMore = false,
    this.nextOffset = 0,
    this.nextCursor,
  });

  final List<YoutubeVideo> videos;
  final bool hasMore;
  final int nextOffset;
  final String? nextCursor;
}

/// 解析任意文本节点：字符串 / simpleText / content / runs。
String? youtubeText(Object? raw) {
  if (raw == null) return null;
  if (raw is String) return youtubeString(raw);
  if (raw is Map) {
    final map = raw.cast<String, dynamic>();
    final direct =
        youtubeString(map['simpleText']) ??
        youtubeString(map['content']) ??
        youtubeString(map['text']);
    if (direct != null) return direct;
    final runs = youtubeList(map['runs']);
    if (runs != null) {
      final buffer = StringBuffer();
      for (final rawRun in runs) {
        final run = youtubeMap(rawRun);
        final text = youtubeString(run?['text']);
        if (text != null) buffer.write(text);
      }
      final joined = buffer.toString().trim();
      if (joined.isNotEmpty) return joined;
    }
  }
  return null;
}

/// 从 thumbnail / sources 结构中取最后一张可用封面。
String? youtubeCoverFrom(Object? raw) {
  String? found;
  void walk(Object? node) {
    if (node is Map) {
      final map = node.cast<String, dynamic>();
      final url = youtubeString(map['url']);
      if (url != null) {
        final normalized = youtubeNormalizeCoverUrl(url);
        if (normalized != null) found = normalized;
      }
      for (final value in map.values) {
        walk(value);
      }
    } else if (node is List) {
      for (final value in node) {
        walk(value);
      }
    }
  }

  walk(raw);
  return found;
}

/// 在对象树里查找第一个满足条件的值。
Object? youtubeFindValue(
  Object? root,
  bool Function(String key, Object? value) test,
) {
  if (root is Map) {
    for (final entry in root.entries) {
      if (test(entry.key.toString(), entry.value)) return entry.value;
      final nested = youtubeFindValue(entry.value, test);
      if (nested != null) return nested;
    }
  } else if (root is List) {
    for (final item in root) {
      final nested = youtubeFindValue(item, test);
      if (nested != null) return nested;
    }
  }
  return null;
}

Map<String, dynamic>? youtubeFindMap(Object? root, String key) =>
    youtubeMap(youtubeFindValue(root, (name, _) => name == key));

/// 按文档顺序提取所有视频与播放列表条目。
List<YoutubeVideo> parseYoutubeVideos(
  Object? root, {
  bool includeLive = false,
}) {
  final result = <YoutubeVideo>[];
  final seen = <String>{};
  void add(YoutubeVideo? video) {
    if (video == null) return;
    if (!includeLive && video.live) return;
    if (seen.add(video.videoId)) result.add(video);
  }

  void walk(Object? node) {
    if (node is List) {
      for (final item in node) {
        walk(item);
      }
      return;
    }
    if (node is! Map) return;
    final map = node.cast<String, dynamic>();
    if (map['videoRenderer'] is Map) {
      add(parseYoutubeVideoRenderer(map['videoRenderer']));
      return;
    }
    if (map['playlistVideoRenderer'] is Map) {
      add(parseYoutubePlaylistVideoRenderer(map['playlistVideoRenderer']));
      return;
    }
    if (map['shortsLockupViewModel'] is Map) {
      add(parseYoutubeShortsLockup(map['shortsLockupViewModel']));
      return;
    }
    if (map['lockupViewModel'] is Map) {
      final lockup = map['lockupViewModel'];
      if (!_isPlaylistLockup(lockup)) {
        add(parseYoutubeVideoLockup(lockup));
        return;
      }
      // 播放列表卡片不在此函数里解析成视频。
    }
    for (final value in map.values) {
      walk(value);
    }
  }

  walk(root);
  return result;
}

/// 按文档顺序提取播放列表卡片（搜索 / 推荐歌单 / 账号歌单）。
List<YoutubePlaylist> parseYoutubePlaylists(Object? root) {
  final result = <YoutubePlaylist>[];
  final seen = <String>{};
  void add(YoutubePlaylist? playlist) {
    if (playlist != null && seen.add(playlist.id)) result.add(playlist);
  }

  void walk(Object? node) {
    if (node is List) {
      for (final item in node) {
        walk(item);
      }
      return;
    }
    if (node is! Map) return;
    final map = node.cast<String, dynamic>();
    if (map['playlistRenderer'] is Map) {
      add(parseYoutubePlaylistRenderer(map['playlistRenderer']));
      return;
    }
    if (map['gridPlaylistRenderer'] is Map) {
      add(parseYoutubeGridPlaylistRenderer(map['gridPlaylistRenderer']));
      return;
    }
    if (map['lockupViewModel'] is Map) {
      final lockup = map['lockupViewModel'];
      if (_isPlaylistLockup(lockup)) {
        add(parseYoutubePlaylistLockup(lockup));
        return;
      }
    }
    for (final value in map.values) {
      walk(value);
    }
  }

  walk(root);
  return result;
}

/// 提取下一页 continuation token。
String? parseYoutubeContinuation(Object? root) {
  final value = youtubeFindValue(root, (key, value) {
    if (key == 'continuationCommand' && value is Map) {
      final token = youtubeString(value['token']);
      return token != null;
    }
    return false;
  });
  if (value is Map) return youtubeString(value['token']);
  return null;
}

YoutubeVideo? parseYoutubeVideoRenderer(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final videoId = youtubeString(map['videoId']);
  final title = youtubeText(map['title']);
  if (videoId == null || title == null) return null;
  final artist =
      youtubeText(map['ownerText']) ??
      youtubeText(map['shortBylineText']) ??
      youtubeText(map['longBylineText']) ??
      '';
  final duration = parseYoutubeDuration(youtubeText(map['lengthText']));
  final cover = youtubeCoverFrom(map['thumbnail']);
  final live = _videoRendererIsLive(map);
  return YoutubeVideo(
    videoId: videoId,
    title: title,
    artist: artist,
    duration: duration,
    coverUrl: cover,
    live: live,
  );
}

YoutubeVideo? parseYoutubePlaylistVideoRenderer(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final videoId = youtubeString(map['videoId']);
  final title = youtubeText(map['title']);
  if (videoId == null || title == null) return null;
  final artist =
      youtubeText(map['shortBylineText']) ??
      youtubeText(map['longBylineText']) ??
      youtubeText(map['ownerText']) ??
      '';
  return YoutubeVideo(
    videoId: videoId,
    title: title,
    artist: artist,
    duration: parseYoutubeDuration(youtubeText(map['lengthText'])),
    coverUrl: youtubeCoverFrom(map['thumbnail']),
    live: _videoRendererIsLive(map),
    setVideoId: youtubeString(map['setVideoId']),
  );
}

YoutubeVideo? parseYoutubeVideoLockup(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final videoId = _findWatchVideoId(map);
  final metadata = youtubeMap(
    youtubeMap(map['metadata'])?['lockupMetadataViewModel'],
  );
  final title =
      youtubeText(metadata?['title']) ??
      youtubeText(youtubeFindValue(map, (key, value) => key == 'title'));
  if (videoId == null || title == null) return null;
  final rows =
      youtubeList(
        youtubeMap(
          youtubeMap(metadata?['metadata'])?['contentMetadataViewModel'],
        )?['metadataRows'],
      ) ??
      const [];
  String? artist;
  var live = false;
  for (final rawRow in rows) {
    final row = youtubeMap(rawRow);
    final parts = youtubeList(row?['metadataParts']);
    if (parts == null) continue;
    for (final rawPart in parts) {
      final text = youtubeText(youtubeMap(rawPart)?['text']);
      if (text == null) continue;
      artist ??= text;
      if (_liveMetadataText(text)) live = true;
    }
    final badges = youtubeList(row?['badges']);
    if (badges != null) {
      for (final rawBadge in badges) {
        final text = youtubeText(
          youtubeMap(youtubeMap(rawBadge)?['badgeViewModel'])?['badgeText'],
        );
        if (text != null && _liveMetadataText(text)) live = true;
      }
    }
  }
  Duration? duration;
  void walkBadges(Object? node) {
    if (node is Map) {
      final badge = youtubeMap(node['thumbnailBadgeViewModel']);
      if (badge != null) {
        final text = youtubeText(badge['text']);
        if (text != null) {
          final parsed = parseYoutubeDuration(text);
          if (parsed != null && duration == null) duration = parsed;
          if (_liveMetadataText(text)) live = true;
        }
        final accessibility = youtubeText(
          youtubeMap(
            badge['rendererContext'],
          )?['accessibilityContext']?['label'],
        );
        if (accessibility != null && _liveMetadataText(accessibility)) {
          live = true;
        }
      }
      for (final value in node.values) {
        walkBadges(value);
      }
    } else if (node is List) {
      for (final value in node) {
        walkBadges(value);
      }
    }
  }

  walkBadges(map['contentImage']);
  return YoutubeVideo(
    videoId: videoId,
    title: title,
    artist: artist ?? '',
    duration: duration,
    coverUrl: youtubeCoverFrom(map['contentImage']),
    live: live,
  );
}

YoutubeVideo? parseYoutubeShortsLockup(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final command = youtubeMap(
    youtubeFindValue(map, (key, _) => key == 'innertubeCommand'),
  );
  final endpoint = youtubeMap(command?['reelWatchEndpoint']);
  final videoId = youtubeString(endpoint?['videoId']);
  final overlay = youtubeMap(map['overlayMetadata']);
  final title =
      youtubeText(overlay?['primaryText']) ??
      youtubeText(overlay?['secondaryText']) ??
      youtubeText(map['accessibilityText']);
  if (videoId == null || title == null) return null;
  final artist = youtubeText(overlay?['secondaryText']) ?? '';
  return YoutubeVideo(
    videoId: videoId,
    title: title,
    artist: artist,
    coverUrl: youtubeCoverFrom(endpoint?['thumbnail']),
  );
}

bool _videoRendererIsLive(Map<String, dynamic> map) {
  final badges = youtubeList(map['badges']);
  if (badges != null) {
    for (final raw in badges) {
      final badge = youtubeMap(raw);
      final text = youtubeText(
        youtubeMap(badge?['metadataBadgeRenderer'])?['label'],
      );
      if (text != null && _liveMetadataText(text)) return true;
    }
  }
  final overlays = youtubeList(map['thumbnailOverlays']);
  if (overlays != null) {
    for (final raw in overlays) {
      final overlay = youtubeMap(raw);
      final status = youtubeMap(overlay?['thumbnailOverlayTimeStatusRenderer']);
      final style = youtubeString(status?['style']);
      if (style == 'LIVE' || style == 'UPCOMING') return true;
      final text = youtubeText(status?['text']);
      if (text != null && _liveMetadataText(text)) return true;
    }
  }
  return false;
}

bool _liveMetadataText(String text) {
  final value = text.trim().toLowerCase();
  if (value.isEmpty) return false;
  return value.contains('直播') ||
      value.contains('首播') ||
      value.contains('live now') ||
      value.contains('live in') ||
      value.contains('premiere') ||
      value.contains('upcoming') ||
      value == 'live' ||
      value == 'live now';
}

bool _isPlaylistLockup(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return false;
  final contentImage = youtubeMap(map['contentImage']);
  if (contentImage != null &&
      contentImage['collectionThumbnailViewModel'] is Map) {
    return true;
  }
  // 旧结构：没有 watchEndpoint 的视频条目，但带 browseId=VL... 或 playlistId。
  if (_findWatchVideoId(map) == null) {
    final playlistId = _findPlaylistId(map);
    return playlistId != null;
  }
  return false;
}

String? _findWatchVideoId(Object? root) {
  final value = youtubeFindValue(root, (key, value) {
    if (key == 'watchEndpoint' && value is Map) {
      return youtubeString(value['videoId']) != null;
    }
    return false;
  });
  return youtubeString(youtubeMap(value)?['videoId']);
}

String? _findPlaylistId(Object? root) {
  final browse = youtubeFindValue(root, (key, value) {
    if (key == 'browseEndpoint' && value is Map) {
      final id = youtubeString(value['browseId']);
      return id != null && id.startsWith('VL') && id.length > 2;
    }
    return false;
  });
  final browseId = youtubeString(youtubeMap(browse)?['browseId']);
  if (browseId != null) return browseId.substring(2);
  final playlistId = youtubeFindValue(root, (key, value) {
    if (key == 'watchEndpoint' && value is Map) {
      return youtubeString(value['playlistId']) != null;
    }
    return false;
  });
  return youtubeString(youtubeMap(playlistId)?['playlistId']);
}

YoutubePlaylist? parseYoutubePlaylistLockup(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final id = _findPlaylistId(map);
  final metadata = youtubeMap(
    youtubeMap(map['metadata'])?['lockupMetadataViewModel'],
  );
  final title =
      youtubeText(metadata?['title']) ??
      youtubeText(youtubeFindValue(map, (key, value) => key == 'title'));
  if (id == null || title == null) return null;
  final rows =
      youtubeList(
        youtubeMap(
          youtubeMap(metadata?['metadata'])?['contentMetadataViewModel'],
        )?['metadataRows'],
      ) ??
      const [];
  String? owner;
  String? description;
  int? count;
  for (final rawRow in rows) {
    final row = youtubeMap(rawRow);
    final parts = youtubeList(row?['metadataParts']);
    if (parts == null) continue;
    for (final rawPart in parts) {
      final text = youtubeText(youtubeMap(rawPart)?['text']);
      if (text == null) continue;
      final parsedCount = _parseCount(text);
      if (parsedCount != null) {
        count ??= parsedCount;
      } else if (owner == null && !_isPlaylistLabel(text)) {
        owner = text;
      }
    }
  }
  // 播放列表卡片下方通常有简介片段。
  final snippet = youtubeFindValue(map, (key, value) {
    return key == 'detailedMetadataSnippets' && value is List;
  });
  if (snippet is List) {
    for (final raw in snippet) {
      final text = youtubeText(
        youtubeMap(youtubeMap(raw)?['snippetText'])?['runs'],
      );
      if (text != null && description == null) description = text;
    }
  }
  void walkCount(Object? node) {
    if (node is Map) {
      final badge = youtubeMap(node['thumbnailBadgeViewModel']);
      if (badge != null) {
        final text = youtubeText(badge['text']);
        if (text != null) count ??= _parseCount(text);
      }
      for (final value in node.values) {
        walkCount(value);
      }
    } else if (node is List) {
      for (final value in node) {
        walkCount(value);
      }
    }
  }

  walkCount(map['contentImage']);
  return YoutubePlaylist(
    id: id,
    title: title,
    coverUrl: youtubeCoverFrom(map['contentImage']),
    trackCount: count,
    owner: owner,
    description: description,
  );
}

YoutubePlaylist? parseYoutubePlaylistRenderer(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final id = youtubeString(map['playlistId']) ?? _findPlaylistId(map);
  final title = youtubeText(map['title']);
  if (id == null || title == null) return null;
  final owner =
      youtubeText(map['shortBylineText']) ?? youtubeText(map['ownerText']);
  final count =
      youtubeInt(map['videoCount']) ??
      _parseCount(youtubeText(map['videoCountText']) ?? '');
  return YoutubePlaylist(
    id: id,
    title: title,
    coverUrl: youtubeCoverFrom(map['thumbnails'] ?? map['thumbnail']),
    trackCount: count,
    owner: owner,
    description:
        youtubeText(map['descriptionSnippet']) ??
        youtubeText(map['description']),
  );
}

YoutubePlaylist? parseYoutubeGridPlaylistRenderer(Object? raw) {
  final map = youtubeMap(raw);
  if (map == null) return null;
  final id = youtubeString(map['playlistId']) ?? _findPlaylistId(map);
  final title = youtubeText(map['title']);
  if (id == null || title == null) return null;
  final owner = youtubeText(map['shortBylineText']);
  final count =
      youtubeInt(map['videoCount']) ??
      _parseCount(youtubeText(map['videoCountText']) ?? '');
  return YoutubePlaylist(
    id: id,
    title: title,
    coverUrl: youtubeCoverFrom(map['thumbnail']),
    trackCount: count,
    owner: owner,
  );
}

int? _parseCount(String text) {
  final match = RegExp(r'([\d,]+)\s*(?:个视频|部视频|首|videos?|songs?)')
      .firstMatch(text);
  if (match == null) return null;
  return int.tryParse(match.group(1)!.replaceAll(',', ''));
}

bool _isPlaylistLabel(String text) {
  final value = text.trim().toLowerCase();
  return value == '播放列表' ||
      value == 'playlist' ||
      value == 'view full playlist' ||
      value == '查看完整播放列表';
}

Duration? parseYoutubeDuration(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final match = RegExp(r'(\d+(?::\d+){1,2})').firstMatch(text);
  if (match == null) return null;
  final parts = match.group(1)!.split(':');
  var total = 0;
  for (final part in parts) {
    final value = int.tryParse(part);
    if (value == null || value < 0) return null;
    total = total * 60 + value;
  }
  return total > 0 ? Duration(seconds: total) : null;
}

/// 解析账号资料接口返回的当前账号头部。
YoutubeProfile? parseYoutubeProfile(Object? root) {
  final header = youtubeMap(
    youtubeFindValue(root, (key, _) => key == 'activeAccountHeaderRenderer'),
  );
  if (header == null) return null;
  final nickname =
      youtubeText(header['accountName']) ??
      youtubeText(header['channelHandle']) ??
      '';
  final handle = youtubeText(header['channelHandle']) ?? '';
  final browseId = youtubeFindValue(header, (key, value) {
    if (key == 'browseEndpoint' && value is Map) {
      final id = youtubeString(value['browseId']);
      return id != null && id.startsWith('UC');
    }
    return false;
  });
  final channelId =
      youtubeString(youtubeMap(browseId)?['browseId']) ??
      youtubeString(header['channelId']) ??
      handle;
  if (nickname.isEmpty && channelId.isEmpty) return null;
  return YoutubeProfile(
    channelId: channelId,
    nickname: nickname.isEmpty ? channelId : nickname,
    avatarUrl: youtubeCoverFrom(header['accountPhoto']) ?? '',
  );
}
