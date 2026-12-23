import '../../music_feed_types.dart';
import 'soda_endpoints.dart';
import 'soda_lyrics.dart';

class SodaTrack {
  const SodaTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    required this.durationSeconds,
    this.coverUrl,
    this.collected = false,
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final int durationSeconds;
  final String? coverUrl;

  /// 平台返回的当前账号收藏状态（`media_state.is_collected`）。
  final bool collected;

  MusicFeedItem toFeedItem() => MusicFeedItem(
    id: id,
    title: title,
    artist: artist,
    album: album,
    duration: durationSeconds > 0 ? Duration(seconds: durationSeconds) : null,
    coverUrl: coverUrl,
    source: '汽水音乐',
    collected: collected,
  );
}

/// 解析车机开放平台 / 账号歌单接口返回的单曲结构。
///
/// 兼容推荐流的 `entity.media.track_entity`、歌单详情的 `media_entities`
/// 直接 `track_entity`、以及 App 侧 `track_wrapper.track` 结构。
SodaTrack? parseSodaCarTrack(Object? raw, {bool collectedFallback = false}) {
  final map = _map(raw);
  if (map == null) return null;
  final entity = _map(map['entity']);
  final media = _map(entity?['media']) ?? _map(map['media']);
  final trackWrapper = _map(entity?['track_wrapper']);
  final track =
      _map(media?['track_entity']) ??
      _map(map['track_entity']) ??
      _map(trackWrapper?['track']) ??
      _map(entity?['track']) ??
      _map(map['track']) ??
      (map['base_info'] != null ? map : null);
  if (track == null) return null;
  final base = _map(track['base_info']) ?? const <String, dynamic>{};
  final id = _idString(base['id']) ?? _idString(track['id']);
  if (id == null) return null;
  final title =
      _string(base['name']) ??
      _string(base['sub_name']) ??
      _string(track['name']);
  if (title == null) return null;
  final related = _map(track['related_info']) ?? const <String, dynamic>{};
  final albumLink = _map(related['album_link']) ?? _map(track['album']);
  final album = _string(albumLink?['name']);
  final artists = <String>[];
  final rawArtists = related['artist_links'] ?? track['artists'];
  if (rawArtists is List) {
    for (final rawArtist in rawArtists) {
      final name = _string(_map(rawArtist)?['name']);
      if (name != null && !artists.contains(name)) artists.add(name);
    }
  }
  final rawDuration =
      _double(base['duration_ms']) ??
      _double(track['duration_ms']) ??
      _double(track['duration']) ??
      0;
  final durationSeconds = rawDuration > 1000
      ? (rawDuration / 1000).round()
      : rawDuration.round();
  final display = _map(track['display_info']);
  final cover =
      _carCoverUrl(display?['cover_url']) ??
      _imageUrl(albumLink?['url_cover'], suffix: '~c5_375x375.jpg') ??
      _carCoverUrl(track['cover_url']);
  final mediaState = _map(track['media_state']) ?? _map(map['media_state']);
  final collectedRaw = mediaState?['is_collected'];
  final collected =
      collectedRaw == true ||
      collectedRaw == 1 ||
      collectedRaw == '1' ||
      collectedFallback;
  return SodaTrack(
    id: id,
    title: title,
    artist: artists.isEmpty ? '未知作者' : artists.join(' / '),
    album: album,
    durationSeconds: durationSeconds > 0 ? durationSeconds : 0,
    coverUrl: cover,
    collected: collected,
  );
}

String? _carCoverUrl(Object? raw) {
  final map = _map(raw);
  if (map == null) return null;
  final urls = <String>[];
  final rawUrls = map['urls'];
  if (rawUrls is List) {
    for (final raw in rawUrls) {
      final value = _string(raw);
      if (value != null) urls.add(value);
    }
  }
  if (urls.isEmpty) return null;
  final uri = _string(map['uri']) ?? '';
  if (uri.isEmpty) return urls.first;
  final prefix = urls.first;
  if (prefix.endsWith('.jpeg') ||
      prefix.endsWith('.jpg') ||
      prefix.endsWith('.png') ||
      prefix.endsWith('.webp')) {
    return prefix;
  }
  final template = _string(map['template_prefix']);
  if (template == null) return '$prefix$uri';
  return '$prefix$uri~$template-image.image';
}

