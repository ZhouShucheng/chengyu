import 'dart:async';

import '../../music_feed_http.dart';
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
/// 失败自动回退公开池。播放地址解析需要 QQ 登录态（平台 vkey 匿名请求返回
/// code 1000），只请求普通音频 / 公开试听流，不调用 VIP 整曲或加密格式接口。
class QqMusicFeedSource implements MusicFeedSource, MusicFeedLyricsSource {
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
    description: '公开推荐歌单、推荐新歌与热歌榜；登录后播放免费歌曲或公开试听片段',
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
  final Map<String, MusicFeedLyrics?> _lyrics = {};
  final Map<String, Future<MusicFeedLyrics?>> _lyricRequests = {};
  Future<void>? _poolLoading;
  QqMusicClient? _client;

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
    await _ensurePool();
    return _pool.page(
      cursor: query.cursor,
      limit: query.limit,
      excludeIds: [...query.excludeIds, ...query.recentTrackIds],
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
    final credential = _credential;
    Object? lastError;

    // 登录后优先尝试账号个性化推荐；失败自动回退公开匿名池。
    if (credential != null && credential.isValid) {
      try {
        final data = await client.postMusicu(
          module: 'music.radioProxy.MbTrackRadioSvr',
          method: 'get_radio_track',
          param: {
            'id': 99,
            'num': 20,
            'from': 0,
            'scene': 0,
            'song_ids': const <int>[],
          },
        );
        final tracks = parseQqTracks(data['tracks']);
        if (tracks.isNotEmpty) {
          _setPool(tracks);
          return;
        }
      } catch (error) {
        lastError = error;
      }
    }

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

  void _setPool(List<QqTrack> tracks) {
    for (final track in tracks) {
      _tracksById[track.id] = track;
      if (track.mediaMid != null && track.mediaMid!.trim().isNotEmpty) {
        _mediaMids[track.id] = track.mediaMid!.trim();
      }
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
    if (credential == null || !credential.isValid) {
      throw const MusicFeedException('AUTH_REQUIRED', '请先登录 QQ 音乐');
    }
    final client = _getClient();
    final identity = await _identityStore.load();
    final mediaMid = await _resolveMediaMid(client, id);
    final candidates = <String>[];
    for (final quality in qqPlaybackQualities) {
      candidates.add('${quality.prefix}$mediaMid$mediaMid.${quality.ext}');
    }

    Object? lastError;
    for (final filename in candidates) {
      try {
        final data = await client.postMusicu(
          module: 'music.vkey.GetVkey',
          method: 'UrlGetVkey',
          param: {
            'guid': identity.guid,
            'songmid': [id],
            'songtype': [0],
            'uin': credential.uin,
            'loginflag': 1,
            'platform': '20',
            'filename': [filename],
          },
        );
        final resolved = _extractPlayback(data, credential: credential);
        if (resolved != null) return resolved;
      } catch (error) {
        lastError = error;
      }
      try {
        final data = await client.postMusicu(
          module: 'vkey.GetVkeyServer',
          method: 'CgiGetVkey',
          param: {
            'guid': identity.guid,
            'songmid': [id],
            'songtype': [0],
            'uin': credential.uin,
            'loginflag': 1,
            'platform': '20',
            'filename': [filename],
          },
        );
        final resolved = _extractPlayback(data, credential: credential);
        if (resolved != null) return resolved;
      } catch (error) {
        lastError ??= error;
      }
    }
    if (lastError is MusicFeedException &&
        (lastError.code == 'AUTH_EXPIRED' ||
            lastError.code == 'AUTH_REQUIRED')) {
      throw lastError;
    }
    throw const MusicFeedException('UNSUPPORTED', '该歌曲需要会员或暂无版权，暂不支持播放');
  }

  Future<String> _resolveMediaMid(QqMusicClient client, String id) async {
    final known =
        _tracksById[id]?.mediaMid?.trim() ?? _mediaMids[id]?.trim() ?? '';
    if (known.isNotEmpty) return known;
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
      final mediaMid = qqString(qqMap(first?['file'])?['media_mid']);
      if (mediaMid != null) {
        _mediaMids[id] = mediaMid;
        return mediaMid;
      }
    } catch (_) {
      // 查不到 media_mid 时按歌曲 MID 兜底
    }
    _mediaMids[id] = id;
    return id;
  }

  MusicFeedPlayback? _extractPlayback(
    Map<String, dynamic> data, {
    required QqCredential credential,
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
    final preview = _isPreview(info, purl);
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

  @override
  Future<void> close() async {
    _pool.clear();
    _tracksById.clear();
    _mediaMids.clear();
    _lyrics.clear();
    _lyricRequests.clear();
    _client = null;
    if (_ownsTransport) await _transport.close();
  }
}
