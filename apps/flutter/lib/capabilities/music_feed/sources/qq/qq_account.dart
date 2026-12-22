import '../../music_feed_types.dart';
import 'qq_credential.dart';
import 'qq_models.dart';
import 'qq_protocol.dart';

/// QQ 音乐账号库客户端：读取收藏 / 歌单、查询收藏状态与维护歌单。
///
/// 只读接口使用登录 Cookie 的普通 `musicu.fcg` / 旧 CGI；红心写操作走
/// `musics.fcg` 的 zzc 签名 + ag-1 请求加密，普通歌单增删走登录态 `musicu.fcg`。
/// 凭据由控制器从保险库读取，本类不落盘、不打印。
class QqAccountApi {
  QqAccountApi({
    required this.transport,
    required this.credential,
    this.timeout = const Duration(seconds: 15),
  });

  final MusicFeedTransport transport;
  final QqCredential credential;
  final Duration timeout;

  late final QqMusicClient _client = QqMusicClient(
    transport: transport,
    credential: credential,
    timeout: timeout,
  );
  final Map<String, ({String songId, int songType})> _identities = {};

  static const String likedPlaylistId = 'liked';

  Future<QqAccountPlaylistPage> fetchMyPlaylists({
    int count = 100,
    String cursor = '',
  }) async {
    final offset = int.tryParse(cursor.trim()) ?? 0;
    final size = count.clamp(1, 100);
    final uri = Uri.https('c.y.qq.com', '/rsc/fcgi-bin/fcg_user_created_diss', {
      'hostuin': credential.uin,
      'sin': '$offset',
      'size': '$size',
      'format': 'json',
    });
    final root = await _client.getJson(uri.toString());
    _checkLegacyCode(root);
    final data = qqMap(root['data']);
    final rows = qqList(data?['disslist']) ?? const [];
    final items = <QqAccountPlaylist>[];
    var hasLiked = false;
    for (final raw in rows) {
      final playlist = _parseCreatedPlaylist(raw);
      if (playlist == null) continue;
      if (playlist.isLiked) hasLiked = true;
      items.add(playlist);
    }
    if (offset == 0 && !hasLiked) {
      items.insert(
        0,
        const QqAccountPlaylist(
          id: likedPlaylistId,
          dirId: '201',
          title: '我喜欢的音乐',
          isOwned: true,
          isLiked: true,
        ),
      );
    }
    final total = qqInt(data?['totoal']) ?? qqInt(data?['total']);
    final hasMore = total != null
        ? offset + rows.length < total
        : rows.length >= size;
    return QqAccountPlaylistPage(
      items: items,
      hasMore: hasMore,
      nextCursor: hasMore ? '${offset + rows.length}' : '',
    );
  }

  Future<QqAccountPlaylistPage> fetchCollectedPlaylists({
    int count = 100,
    String cursor = '',
  }) async {
    final offset = int.tryParse(cursor.trim()) ?? 0;
    final size = count.clamp(1, 100);
    final uri = Uri.https(
      'c.y.qq.com',
      '/fav/fcgi-bin/fcg_get_profile_order_asset.fcg',
      {
        'ct': '20',
        'cid': '205360956',
        'userid': credential.uin,
        'reqtype': '3',
        'sin': '$offset',
        'ein': '${offset + size}',
        'format': 'json',
      },
    );
    final root = await _client.getJson(uri.toString());
    final code = qqInt(root['code']) ?? 0;
    if (code == 4000) {
      // 隐私设置导致无法读取收藏歌单时按空列表处理，不影响自建歌单。
      return const QqAccountPlaylistPage(
        items: [],
        hasMore: false,
        nextCursor: '',
      );
    }
    _checkLegacyCode(root);
    final data = qqMap(root['data']);
    final rows = qqList(data?['cdlist']) ?? const [];
    final items = <QqAccountPlaylist>[];
    for (final raw in rows) {
      final map = qqMap(raw);
      if (map == null) continue;
      final id = qqIdString(map['dissid']) ?? qqIdString(map['tid']);
      final title = qqString(map['dissname']) ?? qqString(map['title']);
      if (id == null || title == null) continue;
      items.add(
        QqAccountPlaylist(
          id: id,
          dirId: qqIdString(map['dirid']),
          title: title,
          ownerName: qqString(map['nickname']) ?? '',
          coverUrl: qqString(map['logo']) ?? qqString(map['diss_cover']),
          trackCount: qqInt(map['songnum']) ?? qqInt(map['song_cnt']),
          isOwned: false,
          isLiked: false,
          description: qqString(map['desc']) ?? '',
        ),
      );
    }
    final hasMore = rows.length >= size;
    return QqAccountPlaylistPage(
      items: items,
      hasMore: hasMore,
      nextCursor: hasMore ? '${offset + rows.length}' : '',
    );
  }