class SodaTrackPayload {
  const SodaTrackPayload({
    required this.track,
    required this.urlPlayerInfo,
    this.lyrics,
  });

  final SodaTrack? track;
  final String? urlPlayerInfo;
  final MusicFeedLyrics? lyrics;
}

/// 发现页里的一个电台或歌单资源。
class SodaStation {
  const SodaStation({
    required this.id,
    required this.title,
    this.description,
    this.coverUrl,
  });

  final String id;
  final String title;
  final String? description;
  final String? coverUrl;
}

/// 发现页解析结果：电台与推荐歌单分开保存。
class SodaDiscover {
  const SodaDiscover({required this.radios, required this.playlists});

  final List<SodaStation> radios;
  final List<SodaStation> playlists;
}

class SodaPlaybackCandidate {
  const SodaPlaybackCandidate({
    required this.url,
    required this.playAuth,
    required this.format,
    required this.bitrate,
    required this.size,
    required this.durationSeconds,
    required this.quality,
  });

  final String url;
  final String playAuth;
  final String format;
  final int bitrate;
  final int size;
  final double durationSeconds;
  final String quality;

  bool isPreview(int fullDurationSeconds) {
    final qualityLower = quality.toLowerCase();
    if (qualityLower.contains('preview') || qualityLower.contains('试听')) {
      return true;
    }
    final bitrateKbps = bitrate > 1000 ? bitrate / 1000 : bitrate.toDouble();
    if (bitrateKbps > 0 && bitrateKbps < 32) return true;
    if (durationSeconds > 0 &&
        fullDurationSeconds > 0 &&
        durationSeconds + 5 < fullDurationSeconds) {
      return true;
    }
    final duration = durationSeconds > 0
        ? durationSeconds
        : fullDurationSeconds.toDouble();
    if (size > 0 && duration > 0) {
      final effectiveKbps = size * 8 / 1000 / duration;
      if (effectiveKbps > 0 && effectiveKbps < 32) return true;
    }
    return false;
  }
}

void checkSodaStatus(Map<String, dynamic> json, {String? fallback}) {
  final code = _int(json['status_code']);
  if (code != null && code != 0) {
    final raw = _map(json['status_info'])?['status_msg'];
    final message = _string(raw);
    if (fallback != null && (message == null || message.isEmpty)) {
      throw MusicFeedException('UPSTREAM', fallback);
    }
    throw MusicFeedException('UPSTREAM', fallback ?? '汽水音乐暂时不可用，请稍后重试');
  }
}

List<SodaTrack> parseSodaChartTracks(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final chart = _map(json['chart']);
  final ranks = _list(chart?['track_ranks']);
  if (ranks == null) {
    throw const MusicFeedException('BAD_RESPONSE', '汽水热歌榜数据格式不正确');
  }
  final result = <SodaTrack>[];
  final seen = <String>{};
  for (final raw in ranks) {
    final wrapper = _map(raw);
    final track = _parseTrack(_map(wrapper?['track']));
    if (track == null || !seen.add(track.id)) continue;
    result.add(track);
  }
  if (result.isEmpty) {
    throw const MusicFeedException('UPSTREAM', '汽水热歌榜暂时没有歌曲');
  }
  return result;
}

List<String> parseSodaDiscoverPlaylistIds(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final blocks = _list(json['inner_block']);
  if (blocks == null) return const [];
  final ids = <String>[];
  final seen = <String>{};
  for (final rawBlock in blocks) {
    final block = _map(rawBlock);
    final resources = _list(block?['resources']);
    if (resources == null) continue;
    for (final resourceRaw in resources) {
      final resource = _map(resourceRaw);
      if (resource == null) continue;
      final type = _string(resource['type']);
      if (type != null && type != 'playlist') continue;
      final entity = _map(resource['entity']);
      final playlist = _map(entity?['playlist']);
      final id = _string(playlist?['id']);
      if (id != null && seen.add(id)) ids.add(id);
    }
  }
  return ids;
}

