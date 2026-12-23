import 'dart:async';

import '../../music_feed_charts.dart';
import '../../music_feed_http.dart';
import '../../music_feed_playlists.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import 'bilibili_credential.dart';
import 'bilibili_endpoints.dart';
import 'bilibili_identity.dart';
import 'bilibili_models.dart';
import 'bilibili_protocol.dart';

/// B 站音乐公开音源。
///
/// 推荐池匿名混合音乐区排行榜、音乐区最新视频与相关推荐；登录后优先尝试
/// 首页推荐中筛选出的音乐区视频，失败回退匿名池。播放时请求公开 `playurl`
/// 取最高可用 DASH 纯音频流（无 DASH 时回退渐进 MP4），登录后携带账号 Cookie
/// 并按账号权益请求，失败回退匿名公开流；不绕过会员 / 充电专属 / DRM。
/// 推荐歌单使用公开视频合集，榜单使用音乐区总榜与各子分区榜。
class BilibiliMusicFeedSource
    implements MusicFeedSource, MusicFeedPlaylistSource, MusicFeedChartSource {
  BilibiliMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    BilibiliIdentityStore? identityStore,
    this.bilibiliCredential = '',
    this.credentialProvider,
    this.timeout = const Duration(seconds: 15),
    this.seasonDiscoveryLimit = 24,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _identityStore = identityStore ?? MemoryBilibiliIdentityStore(),
       _pool = MusicFeedPool(now: now) {
    _client = BilibiliClient(transport: _transport, timeout: timeout);
  }

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'bilibili',
    name: 'B 站',
    description: '音乐区排行榜、视频合集与 UP 主音乐视频；在线提取音频播放，登录后可同步收藏夹',
    requiresConfig: false,
    supportsLyrics: false,
    coverHeaders: bilibiliCoverHeaders,
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final BilibiliIdentityStore _identityStore;
  final String bilibiliCredential;
  final String Function()? credentialProvider;
  final Duration timeout;
  final int seasonDiscoveryLimit;
  final MusicFeedPool _pool;
  late BilibiliClient _client;

  final Map<String, BilibiliVideo> _videosById = {};
  final Map<String, BilibiliSeason> _seasonsByPlaylistId = {};
  List<BilibiliSeason> _seasonPool = const [];
  bool _seasonPoolLoaded = false;
  Future<void>? _poolLoading;
  Future<void>? _seasonPoolLoading;
  String _lastPoolCredentialKey = '';
  String? _buvidCookie;
  Future<String>? _buvidLoading;

  BilibiliCredential? get _credential {
    final raw = credentialProvider?.call() ?? bilibiliCredential;
    final parsed = BilibiliCredential.tryParse(raw);
    return parsed != null && parsed.isValid ? parsed : null;
  }

  String get _credentialKey {
    final credential = _credential;
    if (credential == null) return '';
    return '${credential.mid}:${credential.sessData.hashCode}';
  }

  @override
  MusicFeedSourceInfo get info => BilibiliMusicFeedSource.sourceInfo;

  Future<String> _publicCookie() {
    final cached = _buvidCookie;
    if (cached != null) return Future<String>.value(cached);
    final pending = _buvidLoading;
    if (pending != null) return pending;
    final future = _loadBuvid();
    _buvidLoading = future;
    future.whenComplete(() {
      if (identical(_buvidLoading, future)) _buvidLoading = null;
    });
    return future;
  }

  Future<String> _loadBuvid({bool ignoreCache = false}) async {
    if (!ignoreCache) {
      try {
        final identity = await _identityStore.load();
        if (identity.hasBuvid) {
          final cookie = _cookieFromIdentity(identity);
          _buvidCookie = cookie;
          return cookie;
        }
      } catch (_) {
        // 匿名身份读取失败时继续尝试获取新指纹
      }
    }
    try {
      final root = await _client.getJson('/x/frontend/finger/spi');
      final data = bilibiliMap(root['data']);
      final buvid3 = bilibiliString(data?['b_3']) ?? '';
      final buvid4 = bilibiliString(data?['b_4']) ?? '';
      if (buvid3.isNotEmpty) {
        try {
          await _identityStore.saveBuvid(buvid3: buvid3, buvid4: buvid4);
        } catch (_) {
          // 写失败不影响本次请求
        }
        final cookie = _cookieFromIdentity(
          BilibiliAnonymousIdentity(buvid3: buvid3, buvid4: buvid4),
        );
        _buvidCookie = cookie;
        return cookie;
      }
    } catch (_) {
      // 匿名指纹获取失败时仍可尝试公开接口
    }
    _buvidCookie = '';
    return '';
  }

  String _cookieFromIdentity(BilibiliAnonymousIdentity identity) {
    final parts = <String>['buvid3=${identity.buvid3.trim()}'];
    if (identity.buvid4.trim().isNotEmpty) {
      parts.add('buvid4=${identity.buvid4.trim()}');
    }
    parts.add('b_nut=${_now().millisecondsSinceEpoch ~/ 1000}');
    return parts.join('; ');
  }

  Future<Map<String, dynamic>> _publicGet(
    String path, [
    Map<String, String>? query,
  ]) async {
    final cookie = await _publicCookie();
    try {
      return await _client.getJson(path, query: query, cookie: cookie);
    } on MusicFeedException catch (failure) {
      if (failure.code != 'RISK_CONTROL') rethrow;
      _buvidCookie = null;
      final refreshed = await _loadBuvid(ignoreCache: true);
      return _client.getJson(path, query: query, cookie: refreshed);
    }
  }

  void _rememberVideo(BilibiliVideo video) {
    final existing = _videosById[video.bvid];
    if (existing != null &&
        existing.cid != null &&
        existing.cid! > 0 &&
        (video.cid == null || video.cid! <= 0)) {
      return;
    }
    _videosById[video.bvid] = video;
  }

  void _setPool(List<BilibiliVideo> videos) {
    for (final video in videos) {
      _rememberVideo(video);
    }
    _pool.replace([for (final video in videos) video.toFeedItem()]);
  }

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async {
    await _ensurePool();
    return _pool.page(
      cursor: query.cursor,
      limit: query.limit,
      excludeIds: [...query.excludeIds, ...query.recentTrackIds],
    );
  }

  Future<void> _ensurePool() async {
    if (_pool.isFresh && _lastPoolCredentialKey == _credentialKey) return;
    final pending = _poolLoading;
    if (pending != null) return pending;
    final future = _loadPool();
    _poolLoading = future;
    try {
      await future;
    } finally {
      if (identical(_poolLoading, future)) _poolLoading = null;
    }
  }

  Future<void> _loadPool() async {
    final identity = await _identityStore.load();
    final rotation = identity.rotation;
    try {
      await _identityStore.advanceRotation();
    } catch (_) {
      // 轮换计数写入失败不影响本次加载
    }
    final credential = _credential;
    _lastPoolCredentialKey = _credentialKey;
    Object? lastError;

    var ranking = const <BilibiliVideo>[];
    try {
      final root = await _publicGet('/x/web-interface/ranking/v2', const {
        'rid': '3',
        'type': 'all',
      });
      ranking = parseBilibiliVideos(bilibiliMap(root['data'])?['list']);
    } catch (error) {
      lastError = error;
    }

    var latest = const <BilibiliVideo>[];
    try {
      final root = await _publicGet('/x/web-interface/newlist', const {
        'rid': '3',
        'type': '0',
        'pn': '1',
        'ps': '30',
      });
      latest = parseBilibiliVideos(bilibiliMap(root['data'])?['archives']);
    } catch (error) {
      lastError ??= error;
    }

    var third = const <BilibiliVideo>[];
    if (credential != null) {
      try {
        third = await _fetchPersonalizedMusic(credential);
      } catch (error) {
        lastError ??= error;
      }
    }
    if (third.isEmpty) {
      final seeds = ranking.isNotEmpty ? ranking : latest;
      if (seeds.isNotEmpty) {
        final seed = seeds[rotation % seeds.length];
        try {
          final root = await _publicGet('/x/web-interface/archive/related', {
            'bvid': seed.bvid,
          });
          third = parseBilibiliVideos(root['data']);
        } catch (error) {
          lastError ??= error;
        }
      }
    }

    final mixed = _mixVideos(ranking, latest, third);
    if (mixed.isEmpty) {
      final error = lastError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', 'B 站暂时不可用，请稍后重试');
    }
    _setPool(_rotateVideos(mixed, rotation * 9));
  }

  Future<List<BilibiliVideo>> _fetchPersonalizedMusic(
    BilibiliCredential credential,
  ) async {
    final root = await _client.getJson(
      '/x/web-interface/index/top/feed/rcmd',
      query: const {
        'ps': '20',
        'fresh_type': '4',
        'fresh_idx': '1',
        'fresh_idx_1h': '1',
      },
      cookie: credential.cookieHeader,
    );
    final data = bilibiliMap(root['data']);
    final items = bilibiliList(data?['item']) ?? const [];
    final candidates = <String>[];
    for (final raw in items) {
      final item = bilibiliMap(raw);
      if (item == null) continue;
      final goto = bilibiliString(item['goto']);
      if (goto != null && goto != 'av') continue;
      final bvid = bilibiliString(item['bvid']);
      if (bvid != null && !candidates.contains(bvid)) candidates.add(bvid);
      if (candidates.length >= 10) break;
    }
    final music = <BilibiliVideo>[];
    for (final bvid in candidates) {
      try {
        final view = await _publicGet('/x/web-interface/view', {'bvid': bvid});
        final data = bilibiliMap(view['data']);
        if (data == null) continue;
        final tid = bilibiliInt(data['tid']);
        if (tid != null && !bilibiliMusicTids.contains(tid)) continue;
        final video = _videoFromViewData(data);
        if (video != null) music.add(video);
      } catch (_) {
        // 单条首页推荐读取失败不影响其余条目
      }
    }
    return music;
  }

  List<BilibiliVideo> _mixVideos(
    List<BilibiliVideo> ranking,
    List<BilibiliVideo> latest,
    List<BilibiliVideo> third,
  ) {
    final result = <BilibiliVideo>[];
    final seen = <String>{};
    void add(BilibiliVideo video) {
      if (seen.add(video.bvid)) result.add(video);
    }

    var rankingIndex = 0;
    var latestIndex = 0;
    var thirdIndex = 0;
    while (rankingIndex < ranking.length ||
        latestIndex < latest.length ||
        thirdIndex < third.length) {
      for (var i = 0; i < 2 && rankingIndex < ranking.length; i += 1) {
        add(ranking[rankingIndex]);
        rankingIndex += 1;
      }
      if (latestIndex < latest.length) {
        add(latest[latestIndex]);
        latestIndex += 1;
      }
      if (thirdIndex < third.length) {
        add(third[thirdIndex]);
        thirdIndex += 1;
      }
    }
    return result;
  }

  List<BilibiliVideo> _rotateVideos(List<BilibiliVideo> videos, int start) {
    if (videos.isEmpty) return const [];
    final offset = start % videos.length;
    if (offset == 0) return videos;
    return [...videos.sublist(offset), ...videos.sublist(0, offset)];
  }

  Future<void> _ensureSeasonPool({required bool refresh}) async {
    if (!refresh && _seasonPoolLoaded) return;
    final pending = _seasonPoolLoading;
    if (pending != null) return pending;
    final future = _loadSeasonPool();
    _seasonPoolLoading = future;
    try {
      await future;
    } finally {
      if (identical(_seasonPoolLoading, future)) _seasonPoolLoading = null;
    }
  }

  Future<void> _loadSeasonPool() async {
    final identity = await _identityStore.load();
    final rotation = identity.rotation;
    try {
      await _identityStore.advanceRotation();
    } catch (_) {
      // 轮换计数写入失败不影响本次加载
    }
    Object? lastError;
    final candidates = <BilibiliVideo>[];
    final candidateIds = <String>{};
    void addCandidates(List<BilibiliVideo> videos) {
      for (final video in videos) {
        if (candidateIds.add(video.bvid)) candidates.add(video);
      }
    }

    try {
      final root = await _publicGet('/x/web-interface/ranking/v2', const {
        'rid': '3',
        'type': 'all',
      });
      addCandidates(parseBilibiliVideos(bilibiliMap(root['data'])?['list']));
    } catch (error) {
      lastError = error;
    }
    try {
      final root = await _publicGet('/x/web-interface/newlist', const {
        'rid': '3',
        'type': '0',
        'pn': '1',
        'ps': '20',
      });
      addCandidates(
        parseBilibiliVideos(bilibiliMap(root['data'])?['archives']),
      );
    } catch (error) {
      lastError ??= error;
    }
    if (candidates.isNotEmpty) {
      final seed = candidates[rotation % candidates.length];
      try {
        final root = await _publicGet('/x/web-interface/archive/related', {
          'bvid': seed.bvid,
        });
        addCandidates(parseBilibiliVideos(root['data']));
      } catch (error) {
        lastError ??= error;
      }
    }
    if (candidates.isEmpty) {
      final error = lastError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', 'B 站暂时不可用，请稍后重试');
    }
    final start = (rotation * 12) % candidates.length;
    final selected = <BilibiliVideo>[];
    for (var i = 0; i < candidates.length; i += 1) {
      if (selected.length >= seasonDiscoveryLimit) break;
      selected.add(candidates[(start + i) % candidates.length]);
    }
    final seasons = <BilibiliSeason>[];
    final seen = <String>{};
    for (var i = 0; i < selected.length; i += 4) {
      final end = i + 4 > selected.length ? selected.length : i + 4;
      final batch = selected.sublist(i, end);
      final results = await Future.wait([
        for (final video in batch)
          () async {
            try {
              final root = await _publicGet('/x/web-interface/view', {
                'bvid': video.bvid,
              });
              return parseBilibiliSeasonFromView(root['data']);
            } catch (_) {
              return null;
            }
          }(),
      ]);
      for (final season in results) {
        if (season != null && seen.add(season.playlistId)) seasons.add(season);
      }
    }
    _seasonPool = List.unmodifiable(seasons);
    _seasonsByPlaylistId
      ..clear()
      ..addEntries(
        seasons.map((season) => MapEntry(season.playlistId, season)),
      );
    _seasonPoolLoaded = true;
  }

  @override
  Future<MusicFeedPlaylistPage> fetchPlaylists({
    int offset = 0,
    int limit = 20,
  }) async {
    final size = limit.clamp(1, 20);
    await _ensureSeasonPool(refresh: offset == 0);
    final total = _seasonPool.length;
    final start = offset.clamp(0, total);
    final end = (start + size).clamp(0, total);
    final items = [
      for (final season in _seasonPool.sublist(start, end)) season.toPlaylist(),
    ];
    return MusicFeedPlaylistPage(
      items: items,
      hasMore: end < total,
      nextOffset: end,
    );
  }

  @override
  Future<MusicFeedPlaylistPage> searchPlaylists(
    String query, {
    int offset = 0,
    int limit = 20,
    String? cursor,
  }) async {
    throw const MusicFeedException('UNSUPPORTED', 'B 站暂不支持搜索歌单');
  }

  @override
  Future<MusicFeedPlaylistTrackPage> fetchPlaylistTracks(
    String playlistId, {
    int offset = 0,
    int limit = 100,
    String? cursor,
  }) async {
    final parts = playlistId.trim().split(':');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', 'B 站歌单标识无效');
    }
    final mid = parts[0];
    final seasonId = parts[1];
    final season = _seasonsByPlaylistId[playlistId];
    final size = limit.clamp(1, 100);
    const pageSize = 30;
    var pageNum = offset ~/ pageSize + 1;
    var skip = offset % pageSize;
    final videos = <BilibiliVideo>[];
    final seen = <String>{};
    int? total;
    var lastRawCount = 0;
    while (videos.length < size) {
      final root = await _publicGet(
        '/x/polymer/web-space/seasons_archives_list',
        {
          'mid': mid,
          'season_id': seasonId,
          'sort_reverse': 'false',
          'page_num': '$pageNum',
          'page_size': '$pageSize',
        },
      );
      final data = bilibiliMap(root['data']);
      final archives = parseBilibiliVideos(
        data?['archives'],
        fallbackArtist: season?.ownerName,
      );
      lastRawCount = archives.length;
      if (archives.isEmpty) break;
      final meta = bilibiliMap(data?['meta']);
      final pageInfo =
          bilibiliMap(meta?['page']) ??
          bilibiliMap(data?['page']) ??
          bilibiliMap(data?['meta']);
      total ??=
          bilibiliInt(pageInfo?['total']) ??
          bilibiliInt(meta?['total']) ??
          bilibiliInt(data?['total']);
      final start = skip < archives.length ? skip : archives.length;
      skip = 0;
      for (var i = start; i < archives.length && videos.length < size; i += 1) {
        final video = archives[i];
        if (seen.add(video.bvid)) videos.add(video);
      }
      if (total != null && offset + videos.length >= total) break;
      if (archives.length < pageSize) break;
      pageNum += 1;
    }
    for (final video in videos) {
      _rememberVideo(video);
    }
    final nextOffset = offset + videos.length;
    final hasMore =
        videos.isNotEmpty &&
        (total != null ? nextOffset < total : lastRawCount >= pageSize);
    return MusicFeedPlaylistTrackPage(
      items: [for (final video in videos) video.toFeedItem()],
      hasMore: hasMore,
      nextOffset: nextOffset,
      playlist: season?.toPlaylist(),
    );
  }

  @override
  Future<MusicFeedChartPage> fetchCharts() async {
    return MusicFeedChartPage(
      items: [
        for (final chart in bilibiliChartDefinitions)
          MusicFeedChart(
            id: chart.id,
            title: chart.title,
            coverHeaders: bilibiliCoverHeaders,
            description: chart.description,
          ),
      ],
    );
  }

  @override
  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String chartId, {
    int offset = 0,
    int limit = 100,
  }) async {
    final definition = bilibiliChartById(chartId.trim());
    if (definition == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'B 站榜单标识无效');
    }
    final size = limit.clamp(1, 100);
    List<BilibiliVideo> videos;
    if (definition.region) {
      final root = await _publicGet('/x/web-interface/ranking/region', {
        'rid': '${definition.rid}',
        'day': '7',
      });
      videos = parseBilibiliVideos(root['data']);
    } else {
      final root = await _publicGet('/x/web-interface/ranking/v2', const {
        'rid': '3',
        'type': 'all',
      });
      videos = parseBilibiliVideos(bilibiliMap(root['data'])?['list']);
    }
    final total = videos.length;
    final start = offset.clamp(0, total);
    final end = (start + size).clamp(0, total);
    final slice = videos.sublist(start, end);
    for (final video in slice) {
      _rememberVideo(video);
    }
    final cover = videos.isNotEmpty ? videos.first.coverUrl : null;
    return MusicFeedChartTrackPage(
      items: [for (final video in slice) video.toFeedItem()],
      hasMore: end < total,
      nextOffset: end,
      chart: MusicFeedChart(
        id: definition.id,
        title: definition.title,
        coverUrl: cover,
        coverHeaders: bilibiliCoverHeaders,
        trackCount: total,
        description: definition.description,
      ),
    );
  }

  Future<BilibiliVideo> _ensureVideo(String bvid) async {
    final cached = _videosById[bvid];
    if (cached != null && cached.cid != null && cached.cid! > 0) {
      return cached;
    }
    final root = await _publicGet('/x/web-interface/view', {'bvid': bvid});
    final data = bilibiliMap(root['data']);
    if (data == null) {
      throw const MusicFeedException('UNSUPPORTED', '视频不存在或已失效');
    }
    final video = _videoFromViewData(data);
    if (video == null) {
      throw const MusicFeedException('UNSUPPORTED', '视频不存在或已失效');
    }
    _videosById[bvid] = video;
    return video;
  }

  BilibiliVideo? _videoFromViewData(Map<String, dynamic> data) {
    var video = parseBilibiliVideo(data);
    if (video == null) return null;
    if (video.cid == null || video.cid! <= 0) {
      final pages = bilibiliList(data['pages']);
      int? cid;
      if (pages != null && pages.isNotEmpty) {
        cid = bilibiliInt(bilibiliMap(pages.first)?['cid']);
      }
      if (cid != null && cid > 0) {
        video = BilibiliVideo(
          bvid: video.bvid,
          aid: video.aid,
          cid: cid,
          title: video.title,
          artist: video.artist,
          duration: video.duration,
          coverUrl: video.coverUrl,
          tid: video.tid,
          tname: video.tname,
          playCount: video.playCount,
          description: video.description,
        );
      }
    }
    return video;
  }

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async {
    final bvid = trackId.trim();
    if (bvid.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '视频标识不能为空');
    }
    final video = await _ensureVideo(bvid);
    final cid = video.cid;
    if (cid == null || cid <= 0) {
      throw const MusicFeedException('UNSUPPORTED', '视频不存在或已失效');
    }
    final credential = _credential;
    MusicFeedException? authError;
    if (credential != null) {
      try {
        final playback = await _requestPlayback(
          bvid,
          cid,
          credential.cookieHeader,
        );
        if (playback != null) return playback;
      } on MusicFeedException catch (failure) {
        authError = failure;
      }
    }
    final anonymousCookie = await _publicCookie();
    try {
      final playback = await _requestPlayback(bvid, cid, anonymousCookie);
      if (playback != null) return playback;
    } on MusicFeedException catch (failure) {
      if (credential != null &&
          failure.code == 'AUTH_REQUIRED' &&
          authError != null) {
        throw authError;
      }
      rethrow;
    }
    final error = authError;
    if (error != null) throw error;
    throw const MusicFeedException('UNSUPPORTED', '该视频暂不支持播放');
  }

  Future<MusicFeedPlayback?> _requestPlayback(
    String bvid,
    int cid,
    String cookie,
  ) async {
    final root = await _client.getJson(
      '/x/player/playurl',
      query: {
        'bvid': bvid,
        'cid': '$cid',
        'fnval': '4048',
        'fnver': '0',
        'qn': '64',
        'fourk': '1',
      },
      cookie: cookie,
      referer: 'https://www.bilibili.com/video/$bvid',
    );
    final data = bilibiliMap(root['data']);
    if (data == null) return null;
    return _extractPlayback(data, bvid);
  }

  MusicFeedPlayback? _extractPlayback(Map<String, dynamic> data, String bvid) {
    final candidates = <({String url, int bandwidth, int priority})>[];
    void addAudio(Object? raw, int priority) {
      final map = bilibiliMap(raw);
      if (map == null) return;
      final url = _pickMediaUrl(map);
      if (url == null) return;
      candidates.add((
        url: url,
        bandwidth: bilibiliInt(map['bandwidth']) ?? 0,
        priority: priority,
      ));
    }

    final dash = bilibiliMap(data['dash']);
    if (dash != null) {
      addAudio(bilibiliMap(dash['flac'])?['audio'], 3);
      addAudio(bilibiliMap(dash['dolby'])?['audio'], 2);
      final audios = bilibiliList(dash['audio']);
      if (audios != null) {
        for (final raw in audios) {
          addAudio(raw, 1);
        }
      }
    }
    String? chosen;
    if (candidates.isNotEmpty) {
      candidates.sort((left, right) {
        final byPriority = right.priority.compareTo(left.priority);
        if (byPriority != 0) return byPriority;
        return right.bandwidth.compareTo(left.bandwidth);
      });
      chosen = candidates.first.url;
    }
    if (chosen == null) {
      final durl = bilibiliList(data['durl']);
      if (durl != null) {
        for (final raw in durl) {
          final map = bilibiliMap(raw);
          if (map == null) continue;
          chosen = _pickMediaUrl(map);
          if (chosen != null) break;
        }
      }
    }
    if (chosen == null) return null;
    final expiresAt =
        _deadlineFromUrl(chosen) ?? _now().add(const Duration(hours: 2));
    return MusicFeedPlayback(
      streamUrl: chosen,
      expiresAt: expiresAt,
      headers: {
        'User-Agent': bilibiliUserAgent,
        'Referer': 'https://www.bilibili.com/video/$bvid',
      },
      preview: false,
    );
  }

  String? _pickMediaUrl(Map<String, dynamic> map) {
    final base =
        bilibiliString(map['baseUrl']) ?? bilibiliString(map['base_url']);
    final normalizedBase = bilibiliNormalizeMediaUrl(base);
    if (normalizedBase != null) return normalizedBase;
    final direct = bilibiliNormalizeMediaUrl(bilibiliString(map['url']));
    if (direct != null) return direct;
    final backups =
        bilibiliList(map['backupUrl']) ?? bilibiliList(map['backup_url']);
    if (backups != null) {
      for (final raw in backups) {
        final normalized = bilibiliNormalizeMediaUrl(
          raw is String ? raw : null,
        );
        if (normalized != null) return normalized;
      }
    }
    return null;
  }

  DateTime? _deadlineFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final deadline = int.tryParse(uri?.queryParameters['deadline'] ?? '');
    if (deadline == null || deadline <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(deadline * 1000);
  }

  @override
  Future<void> close() async {
    _pool.clear();
    _videosById.clear();
    _seasonsByPlaylistId.clear();
    _seasonPool = const [];
    _seasonPoolLoaded = false;
    _buvidCookie = null;
    _buvidLoading = null;
    if (_ownsTransport) await _transport.close();
  }
}