  Future<QqAccountTrackPage> fetchPlaylistTracks(
    QqAccountPlaylist playlist, {
    int count = 100,
    String? cursor,
  }) async {
    final offset = int.tryParse(cursor?.trim() ?? '') ?? 0;
    final size = count.clamp(1, 100);
    if (playlist.isLiked) {
      final data = await _client.postMusicu(
        module: 'music.srfDissInfo.DissInfo',
        method: 'CgiGetDiss',
        param: {
          'disstid': 0,
          'dirid': 201,
          'tag': true,
          'song_begin': offset,
          'song_num': size,
          'userinfo': true,
          'orderlist': true,
        },
      );
      return _parseTrackPage(
        data,
        playlist,
        offset: offset,
        size: size,
        fallbackTitle: '我喜欢的音乐',
      );
    }
    final data = await _client.postMusicu(
      module: 'music.srfDissInfo.aiDissInfo',
      method: 'uniform_get_Dissinfo',
      param: {
        'disstid': int.tryParse(playlist.id) ?? playlist.id,
        'enc_host_uin': '',
        'tag': 1,
        'userinfo': 1,
        'song_begin': offset,
        'song_num': size,
        'onlysonglist': 0,
        'orderlist': 1,
      },
    );
    return _parseTrackPage(
      data,
      playlist,
      offset: offset,
      size: size,
      fallbackTitle: playlist.title,
    );
  }

  QqAccountTrackPage _parseTrackPage(
    Map<String, dynamic> data,
    QqAccountPlaylist playlist, {
    required int offset,
    required int size,
    required String fallbackTitle,
  }) {
    final rows = qqList(data['songlist']) ?? const [];
    final tracks = <QqTrack>[];
    final seen = <String>{};
    for (final raw in rows) {
      final track = parseQqTrack(raw);
      if (track == null) continue;
      final mapped = playlist.isLiked
          ? QqTrack(
              id: track.id,
              songId: track.songId,
              songType: track.songType,
              title: track.title,
              artist: track.artist,
              album: track.album,
              durationSeconds: track.durationSeconds,
              coverUrl: track.coverUrl,
              mediaMid: track.mediaMid,
              payPlay: track.payPlay,
              collected: true,
            )
          : track;
      if (seen.add(mapped.id)) tracks.add(mapped);
    }
    final dirinfo = qqMap(data['dirinfo']);
    final metadata = _parseDirinfo(
      dirinfo,
      fallbackId: playlist.id,
      fallbackTitle: fallbackTitle,
      owned: playlist.isOwned,
      liked: playlist.isLiked,
    );
    final total =
        qqInt(data['total_song_num']) ??
        qqInt(data['songlist_size']) ??
        qqInt(dirinfo?['songnum']) ??
        metadata?.trackCount;
    final rawHasMore = data['hasmore'] ?? data['has_more'];
    final bool hasMore;
    if (rawHasMore == true || rawHasMore == 1) {
      hasMore = true;
    } else if (rawHasMore == false || rawHasMore == 0) {
      hasMore = false;
    } else if (total != null) {
      hasMore = offset + tracks.length < total;
    } else {
      hasMore = rows.length >= size;
    }
    final nextOffset = offset + tracks.length;
    return QqAccountTrackPage(
      tracks: tracks,
      hasMore: hasMore,
      nextCursor: hasMore ? '$nextOffset' : '',
      playlist: metadata,
    );
  }