SodaDiscover parseSodaDiscover(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final radios = <SodaStation>[];
  final playlists = <SodaStation>[];
  final radioIds = <String>{};
  final playlistIds = <String>{};
  final blocks = _list(json['blocks']);
  if (blocks == null) {
    return const SodaDiscover(radios: [], playlists: []);
  }
  for (final rawBlock in blocks) {
    final block = _map(rawBlock);
    final innerBlocks = _list(block?['inner_block']);
    if (innerBlocks == null) continue;
    for (final rawInner in innerBlocks) {
      final inner = _map(rawInner);
      final resources = _list(inner?['resources']);
      if (resources == null) continue;
      for (final rawResource in resources) {
        final resource = _map(rawResource);
        if (resource == null) continue;
        final type = _string(resource['type']) ?? _discoverResourceType(inner);
        if (type != 'radio' && type != 'playlist') continue;
        final id = _string(resource['resource_id']) ?? _string(resource['id']);
        if (id == null) continue;
        final style = _map(resource['style']);
        final title =
            _string(style?['title']) ??
            _string(inner?['title']) ??
            (type == 'radio' ? '汽水电台' : '汽水歌单');
        final station = SodaStation(
          id: id,
          title: title,
          description: _string(style?['desc']),
          coverUrl: _stationCover(style?['cover_url_list']),
        );
        if (type == 'radio') {
          if (radioIds.add(id)) radios.add(station);
        } else if (playlistIds.add(id)) {
          playlists.add(station);
        }
      }
    }
  }
  return SodaDiscover(
    radios: List.unmodifiable(radios),
    playlists: List.unmodifiable(playlists),
  );
}

List<SodaTrack> parseSodaRadioTracks(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final items = _list(json['items']);
  if (items == null) {
    throw const MusicFeedException('BAD_RESPONSE', '汽水电台歌曲数据格式不正确');
  }
  final result = <SodaTrack>[];
  final seen = <String>{};
  for (final raw in items) {
    final item = _map(raw);
    if (item == null) continue;
    final entity = _map(item['entity']);
    final wrapper = _map(entity?['track_wrapper']);
    final track = _parseTrack(
      _map(wrapper?['track']) ?? _map(entity?['track']) ?? _map(item['track']),
    );
    if (track == null || !seen.add(track.id)) continue;
    result.add(track);
  }
  return result;
}

String? _discoverResourceType(Map<String, dynamic>? inner) {
  final type = _string(inner?['type']);
  if (type == 'discover_radio') return 'radio';
  if (type == 'discover_playlist') return 'playlist';
  return null;
}

String? _stationCover(Object? raw) {
  final list = _list(raw);
  if (list == null || list.isEmpty) return null;
  return _imageUrl(list.first);
}

List<SodaTrack> parseSodaPlaylistTracks(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final resources = _list(json['media_resources']);
  if (resources == null) {
    throw const MusicFeedException('BAD_RESPONSE', '汽水推荐歌单数据格式不正确');
  }
  final result = <SodaTrack>[];
  final seen = <String>{};
  for (final raw in resources) {
    final resource = _map(raw);
    if (resource == null) continue;
    final type = _string(resource['type']);
    if (type != null && type != 'track') continue;
    final entity = _map(resource['entity']);
    final wrapper = _map(entity?['track_wrapper']);
    final track = _parseTrack(
      _map(wrapper?['track']) ?? _map(entity?['track']),
    );
    if (track == null || !seen.add(track.id)) continue;
    result.add(track);
  }
  return result;
}

SodaTrackPayload parseSodaTrackPayload(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final seo = _map(json['seo_track']);
  final trackMap =
      _map(json['track']) ?? _map(json['track_info']) ?? _map(seo?['track']);
  final track = _parseTrack(trackMap);
  final player = _map(json['track_player']);
  final urlPlayerInfo = _string(player?['url_player_info']);
  return SodaTrackPayload(
    track: track,
    urlPlayerInfo: urlPlayerInfo,
    lyrics: parseSodaLyrics(json),
  );
}

