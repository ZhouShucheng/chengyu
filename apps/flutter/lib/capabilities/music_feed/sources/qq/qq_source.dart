import 'dart:async';
import 'dart:convert';

import '../../music_feed_charts.dart';
import '../../music_feed_http.dart';
import '../../music_feed_playlists.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import 'qq_credential.dart';
import 'qq_endpoints.dart';
import 'qq_identity.dart';
import 'qq_lyrics.dart';
import 'qq_models.dart';
import 'qq_protocol.dart';

/// QQ 音乐公开推荐音源。
///
/// 推荐池匿名读取公开推荐歌单、推荐新歌与热歌榜；登录后优先尝试猜你喜欢，
/// 失败自动回退公开池。播放地址解析无需登录：匿名可播放免费歌曲完整流，
/// 会员 / 无权限歌曲回退公开 60 秒试听片段；登录后按账号权益请求普通音频，
/// 失败同样回退公开试听；只请求普通音频 / 公开试听流，不调用 VIP 整曲或
/// 加密格式接口。
class QqMusicFeedSource
    implements
        MusicFeedSource,
        MusicFeedLyricsSource,
        MusicFeedPlaylistSource,
        MusicFeedChartSource {
  QqMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    QqIdentityStore? identityStore,
    this.qqCredential = '',
    this.credentialProvider,
    this.timeout = const Duration(seconds: 15),
    this.maxPlaylists = 1,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _identityStore = identityStore ?? MemoryQqIdentityStore(),
       _pool = MusicFeedPool(now: now);

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'qq',
    name: 'QQ 音乐',
    description: '公开推荐歌单、推荐新歌与热歌榜；免费歌曲与试听片段无需登录，登录后可听账号权益内完整歌曲',
    requiresConfig: false,
    supportsLyrics: true,
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final QqIdentityStore _identityStore;
  final String qqCredential;

  /// 动态读取当前登录凭据；登录 / 退出后无需重建音源实例。
  final String Function()? credentialProvider;
  final MusicFeedPool _pool;
  final Duration timeout;
  final int maxPlaylists;

  final Map<String, QqTrack> _tracksById = {};
  final Map<String, String> _mediaMids = {};
  final Map<String, int> _sizeTries = {};
  final Map<String, MusicFeedLyrics?> _lyrics = {};
  final Map<String, Future<MusicFeedLyrics?>> _lyricRequests = {};
  Future<void>? _poolLoading;
  QqMusicClient? _client;

  static const int _radioBatchSize = 5;
  static const int _radioMaxAttempts = 8;

  /// 猜你喜欢接口每次最多返回 5 首且无游标，需要多次取批、去重并保留未消费
  /// 的余量，后续补歌时继续按需拉取。
  final List<QqTrack> _radioBuffer = [];
  final Set<String> _radioKnownIds = {};
  bool _radioStarted = false;
  bool _radioUnavailable = false;

  QqCredential? get _credential =>
      QqCredential.tryParse(credentialProvider?.call() ?? qqCredential);

  QqMusicClient _getClient() {
    final existing = _client;
    if (existing != null &&
        existing.credential?.musicKey == _credential?.musicKey &&
        existing.credential?.uin == _credential?.uin) {
      return existing;
    }
    final client = QqMusicClient(
      transport: _transport,
      credential: _credential,
      timeout: timeout,
    );
    _client = client;
    return client;
  }

  @override
  MusicFeedSourceInfo get info => QqMusicFeedSource.sourceInfo;

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async {
    final radioPage = await _fetchRadioRecommendations(query);
    if (radioPage != null) return radioPage;
    await _ensurePool();
    return _pool.page(
      cursor: query.cursor,
      limit: query.limit,
      excludeIds: [...query.excludeIds, ...query.recentTrackIds],
    );
  }

  Future<MusicFeedPage?> _fetchRadioRecommendations(
    MusicFeedQuery query,
  ) async {
    final credential = _credential;
    if (credential == null || !credential.isValid || _radioUnavailable) {
      return null;
    }
    final limit = query.limit.clamp(1, 50);
    final excluded = <String>{...query.excludeIds, ...query.recentTrackIds};
    final result = <QqTrack>[];

    void takeBuffered() {
      if (_radioBuffer.isEmpty) return;
      final remaining = <QqTrack>[];
      for (final track in _radioBuffer) {
        if (excluded.contains(track.id)) continue;
        if (result.length < limit) {
          result.add(track);
        } else {
          remaining.add(track);
        }
      }
      _radioBuffer
        ..clear()
        ..addAll(remaining);
    }

    takeBuffered();
    final client = _getClient();
    Object? lastError;
    var attempts = 0;
    while (result.length < limit && attempts < _radioMaxAttempts) {
      attempts += 1;
      List<QqTrack> batch;
      try {
        final data = await client.postMusicu(
          module: 'music.radioProxy.MbTrackRadioSvr',
          method: 'get_radio_track',
          param: {
            'id': 99,
            'num': _radioBatchSize,
            'from': 0,
            'scene': 0,
            'song_ids': const <int>[],
          },
        );
        batch = parseQqTracks(data['tracks']);
      } catch (error) {
        lastError = error;
        break;
      }
      if (batch.isEmpty) break;
      var added = 0;
      for (final track in batch) {
        if (!_radioKnownIds.add(track.id)) continue;
        _rememberTrack(track);
        added += 1;
        if (!excluded.contains(track.id)) _radioBuffer.add(track);
      }
      takeBuffered();
      if (added == 0) continue;
    }

    if (result.isEmpty) {
      if (!_radioStarted) {
        _radioUnavailable = true;
        _radioBuffer.clear();
        return null;
      }
      final error = lastError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    if (!_radioStarted && result.length < limit) {
      // 首次加载拿不到足够歌曲时回退公开池，避免只剩少量推荐就结束。
      _radioUnavailable = true;
      _radioBuffer.clear();
      return null;
    }
    _radioStarted = true;
    return MusicFeedPage(
      items: List.unmodifiable(result.map((track) => track.toFeedItem())),
      nextCursor: null,
      hasMore: true,
    );
  }

  Future<void> _ensurePool() async {
    if (_pool.isFresh) return;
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
    final client = _getClient();
    Object? lastError;

    final playlists = <({String id, String title})>[];
    try {
      final data = await client.postMusicu(
        module: 'music.playlist.PlaylistSquare',
        method: 'GetRecommendFeed',
        param: {'From': 0, 'Size': 20},
      );
      final rows = qqList(data['List']) ?? const [];
      for (final raw in rows) {
        final playlist = qqMap(raw);
        final basic =
            qqMap(playlist?['Playlist'])?['basic'] as Map? ??
            qqMap(playlist?['basic']);
        final map = basic?.cast<String, dynamic>();
        final id = qqIdString(map?['tid']) ?? qqIdString(map?['id']);
        final title = qqString(map?['title']) ?? qqString(map?['name']) ?? '';
        if (id != null) playlists.add((id: id, title: title));
      }
    } catch (error) {
      lastError = error;
    }

    final selectedPlaylists = _selectRotated(
      playlists,
      start: rotation,
      limit: maxPlaylists,
    );
    final playlistTracks = <QqTrack>[];
    for (final playlist in selectedPlaylists) {
      try {
        final data = await client.postMusicu(
          module: 'music.srfDissInfo.aiDissInfo',
          method: 'uniform_get_Dissinfo',
          param: {
            'disstid': int.tryParse(playlist.id) ?? playlist.id,
            'enc_host_uin': '',
            'tag': 1,
            'userinfo': 1,
            'song_begin': 0,
            'song_num': 60,
            'onlysonglist': 0,
            'orderlist': 1,
          },
        );
        playlistTracks.addAll(parseQqTracks(data['songlist']));
      } catch (error) {
        lastError = error;
      }
    }

    final newSongs = <QqTrack>[];
    try {
      final type = qqNewSongTypes[rotation % qqNewSongTypes.length];
      final data = await client.postMusicu(
        module: 'newsong.NewSongServer',
        method: 'get_new_song_info',
        param: {'type': type},
      );
      newSongs.addAll(parseQqTracks(data['songlist']));
    } catch (error) {
      lastError = error;
    }

    var mixed = _mixTracks(playlistTracks, newSongs);
    if (mixed.isEmpty) {
      try {
        final data = await client.postMusicu(
          module: 'musicToplist.ToplistInfoServer',
          method: 'GetDetail',
          param: {'topId': qqHotChartId, 'offset': 0, 'num': 60, 'period': ''},
        );
        final chartTracks = parseQqTracks(
          data['songInfoList'] ?? qqMap(data['data'])?['songInfoList'],
        );
        mixed = _mixTracks(const [], chartTracks);
      } catch (error) {
        lastError = error;
      }
    }
    if (mixed.isEmpty) {
      if (lastError is MusicFeedException) throw lastError;
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    _setPool(mixed);
  }

  void _rememberTrack(QqTrack track) {
    _tracksById[track.id] = track;
    if (track.mediaMid != null && track.mediaMid!.trim().isNotEmpty) {
      _mediaMids[track.id] = track.mediaMid!.trim();
    }
    if (track.sizeTry != null) _sizeTries[track.id] = track.sizeTry!;
  }

  void _setPool(List<QqTrack> tracks) {
    for (final track in tracks) {
      _rememberTrack(track);
    }
    _pool.replace(tracks.map((track) => track.toFeedItem()).toList());
  }

  List<T> _selectRotated<T>(
    List<T> items, {
    required int start,
    required int limit,
  }) {
    if (items.isEmpty || limit <= 0) return const [];
    final normalized = start % items.length;
    final count = limit < items.length ? limit : items.length;
    return [
      for (var i = 0; i < count; i += 1) items[(normalized + i) % items.length],
    ];
  }

  List<QqTrack> _mixTracks(List<QqTrack> playlists, List<QqTrack> newSongs) {
    final result = <QqTrack>[];
    final seen = <String>{};
    void add(QqTrack track) {
      if (seen.add(track.id)) result.add(track);
    }

    var playlistIndex = 0;
    var newIndex = 0;
    while (playlistIndex < playlists.length || newIndex < newSongs.length) {
      for (var i = 0; i < 2 && playlistIndex < playlists.length; i += 1) {
        add(playlists[playlistIndex]);
        playlistIndex += 1;
      }
      if (newIndex < newSongs.length) {
        add(newSongs[newIndex]);
        newIndex += 1;
      }
    }
    return result;
  }

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async {
    final id = trackId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌曲标识不能为空');
    }
    final credential = _credential;
    final loggedIn = credential != null && credential.isValid;
    final client = _getClient();
    final identity = await _identityStore.load();
    final guid = isUsableQqGuid(identity.guid) ? identity.guid : '10000';
    final trackFile = await _resolveTrackFile(client, id);
    final mediaMid = trackFile.mediaMid;
    final uin = loggedIn ? credential.uin : '0';
    final loginFlag = loggedIn ? 1 : 0;

    const vkeyCalls = <({String module, String method})>[
      (module: 'music.vkey.GetVkey', method: 'UrlGetVkey'),
      (module: 'vkey.GetVkeyServer', method: 'CgiGetVkey'),
    ];
    Object? lastError;

    Future<MusicFeedPlayback?> requestVkey(
      String filename, {
      bool trial = false,
    }) async {
      final param = <String, dynamic>{
        'guid': guid,
        'songmid': [id],
        'songtype': [0],
        'uin': uin,
        'loginflag': loginFlag,
        'platform': '20',
        'filename': [filename],
      };
      for (final call in vkeyCalls) {
        try {
          final data = await client.postMusicu(
            module: call.module,
            method: call.method,
            param: param,
          );
          final resolved = _extractPlayback(data, forcePreview: trial);
          if (resolved != null) return resolved;
        } catch (error) {
          if (error is MusicFeedException &&
              (error.code == 'AUTH_EXPIRED' || error.code == 'AUTH_REQUIRED')) {
            lastError = error;
          } else {
            lastError ??= error;
          }
        }
      }
      return null;
    }

    for (final quality in qqPlaybackQualities) {
      final filename = '${quality.prefix}$mediaMid$mediaMid.${quality.ext}';
      final resolved = await requestVkey(filename);
      if (resolved != null) return resolved;
    }

    // 完整音频无权限（例如会员歌曲）时回退平台公开 60 秒试听文件；
    // 试听文件名使用单个 media_mid，双写 media_mid 会得到不存在的 CDN 地址。
    final sizeTry = trackFile.sizeTry ?? _sizeTries[id];
    if (sizeTry == null || sizeTry > 0) {
      final trial = await requestVkey('RS02$mediaMid.mp3', trial: true);
      if (trial != null) return trial;
    }

    final error = lastError;
    if (error is MusicFeedException &&
        (error.code == 'AUTH_EXPIRED' || error.code == 'AUTH_REQUIRED')) {
      throw error;
    }
    throw const MusicFeedException('UNSUPPORTED', '该歌曲需要会员或暂无版权，暂不支持播放');
  }

  Future<({String mediaMid, int? sizeTry})> _resolveTrackFile(
    QqMusicClient client,
    String id,
  ) async {
    final knownMid =
        _tracksById[id]?.mediaMid?.trim() ?? _mediaMids[id]?.trim() ?? '';
    final knownSizeTry = _sizeTries[id] ?? _tracksById[id]?.sizeTry;
    if (knownMid.isNotEmpty && knownSizeTry != null) {
      return (mediaMid: knownMid, sizeTry: knownSizeTry);
    }
    try {
      final data = await client.postMusicu(
        module: 'music.trackInfo.UniformRuleCtrl',
        method: 'CgiGetTrackInfo',
        param: {
          'ctx': 0,
          'client': 1,
          'types': [0],
          'modify_stamp': [0],
          'mids': [id],
        },
      );
      final tracks = qqList(data['tracks']);
      final first = tracks == null || tracks.isEmpty
          ? null
          : qqMap(tracks.first);
      final file = qqMap(first?['file']);
      final mediaMid = qqString(file?['media_mid']);
      final sizeTry = qqInt(file?['size_try']);
      if (mediaMid != null) _mediaMids[id] = mediaMid;
      if (sizeTry != null) _sizeTries[id] = sizeTry;
      final resolvedMid = mediaMid ?? (knownMid.isNotEmpty ? knownMid : id);
      if (mediaMid == null) _mediaMids[id] = resolvedMid;
      return (mediaMid: resolvedMid, sizeTry: sizeTry ?? knownSizeTry);
    } catch (_) {
      // 查不到曲目文件信息时按已知 media_mid / 歌曲 MID 兜底
      final resolvedMid = knownMid.isNotEmpty ? knownMid : id;
      _mediaMids[id] = resolvedMid;
      return (mediaMid: resolvedMid, sizeTry: knownSizeTry);
    }
  }

  MusicFeedPlayback? _extractPlayback(
    Map<String, dynamic> data, {
    bool forcePreview = false,
  }) {
    final infos = qqList(data['midurlinfo']);
    if (infos == null || infos.isEmpty) return null;
    final info = qqMap(infos.first);
    if (info == null) return null;
    final purl = qqString(info['purl']);
    if (purl == null) return null;
    final sips = qqList(data['sip']) ?? const [];
    String? base;
    for (final raw in sips) {
      final sip = qqString(raw);
      if (sip == null) continue;
      final https = sip.replaceFirst(RegExp(r'^http://'), 'https://');
      if (https.startsWith('https://')) {
        base = https;
        break;
      }
    }
    base ??= 'https://ws.stream.qqmusic.qq.com/';
    final joined = purl.startsWith('http://') || purl.startsWith('https://')
        ? purl.replaceFirst(RegExp(r'^http://'), 'https://')
        : '${base.endsWith('/') ? base : '$base/'}${purl.replaceFirst(RegExp(r'^/+'), '')}';
    final error = validateQqMediaUrl(joined, label: '播放地址');
    if (error != null) {
      throw MusicFeedException('BAD_RESPONSE', error);
    }
    final preview = forcePreview || _isPreview(info, purl);
    return MusicFeedPlayback(
      streamUrl: joined,
      headers: const {
        'User-Agent': qqMusicUserAgent,
        'Referer': qqMusicReferer,
      },
      preview: preview,
    );
  }

  bool _isPreview(Map<String, dynamic> info, String purl) {
    final trial = info['freeTrialInfo'] ?? info['freetrialinfo'];
    if (trial is Map && trial.isNotEmpty) return true;
    if (trial is List && trial.isNotEmpty) return true;
    if (trial is String && trial.trim().isNotEmpty) return true;
    if (purl.toUpperCase().contains('RS02')) return true;
    final trialFlag = info['try'] ?? info['is_try'];
    if (trialFlag == true || trialFlag == 1) return true;
    return false;
  }

  @override
  Future<MusicFeedLyrics?> fetchLyrics(String trackId) async {
    final id = trackId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌曲标识不能为空');
    }
    if (_lyrics.containsKey(id)) return _lyrics[id];
    final pending = _lyricRequests[id];
    if (pending != null) return pending;
    final future = _loadLyrics(id);
    _lyricRequests[id] = future;
    try {
      return await future;
    } finally {
      _lyricRequests.remove(id);
    }
  }

  Future<MusicFeedLyrics?> _loadLyrics(String id) async {
    final client = _getClient();
    MusicFeedLyrics? parsed;
    try {
      final track = _tracksById[id];
      final data = await client.postMusicu(
        module: 'music.musichallSong.PlayLyricInfo',
        method: 'GetPlayLyricInfo',
        param: {
          'songMID': id,
          if (track != null && track.songId.isNotEmpty)
            'songID': int.tryParse(track.songId) ?? track.songId,
          'trans': 0,
          'roma': 0,
          'crypt': 0,
          'qrc': 0,
        },
      );
      final raw = qqString(data['lyric']) ?? '';
      parsed = parseQqLrc(decodeQqLyricPayload(raw));
    } catch (_) {
      parsed = null;
    }
    if (parsed == null) {
      try {
        final json = await client.getJson(
          qqLegacyLyricUrl(id),
          withAuth: false,
        );
        final raw =
            qqString(json['lyric']) ??
            qqString(qqMap(json['data'])?['lyric']) ??
            '';
        parsed = parseQqLrc(decodeQqLyricPayload(raw));
      } catch (_) {
        parsed = null;
      }
    }
    _rememberLyrics(id, parsed);
    return parsed;
  }

  void _rememberLyrics(String id, MusicFeedLyrics? lyrics) {
    if (lyrics == null || lyrics.lines.isEmpty) return;
    _lyrics.remove(id);
    _lyrics[id] = lyrics;
    while (_lyrics.length > 24) {
      _lyrics.remove(_lyrics.keys.first);
    }
  }

  static const _playlistCoverHeaders = qqCoverHeaders;

  @override
  Future<MusicFeedChartPage> fetchCharts() async {
    final response = await _transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: qqChartDirectoryUrl(),
        headers: {
          'Accept': 'application/json',
          'User-Agent': qqMusicUserAgent,
          'Referer': qqMusicReferer,
        },
        timeout: timeout,
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐榜单目录数据格式不正确');
    }
    final root = qqMap(decoded);
    if (root == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐榜单目录数据格式不正确');
    }
    final code = qqInt(root['code']);
    if (code != null && code != 0) {
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    final rows = qqList(qqMap(root['data'])?['topList']) ?? const [];
    final items = <MusicFeedChart>[];
    final seen = <String>{};
    for (final raw in rows) {
      final row = qqMap(raw);
      if (row == null) continue;
      final numericId = qqInt(row['id']);
      if (numericId != null && qqNonSongChartIds.contains(numericId)) continue;
      final id = qqIdString(row['id']);
      final title = qqString(row['topTitle']) ?? qqString(row['title']);
      if (id == null || title == null || title.isEmpty || !seen.add(id)) {
        continue;
      }
      items.add(
        MusicFeedChart(
          id: id,
          title: title,
          coverUrl: _qqCoverUrl(row['picUrl']),
          coverHeaders: _playlistCoverHeaders,
          playCount: qqInt(row['listenCount']),
        ),
      );
    }
    if (items.isEmpty) {
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时没有榜单，请稍后重试');
    }
    final core = <MusicFeedChart>[];
    final rest = <MusicFeedChart>[];
    final byNumericId = <int, MusicFeedChart>{};
    for (final item in items) {
      final numericId = int.tryParse(item.id);
      if (numericId != null) byNumericId[numericId] = item;
    }
    final coreIds = <String>{};
    for (final id in qqCoreChartIds) {
      final chart = byNumericId[id];
      if (chart != null && coreIds.add(chart.id)) core.add(chart);
    }
    for (final item in items) {
      if (!coreIds.contains(item.id)) rest.add(item);
    }
    return MusicFeedChartPage(items: [...core, ...rest]);
  }

  @override
  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String chartId, {
    int offset = 0,
    int limit = 100,
  }) async {
    final id = chartId.trim();
    final topId = int.tryParse(id);
    if (id.isEmpty || topId == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐榜单标识不能为空');
    }
    final size = limit.clamp(1, 100);
    final data = await _getClient().postMusicu(
      module: 'musicToplist.ToplistInfoServer',
      method: 'GetDetail',
      param: {'topId': topId, 'offset': offset, 'num': size, 'period': ''},
    );
    final info = qqMap(data['data']);
    final rows =
        qqList(data['songInfoList']) ??
        qqList(info?['songInfoList']) ??
        const [];
    final tracks = parseQqTracks(rows);
    final total = qqInt(info?['totalNum']);
    final hasMore =
        tracks.isNotEmpty &&
        (total != null
            ? offset + tracks.length < total
            : tracks.length >= size);
    final title = qqString(info?['title']);
    final meta = title == null
        ? null
        : MusicFeedChart(
            id: id,
            title: title,
            coverHeaders: _playlistCoverHeaders,
            trackCount: total,
            description: qqString(info?['intro']),
          );
    return MusicFeedChartTrackPage(
      items: [for (final track in tracks) track.toFeedItem()],
      hasMore: hasMore,
      nextOffset: offset + tracks.length,
      chart: meta,
    );
  }

  @override
  Future<MusicFeedPlaylistPage> fetchPlaylists({
    int offset = 0,
    int limit = 20,
  }) async {
    final size = limit.clamp(1, 30);
    final client = _getClient();
    final data = await client.postMusicu(
      module: 'music.playlist.PlaylistSquare',
      method: 'GetRecommendFeed',
      param: {'From': offset, 'Size': size},
    );
    final rows = qqList(data['List']) ?? const [];
    final items = <MusicFeedPlaylist>[];
    final seen = <String>{};
    for (final raw in rows) {
      final playlist = qqMap(raw);
      final basic =
          qqMap(playlist?['Playlist'])?['basic'] as Map? ??
          qqMap(playlist?['basic']);
      final map = basic?.cast<String, dynamic>();
      final id = qqIdString(map?['tid']) ?? qqIdString(map?['id']);
      final title = qqString(map?['title']) ?? qqString(map?['name']) ?? '';
      if (id == null || title.isEmpty || !seen.add(id)) continue;
      items.add(
        MusicFeedPlaylist(
          id: id,
          title: title,
          coverUrl:
              _qqCoverUrl(map?['cover']) ??
              _qqCoverUrl(map?['coverUrl']) ??
              _qqCoverUrl(map?['picurl']) ??
              _qqCoverUrl(map?['logo']),
          coverHeaders: _playlistCoverHeaders,
          trackCount: qqInt(map?['songnum']) ?? qqInt(map?['song_cnt']),
          owner:
              qqString(map?['host_nick']) ??
              qqString(map?['nick']) ??
              qqString(qqMap(map?['creator'])?['nick']),
        ),
      );
    }
    if (items.isEmpty) {
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时没有推荐歌单，请稍后重试');
    }
    return MusicFeedPlaylistPage(
      items: items,
      hasMore: rows.length >= size,
      nextOffset: offset + items.length,
    );
  }

  @override
  Future<MusicFeedPlaylistPage> searchPlaylists(
    String query, {
    int offset = 0,
    int limit = 20,
    String? cursor,
  }) async {
    final keyword = query.trim();
    if (keyword.isEmpty) return const MusicFeedPlaylistPage(items: []);
    final size = limit.clamp(1, 30);
    final cursorPage = int.tryParse(cursor ?? '');
    final pageNum = cursorPage ?? (offset ~/ size + 1);
    final data = await _getClient().postMusicu(
      module: 'music.search.SearchCgiService',
      method: 'DoSearchForQQMusicDesktop',
      param: {
        'query': keyword,
        'search_type': 3,
        'num_per_page': size,
        'page_num': pageNum < 1 ? 1 : pageNum,
        'remoteplace': 'sizer.newclient.playlist',
        'grp': 1,
      },
      commOverrides: qqSearchCommOverrides(),
    );
    final body = qqMap(data['body']);
    final rows = qqList(qqMap(body?['songlist'])?['list']) ?? const [];
    final items = <MusicFeedPlaylist>[];
    final seen = <String>{};
    for (final raw in rows) {
      final row = qqMap(raw);
      final id = qqIdString(row?['dissid']) ?? qqIdString(row?['id']);
      final title = _stripQqHighlight(
        qqString(row?['dissname']) ?? qqString(row?['title']),
      );
      if (id == null || title == null || title.isEmpty || !seen.add(id)) {
        continue;
      }
      final creator = qqMap(row?['creator']);
      items.add(
        MusicFeedPlaylist(
          id: id,
          title: title,
          coverUrl:
              _qqCoverUrl(row?['imgurl']) ??
              _qqCoverUrl(row?['imgUrl']) ??
              _qqCoverUrl(row?['cover']),
          coverHeaders: _playlistCoverHeaders,
          trackCount: qqInt(row?['song_count']) ?? qqInt(row?['songcnt']),
          playCount: qqInt(row?['listennum']) ?? qqInt(row?['play_count']),
          owner:
              qqString(creator?['name']) ??
              qqString(creator?['nick']) ??
              qqString(row?['nickname']),
          description:
              qqString(row?['introduction']) ?? qqString(row?['description']),
        ),
      );
    }
    final meta = qqMap(data['meta']);
    final total = qqInt(meta?['estimate_sum']);
    final hasMore =
        items.isNotEmpty &&
        (total != null ? offset + items.length < total : rows.length >= size);
    return MusicFeedPlaylistPage(
      items: items,
      hasMore: hasMore,
      nextOffset: offset + items.length,
      nextCursor: hasMore ? '${pageNum + 1}' : null,
    );
  }

  @override
  Future<MusicFeedPlaylistTrackPage> fetchPlaylistTracks(
    String playlistId, {
    int offset = 0,
    int limit = 100,
    String? cursor,
  }) async {
    final id = playlistId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌单标识不能为空');
    }
    final size = limit.clamp(1, 100);
    final client = _getClient();
    final data = await client.postMusicu(
      module: 'music.srfDissInfo.aiDissInfo',
      method: 'uniform_get_Dissinfo',
      param: {
        'disstid': int.tryParse(id) ?? id,
        'enc_host_uin': '',
        'tag': 1,
        'userinfo': 1,
        'song_begin': offset,
        'song_num': size,
        'onlysonglist': 0,
        'orderlist': 1,
      },
    );
    final tracks = parseQqTracks(data['songlist']);
    final dirinfo = qqMap(data['dirinfo']);
    final meta = _playlistFromDirinfo(dirinfo, fallbackId: id);
    final total = qqInt(dirinfo?['songnum']) ?? qqInt(dirinfo?['song_cnt']);
    final hasMore =
        tracks.isNotEmpty &&
        (total != null
            ? offset + tracks.length < total
            : tracks.length >= size);
    return MusicFeedPlaylistTrackPage(
      items: [for (final track in tracks) track.toFeedItem()],
      hasMore: hasMore,
      nextOffset: offset + tracks.length,
      playlist: meta,
    );
  }

  MusicFeedPlaylist? _playlistFromDirinfo(
    Map<String, dynamic>? dirinfo, {
    required String fallbackId,
  }) {
    if (dirinfo == null) return null;
    final creator = qqMap(dirinfo['creator']);
    final title =
        qqString(dirinfo['title']) ??
        qqString(dirinfo['diss_name']) ??
        qqString(dirinfo['name']);
    if (title == null) return null;
    return MusicFeedPlaylist(
      id: qqIdString(dirinfo['id']) ?? fallbackId,
      title: title,
      coverUrl: _qqCoverUrl(dirinfo['picurl']) ?? _qqCoverUrl(dirinfo['logo']),
      coverHeaders: _playlistCoverHeaders,
      trackCount: qqInt(dirinfo['songnum']) ?? qqInt(dirinfo['song_cnt']),
      owner:
          qqString(dirinfo['host_nick']) ??
          qqString(creator?['nick']) ??
          qqString(creator?['name']),
      description: qqString(dirinfo['desc']),
    );
  }

  @override
  Future<void> close() async {
    _pool.clear();
    _radioBuffer.clear();
    _radioKnownIds.clear();
    _radioStarted = false;
    _radioUnavailable = false;
    _tracksById.clear();
    _mediaMids.clear();
    _sizeTries.clear();
    _lyrics.clear();
    _lyricRequests.clear();
    _client = null;
    if (_ownsTransport) await _transport.close();
  }
}

/// QQ 封面地址统一升级 HTTPS；`basic.cover` 是对象（取 medium / big / small）。
String? _qqCoverUrl(Object? raw) {
  final map = qqMap(raw);
  if (map != null) {
    return _qqHttpsUrl(
      qqString(map['medium_url']) ??
          qqString(map['big_url']) ??
          qqString(map['small_url']) ??
          qqString(map['default_url']),
    );
  }
  return _qqHttpsUrl(qqString(raw));
}

String? _qqHttpsUrl(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  if (value.startsWith('http://')) return 'https://${value.substring(7)}';
  return value;
}

/// QQ 搜索结果标题会带 `<em>` 高亮标签，展示前剥离。
String? _stripQqHighlight(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  final cleaned = value.replaceAll(RegExp(r'<[^>]*>'), '').trim();
  return cleaned.isEmpty ? null : cleaned;
}