  Future<Map<String, bool>> fetchFavoriteStatus(List<String> mids) async {
    final ids = <String>[];
    for (final mid in mids) {
      final value = mid.trim();
      if (value.isNotEmpty && !ids.contains(value)) ids.add(value);
    }
    if (ids.isEmpty) return const {};
    final data = await _client.postMusicu(
      module: 'music.musicasset.SongFavRead',
      method: 'IsSongFanByMid',
      param: {'ids': ids.take(100).toList()},
    );
    final fan = qqMap(data['m_fan']) ?? qqMap(qqMap(data['data'])?['m_fan']);
    if (fan == null) return const {};
    final result = <String, bool>{};
    for (final entry in fan.entries) {
      if (entry.value is bool) result[entry.key] = entry.value as bool;
      if (entry.value is num) result[entry.key] = (entry.value as num) != 0;
    }
    return result;
  }

  /// 收藏（红心）单曲：使用签名 + ag-1 通道，写操作不自动重试。
  Future<void> collectTrack(String trackId) async {
    final identity = await _resolveSongIdentity(trackId);
    final data = await _client.postSigned(
      module: 'music.musicasset.PlaylistDetailWrite',
      method: 'AddSonglist',
      param: {
        'dirId': 201,
        'v_songInfo': [
          {
            'songId': int.tryParse(identity.songId) ?? identity.songId,
            'songType': identity.songType,
          },
        ],
      },
      allowEmptyData: true,
    );
    _checkWriteResult(data);
  }

  Future<void> uncollectTrack(String trackId) async {
    final identity = await _resolveSongIdentity(trackId);
    final data = await _client.postSigned(
      module: 'music.musicasset.PlaylistDetailWrite',
      method: 'DelSonglist',
      param: {
        'dirId': 201,
        'v_songInfo': [
          {
            'songId': int.tryParse(identity.songId) ?? identity.songId,
            'songType': identity.songType,
          },
        ],
      },
      allowEmptyData: true,
    );
    _checkWriteResult(data);
  }

  Future<void> addTrackToPlaylist(
    QqAccountPlaylist playlist,
    String trackId,
  ) async {
    if (!playlist.isEditable) {
      throw const MusicFeedException('UNSUPPORTED', '该歌单只能查看，不能添加歌曲');
    }
    final identity = await _resolveSongIdentity(trackId);
    final dirId = int.tryParse(playlist.dirId ?? '');
    if (dirId == null) {
      throw const MusicFeedException('UNSUPPORTED', '歌单信息不完整，请刷新后重试');
    }
    final data = await _client.postMusicu(
      module: 'music.musicasset.PlaylistDetailWrite',
      method: 'AddSonglist',
      param: {
        'dirId': dirId,
        'bFmtUtf8': true,
        'dirName': playlist.title,
        'tid': int.tryParse(playlist.id) ?? playlist.id,
        'v_songInfo': [
          {
            'songId': int.tryParse(identity.songId) ?? identity.songId,
            'songType': identity.songType,
          },
        ],
      },
      allowEmptyData: true,
    );
    _checkWriteResult(data);
  }

  Future<void> removeTrackFromPlaylist(
    QqAccountPlaylist playlist,
    String trackId,
  ) async {
    if (!playlist.isEditable) {
      throw const MusicFeedException('UNSUPPORTED', '只能管理自建歌单');
    }
    final identity = await _resolveSongIdentity(trackId);
    final dirId = int.tryParse(playlist.dirId ?? '');
    if (dirId == null) {
      throw const MusicFeedException('UNSUPPORTED', '歌单信息不完整，请刷新后重试');
    }
    final data = await _client.postMusicu(
      module: 'music.musicasset.PlaylistDetailWrite',
      method: 'DelSonglist',
      param: {
        'dirId': dirId,
        'bFmtUtf8': true,
        'dirName': playlist.title,
        'tid': int.tryParse(playlist.id) ?? playlist.id,
        'v_songInfo': [
          {
            'songId': int.tryParse(identity.songId) ?? identity.songId,
            'songType': identity.songType,
          },
        ],
      },
      allowEmptyData: true,
    );
    _checkWriteResult(data);
  }