List<SodaPlaybackCandidate> parseSodaPlayerInfo(Map<String, dynamic> json) {
  final result = _map(json['Result']);
  final data = _map(result?['Data']);
  final list = _list(data?['PlayInfoList']);
  if (list == null) return const [];
  final candidates = <SodaPlaybackCandidate>[];
  for (final raw in list) {
    final item = _map(raw);
    if (item == null) continue;
    final main = _firstString(item, const ['MainPlayUrl', 'main_play_url']);
    final backup = _firstString(item, const [
      'BackupPlayUrl',
      'backup_play_url',
    ]);
    final url = main ?? backup;
    if (url == null) continue;
    candidates.add(
      SodaPlaybackCandidate(
        url: url,
        playAuth: _firstString(item, const ['PlayAuth', 'play_auth']) ?? '',
        format: _firstString(item, const ['Format', 'format']) ?? '',
        bitrate: _firstInt(item, const ['Bitrate', 'bitrate']) ?? 0,
        size: _firstInt(item, const ['Size', 'size']) ?? 0,
        durationSeconds:
            _firstDouble(item, const ['Duration', 'duration']) ?? 0,
        quality: _firstString(item, const ['Quality', 'quality']) ?? '',
      ),
    );
  }
  return candidates;
}

SodaPlaybackCandidate pickSodaPlaybackCandidate(
  List<SodaPlaybackCandidate> candidates, {
  required int fullDurationSeconds,
}) {
  if (candidates.isEmpty) {
    throw const MusicFeedException('UPSTREAM', '暂时无法获取播放地址');
  }
  final safe = candidates
      .where((candidate) => candidate.playAuth.trim().isEmpty)
      .toList();
  if (safe.isEmpty) {
    throw const MusicFeedException('VIP_REQUIRES_AUTH', '该歌曲需要会员，暂不支持播放完整版本');
  }
  var best = safe.first;
  for (final candidate in safe.skip(1)) {
    if (_betterCandidate(candidate, best)) best = candidate;
  }
  if (best.url.trim().isEmpty) {
    throw const MusicFeedException('UPSTREAM', '暂时无法获取播放地址');
  }
  return best;
}

bool _betterCandidate(SodaPlaybackCandidate a, SodaPlaybackCandidate b) {
  if (a.durationSeconds > 0 || b.durationSeconds > 0) {
    if (a.durationSeconds > b.durationSeconds + 1) return true;
    if (b.durationSeconds > a.durationSeconds + 1) return false;
  }
  final aRank = _qualityRank(a);
  final bRank = _qualityRank(b);
  if (aRank != bRank) return aRank > bRank;
  final aBitrate = a.bitrate > 1000 ? a.bitrate / 1000 : a.bitrate.toDouble();
  final bBitrate = b.bitrate > 1000 ? b.bitrate / 1000 : b.bitrate.toDouble();
  if (aBitrate != bBitrate) return aBitrate > bBitrate;
  if (a.size != b.size) return a.size > b.size;
  return a.quality.compareTo(b.quality) > 0;
}

int _qualityRank(SodaPlaybackCandidate candidate) {
  final quality = candidate.quality.toLowerCase().replaceAll(
    RegExp(r'[-_ ]'),
    '',
  );
  final format = candidate.format.toLowerCase();
  final bitrate = candidate.bitrate > 1000
      ? candidate.bitrate / 1000
      : candidate.bitrate.toDouble();
  final losslessFormat =
      format.contains('flac') ||
      format.contains('alac') ||
      format.contains('wav');
  final losslessLabel =
      quality.contains('lossless') ||
      quality.contains('flac') ||
      quality.contains('sq') ||
      quality.contains('svip');
  final hiRes = quality.contains('hires') || quality.contains('master');
  if (hiRes && (losslessFormat || bitrate >= 900)) return 110;
  if (losslessLabel || losslessFormat || bitrate >= 900) return 100;
  if (quality.contains('highest') ||
      quality.contains('excellent') ||
      quality.contains('superhigh') ||
      quality.contains('hq')) {
    return 80;
  }
  if (quality.contains('higher') ||
      quality == 'high' ||
      quality.contains('320')) {
    return 70;
  }
  if (quality.contains('standard') ||
      quality.contains('medium') ||
      quality.contains('normal') ||
      quality.contains('128')) {
    return 50;
  }
  if (quality.contains('low') || quality.contains('preview')) return 10;
  if (bitrate >= 320) return 70;
  if (bitrate >= 192) return 55;
  if (bitrate >= 128) return 50;
  return bitrate > 0 ? 20 : 0;
}

SodaTrack? _parseTrack(Map<String, dynamic>? track) {
  if (track == null) return null;
  final id = _string(track['id']);
  final name = _string(track['name']);
  if (id == null || name == null) return null;
  final album = _map(track['album']);
  final artists = _list(track['artists']);
  final artistNames = <String>[];
  if (artists != null) {
    for (final raw in artists) {
      final name = _string(_map(raw)?['name']);
      if (name != null) artistNames.add(name);
    }
  }
  final rawDuration = _double(track['duration']) ?? 0;
  final durationSeconds = rawDuration > 1000
      ? (rawDuration / 1000).round()
      : rawDuration.round();
  final cover = _imageUrl(album?['url_cover'], suffix: '~c5_375x375.jpg');
  return SodaTrack(
    id: id,
    title: name,
    artist: artistNames.isEmpty ? '未知作者' : artistNames.join(' / '),
    album: _string(album?['name']),
    durationSeconds: durationSeconds,
    coverUrl: cover,
  );
}

String? _imageUrl(Object? raw, {String suffix = ''}) {
  final image = _map(raw);
  if (image == null) return null;
  final urls = _list(image['urls']);
  var cover = urls == null || urls.isEmpty ? '' : (_string(urls.first) ?? '');
  final uri = _string(image['uri']);
  final templatePrefix = _string(image['template_prefix']);
  if (uri != null && templatePrefix != null && templatePrefix.isNotEmpty) {
    cover = '$sodaImageBase$uri~$templatePrefix-resize:960:960.png';
  } else if (uri != null && uri.isNotEmpty && !cover.contains(uri)) {
    cover = '$cover$uri';
  }
  if (cover.isEmpty) return null;
  if (suffix.isNotEmpty && !cover.contains('~')) cover = '$cover$suffix';
  if (!cover.startsWith('https://') && !cover.startsWith('http://')) {
    return null;
  }
  return cover;
}

Map<String, dynamic>? _map(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? _list(Object? raw) => raw is List ? raw : null;

String? _idString(Object? raw) {
  if (raw is num) return raw.toString();
  return _string(raw);
}

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

int? _int(Object? raw) => _double(raw)?.round();

double? _double(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim());
  return null;
}

String? _firstString(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = _string(map[key]);
    if (value != null) return value;
  }
  return null;
}

int? _firstInt(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = _int(map[key]);
    if (value != null) return value;
  }
  return null;
}

double? _firstDouble(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = _double(map[key]);
    if (value != null) return value;
  }
  return null;
}

/// 汽水推荐歌单摘要：PC 发现页歌单块、App 发现页与歌单详情共用。
class SodaPlaylistInfo {
  const SodaPlaylistInfo({
    required this.id,
    required this.title,
    this.description,
    this.coverUrl,
    this.trackCount,
  });

  final String id;
  final String title;
  final String? description;
  final String? coverUrl;
  final int? trackCount;
}