  Future<({String songId, int songType})> _resolveSongIdentity(
    String mid,
  ) async {
    final key = mid.trim();
    final cached = _identities[key];
    if (cached != null) return cached;
    final data = await _client.postMusicu(
      module: 'music.trackInfo.UniformRuleCtrl',
      method: 'CgiGetTrackInfo',
      param: {
        'ctx': 0,
        'client': 1,
        'types': [0],
        'modify_stamp': [0],
        'mids': [key],
      },
    );
    final rows = qqList(data['tracks']);
    if (rows == null || rows.isEmpty) {
      throw const MusicFeedException('UNSUPPORTED', '暂时无法获取歌曲信息');
    }
    final track = qqMap(rows.first);
    final id = qqIdString(track?['id']);
    if (id == null) {
      throw const MusicFeedException('UNSUPPORTED', '暂时无法获取歌曲信息');
    }
    final identity = (
      songId: id,
      songType: qqInt(track?['songtype']) ?? qqInt(track?['type']) ?? 0,
    );
    _identities[key] = identity;
    return identity;
  }

  void _checkWriteResult(Map<String, dynamic> data) {
    final retCode = qqInt(data['retCode']) ?? qqInt(data['retcode']);
    if (retCode != null && retCode != 0) {
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐账号操作未生效，请稍后重试');
    }
    final code = qqInt(data['code']);
    if (code != null && code != 0) {
      if (QqMusicClient.authExpiredCodes.contains(code)) {
        throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐账号操作未生效，请稍后重试');
    }
  }

  void _checkLegacyCode(Map<String, dynamic> root) {
    final code = qqInt(root['code']);
    if (code == null || code == 0) return;
    if (QqMusicClient.authExpiredCodes.contains(code)) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
  }
}

QqAccountPlaylist? _parseCreatedPlaylist(Object? raw) {
  final map = qqMap(raw);
  if (map == null) return null;
  final tid = qqIdString(map['tid']);
  final dirid = qqIdString(map['dirid']);
  if (tid == null || tid == '0') return null;
  final title = qqString(map['diss_name']) ?? qqString(map['name']);
  if (title == null) return null;
  final isLiked = dirid == '201';
  return QqAccountPlaylist(
    id: isLiked ? QqAccountApi.likedPlaylistId : tid,
    dirId: dirid,
    title: isLiked ? '我喜欢的音乐' : title,
    coverUrl: qqString(map['diss_cover']) ?? qqString(map['cover']),
    trackCount: qqInt(map['song_cnt']) ?? qqInt(map['songnum']),
    isOwned: true,
    isLiked: isLiked,
    description: qqString(map['desc']) ?? '',
  );
}

QqAccountPlaylist? _parseDirinfo(
  Map<String, dynamic>? dirinfo, {
  required String fallbackId,
  required String fallbackTitle,
  required bool owned,
  required bool liked,
}) {
  if (dirinfo == null) return null;
  final id = qqIdString(dirinfo['id']) ?? fallbackId;
  final title =
      qqString(dirinfo['title']) ??
      qqString(dirinfo['diss_name']) ??
      fallbackTitle;
  final creator = qqMap(dirinfo['creator']);
  return QqAccountPlaylist(
    id: liked ? QqAccountApi.likedPlaylistId : id,
    dirId: qqIdString(dirinfo['dirid']),
    title: liked ? '我喜欢的音乐' : title,
    ownerName:
        qqString(dirinfo['host_nick']) ?? qqString(creator?['nick']) ?? '',
    coverUrl: qqString(dirinfo['picurl']) ?? qqString(dirinfo['logo']),
    trackCount: qqInt(dirinfo['songnum']) ?? qqInt(dirinfo['song_cnt']),
    isOwned: owned,
    isLiked: liked,
    description: qqString(dirinfo['desc']) ?? '',
  );
}