SodaPlaylistInfo? parseSodaPlaylistInfo(Object? raw) {
  final map = _map(raw);
  if (map == null) return null;
  final id = _idString(map['id']);
  if (id == null) return null;
  final title =
      _string(map['title']) ??
      _string(map['public_title']) ??
      _string(map['name']);
  if (title == null) return null;
  final cover =
      _carCoverUrl(map['url_cover']) ??
      _carCoverUrl(map['cover_url']) ??
      _stationCover(map['cover_url_list']);
  final resourceCnt = _map(map['resource_cnt']);
  final count =
      _int(map['count_tracks']) ??
      _int(resourceCnt?['track_cnt']) ??
      _int(map['track_count']);
  return SodaPlaylistInfo(
    id: id,
    title: title,
    description: _string(map['desc']),
    coverUrl: cover,
    trackCount: count,
  );
}

/// 汽水歌单搜索的一页：歌单信息、游标与是否还有下一页。
class SodaPlaylistSearchPage {
  const SodaPlaylistSearchPage({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
  });

  final List<SodaPlaylistInfo> items;
  final String? nextCursor;
  final bool hasMore;
}

/// 解析 `luna/pc/search/playlist`：`result_groups[].data[].entity.playlist`。
SodaPlaylistSearchPage parseSodaSearchPlaylists(Map<String, dynamic> json) {
  checkSodaStatus(json);
  final groups = _list(json['result_groups']) ?? const [];
  final result = <SodaPlaylistInfo>[];
  final seen = <String>{};
  String? nextCursor;
  var hasMore = false;
  for (final rawGroup in groups) {
    final group = _map(rawGroup);
    if (group == null) continue;
    final data = _list(group['data']) ?? const [];
    for (final rawItem in data) {
      final item = _map(rawItem);
      final entity = _map(item?['entity']);
      final info =
          parseSodaPlaylistInfo(entity?['playlist']) ??
          parseSodaPlaylistInfo(entity) ??
          parseSodaPlaylistInfo(item);
      if (info != null && seen.add(info.id)) result.add(info);
    }
    final cursor = _string(group['next_cursor']);
    if (cursor != null) nextCursor = cursor;
    if (group['has_more'] == true) hasMore = true;
  }
  return SodaPlaylistSearchPage(
    items: result,
    nextCursor: nextCursor,
    hasMore: hasMore,
  );
}

/// PC 发现页歌单块（`discover_playlist_mix`）里的歌单。
List<SodaPlaylistInfo> parseSodaDiscoverMixPlaylists(
  Map<String, dynamic> json,
) {
  checkSodaStatus(json);
  final blocks = _list(json['inner_block']);
  if (blocks == null) return const [];
  final result = <SodaPlaylistInfo>[];
  final seen = <String>{};
  for (final rawBlock in blocks) {
    final block = _map(rawBlock);
    final resources = _list(block?['resources']);
    if (resources == null) continue;
    for (final rawResource in resources) {
      final resource = _map(rawResource);
      if (resource == null) continue;
      final type = _string(resource['type']);
      if (type != null && type != 'playlist') continue;
      final entity = _map(resource['entity']);
      final info =
          parseSodaPlaylistInfo(entity?['playlist']) ??
          parseSodaPlaylistInfo(entity) ??
          parseSodaPlaylistInfo(resource);
      if (info != null && seen.add(info.id)) result.add(info);
    }
  }
  return result;
}

/// App 发现页解析出的歌单转成统一摘要。
List<SodaPlaylistInfo> sodaDiscoverPlaylistInfos(SodaDiscover discover) => [
  for (final station in discover.playlists)
    SodaPlaylistInfo(
      id: station.id,
      title: station.title,
      description: station.description,
      coverUrl: station.coverUrl,
    ),
];

/// 歌单详情的一页：曲目、下一游标与歌单信息。
class SodaPlaylistTrackPage {
  const SodaPlaylistTrackPage({
    required this.tracks,
    this.nextCursor,
    this.playlist,
  });

  final List<SodaTrack> tracks;
  final String? nextCursor;
  final SodaPlaylistInfo? playlist;
}

SodaPlaylistTrackPage parseSodaPlaylistTrackPage(Map<String, dynamic> json) =>
    SodaPlaylistTrackPage(
      tracks: parseSodaPlaylistTracks(json),
      nextCursor: _string(json['next_cursor']),
      playlist: parseSodaPlaylistInfo(json['playlist']),
    );
