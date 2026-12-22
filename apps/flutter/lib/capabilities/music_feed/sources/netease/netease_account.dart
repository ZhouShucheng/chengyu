import 'dart:convert';
import 'dart:math';

import '../../music_feed_types.dart';
import 'netease_credential.dart';
import 'netease_crypto.dart';
import 'netease_endpoints.dart';
import 'netease_models.dart';
import 'netease_protocol.dart';

/// 网易云音乐账号库客户端：读取账号歌单 / 喜欢歌曲 / 红心状态，并执行
/// 收藏、歌单增删与新建歌单。
///
/// 只读接口用登录 Cookie 的普通 GET；写接口使用网页端 `weapi` 请求加密并
/// 附带 `os=web` 浏览器身份（仅用于账号请求，不用于音频解密）。凭据由控制器
/// 从保险库读取，本类不落盘、不打印。
class NeteaseAccountApi {
  NeteaseAccountApi({
    required this.transport,
    required this.credential,
    this.timeout = const Duration(seconds: 15),
    this.weapiSecretKey,
  });

  final MusicFeedTransport transport;
  final NeteaseCredential credential;
  final Duration timeout;

  /// 仅测试固定向量时注入；正常请求随机生成。
  final String? weapiSecretKey;

  static const int _pageLimit = 100;

  bool get _hasUid => credential.hasUid;

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'User-Agent': neteaseUserAgent,
    'Referer': neteaseReferer,
    'Cookie': credential.cookieHeader,
  };

  Future<Map<String, dynamic>> _getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: neteaseUrl(path, query),
        headers: _headers,
        timeout: timeout,
      ),
    );
    _throwForHttp(response);
    final root = _decodeJson(response.body);
    final code = neteaseInt(root['code']);
    if (code != null && code != 200) {
      _throwBusinessCode(code, root);
    }
    return root;
  }

  Future<Map<String, dynamic>> _postWeapi(
    String path,
    Map<String, dynamic> data,
  ) async {
    final payload = <String, dynamic>{
      ...data,
      'csrf_token': credential.csrf,
      'e_r': false,
    };
    final encrypted = neteaseWeapiEncrypt(payload, secretKey: weapiSecretKey);
    final body = Uri(
      queryParameters: {
        'params': encrypted.params,
        'encSecKey': encrypted.encSecKey,
      },
    ).query;
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: 'https://music.163.com$path',
        headers: {
          'Accept': 'application/json',
          'User-Agent': neteaseWebUserAgent,
          'Referer': neteaseReferer,
          'Origin': 'https://music.163.com',
          'Content-Type': 'application/x-www-form-urlencoded',
          'Cookie': _webCookieHeader(),
        },
        body: body,
        timeout: timeout,
      ),
    );
    _throwForHttp(response);
    final root = _decodeJson(response.body);
    return root;
  }

  String _webCookieHeader() {
    final random = _createRandom();
    final nuid = _randomHex(random, 32);
    final now = DateTime.now().millisecondsSinceEpoch;
    final wnmcid = '${_randomLetters(random, 6)}.$now.01.0';
    final parts = <String>[
      'os=web',
      'MUSIC_U=${credential.musicU.trim()}',
      if (credential.csrf.trim().isNotEmpty) '__csrf=${credential.csrf.trim()}',
      '__remember_me=true',
      '_ntes_nuid=$nuid',
      '_ntes_nnid=$nuid,$now',
      'WEVNSM=1.0.0',
      'WNMCID=$wnmcid',
      'deviceId=${credential.webDeviceId}',
      'ntes_kaola_ad=1',
      'NMTID=${_randomHex(random, 32)}',
    ];
    return parts.join('; ');
  }

  static Random _createRandom() {
    try {
      return Random.secure();
    } catch (_) {
      return Random();
    }
  }

  static String _randomHex(Random random, int length) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i += 1) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  static String _randomLetters(Random random, int length) {
    const letters = 'abcdefghijklmnopqrstuvwxyz';
    final buffer = StringBuffer();
    for (var i = 0; i < length; i += 1) {
      buffer.write(letters[random.nextInt(letters.length)]);
    }
    return buffer.toString();
  }

  Future<NeteaseAccountPlaylistPage> fetchMyPlaylists({
    int offset = 0,
    int limit = _pageLimit,
  }) async {
    if (!_hasUid) {
      throw const MusicFeedException('AUTH_REQUIRED', '账号资料不完整，请刷新资料后重试');
    }
    final size = limit.clamp(1, 100);
    final root = await _getJson('/api/user/playlist', {
      'uid': credential.uid,
      'offset': '$offset',
      'limit': '$size',
      'includeVideo': 'true',
    });
    final rows = neteaseList(root['playlist']) ?? const [];
    final items = <NeteaseAccountPlaylist>[];
    final seen = <String>{};
    for (final raw in rows) {
      final playlist = _parsePlaylist(raw);
      if (playlist != null && seen.add(playlist.id)) items.add(playlist);
    }
    final more = root['more'] == true;
    final hasMore = more && rows.isNotEmpty;
    return NeteaseAccountPlaylistPage(
      items: items,
      hasMore: hasMore,
      nextOffset: offset + rows.length,
    );
  }

  /// 读取歌单详情：`trackIds` 提供完整顺序，`tracks` 只取当前页需要的歌曲。
  Future<NeteaseAccountTrackPage> fetchPlaylistTracks(
    NeteaseAccountPlaylist playlist, {
    int offset = 0,
    int limit = _pageLimit,
  }) async {
    final size = limit.clamp(1, 100);
    final detail = await _getJson('/api/v6/playlist/detail', {
      'id': playlist.id,
      'n': '100000',
      's': '8',
    });
    final map = neteaseMap(detail['playlist']);
    final metadata = map == null ? null : _parsePlaylist(map);
    final rawIds = neteaseList(map?['trackIds']) ?? const [];
    final ids = <String>[];
    final seen = <String>{};
    for (final raw in rawIds) {
      final id = neteaseIdString(neteaseMap(raw)?['id'] ?? raw);
      if (id != null && seen.add(id)) ids.add(id);
    }
    if (ids.isEmpty) {
      final inline = parseNeteaseTracks(map?['tracks']);
      final sliced = offset >= inline.length
          ? const <NeteaseTrack>[]
          : inline.sublist(offset, (offset + size).clamp(0, inline.length));
      return NeteaseAccountTrackPage(
        tracks: sliced,
        hasMore: offset + sliced.length < inline.length,
        nextOffset: offset + sliced.length,
        playlist: metadata,
      );
    }
    final end = (offset + size) < ids.length ? offset + size : ids.length;
    final slice = offset >= ids.length
        ? const <String>[]
        : ids.sublist(offset, end);
    final songs = <String, NeteaseTrack>{};
    for (var i = 0; i < slice.length; i += 100) {
      final batch = slice.sublist(
        i,
        i + 100 > slice.length ? slice.length : i + 100,
      );
      final query = jsonEncode([
        for (final id in batch) {'id': int.tryParse(id) ?? id},
      ]);
      final root = await _getJson('/api/v3/song/detail', {'c': query});
      for (final track in parseNeteaseTracks(root['songs'])) {
        songs[track.id] = track;
      }
    }
    final ordered = <NeteaseTrack>[];
    for (final id in slice) {
      final track = songs[id];
      if (track != null) ordered.add(track);
    }
    return NeteaseAccountTrackPage(
      tracks: ordered,
      hasMore: end < ids.length,
      nextOffset: end,
      playlist: metadata,
    );
  }

  /// 读取账号红心歌曲 id 集合；用于补全推荐流曲目的初始收藏状态。
  Future<Set<String>> fetchLikedIds() async {
    if (!_hasUid) return const {};
    final root = await _getJson('/api/song/like/get', {'uid': credential.uid});
    final rows = neteaseList(root['ids']) ?? const [];
    final result = <String>{};
    for (final raw in rows) {
      final id = neteaseIdString(raw);
      if (id != null) result.add(id);
    }
    return result;
  }

  /// 收藏 / 取消收藏（红心）：使用当前网页端 `/weapi/song/like`。
  Future<void> setLiked(String trackId, bool liked) async {
    final root = await _postWeapi('/weapi/song/like', {
      'alg': 'itembased',
      'trackId': trackId,
      'like': liked,
      'time': '3',
      if (_hasUid) 'userid': credential.uid,
    });
    _checkWrite(root);
  }

  /// 加入歌单；返回 false 表示歌单内已存在（code 502）。
  Future<bool> addTrackToPlaylist(String playlistId, String trackId) async {
    final root = await _postPlaylistTracks('add', playlistId, trackId);
    final code = neteaseInt(root['code']);
    if (code == 502) return false;
    _checkWrite(root);
    return true;
  }

  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final root = await _postPlaylistTracks('del', playlistId, trackId);
    _checkWrite(root);
  }

  Future<Map<String, dynamic>> _postPlaylistTracks(
    String op,
    String playlistId,
    String trackId,
  ) async {
    Map<String, dynamic> request(List<String> ids) => {
      'op': op,
      'pid': playlistId,
      'trackIds': jsonEncode(ids),
      'imme': 'true',
    };
    var root = await _postWeapi(
      '/weapi/v1/playlist/manipulate/tracks',
      request([trackId]),
    );
    if (neteaseInt(root['code']) == 512 && op == 'add') {
      root = await _postWeapi(
        '/weapi/v1/playlist/manipulate/tracks',
        request([trackId, trackId]),
      );
    }
    return root;
  }

  Future<String> createPlaylist(String name) async {
    final root = await _postWeapi('/weapi/playlist/create', {
      'name': name,
      'privacy': '0',
      'type': 'NORMAL',
    });
    _checkWrite(root);
    final id =
        neteaseIdString(root['id']) ??
        neteaseIdString(neteaseMap(root['playlist'])?['id']);
    if (id == null) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐返回数据格式不正确');
    }
    return id;
  }

  NeteaseAccountPlaylist? _parsePlaylist(Object? raw) {
    final map = neteaseMap(raw);
    if (map == null) return null;
    final id = neteaseIdString(map['id']);
    final title = neteaseString(map['name']) ?? neteaseString(map['title']);
    if (id == null || title == null) return null;
    final creator = neteaseMap(map['creator']);
    final ownerId =
        neteaseIdString(creator?['userId']) ??
        neteaseIdString(map['userId']) ??
        '';
    final ownerName =
        neteaseString(creator?['nickname']) ??
        neteaseString(map['nickname']) ??
        '';
    final specialType = neteaseInt(map['specialType']);
    final subscribed = map['subscribed'] == true;
    final isLiked = specialType == 5;
    final isOwned = ownerId.isEmpty ? !subscribed : ownerId == credential.uid;
    return NeteaseAccountPlaylist(
      id: id,
      title: title,
      ownerId: ownerId,
      ownerName: ownerName,
      coverUrl: neteaseCoverUrl(map['coverImgUrl'] ?? map['coverUrl']),
      trackCount: neteaseInt(map['trackCount']),
      isOwned: isOwned,
      isLiked: isLiked,
      description: neteaseString(map['description']) ?? '',
    );
  }

  void _throwForHttp(MusicFeedHttpResponse response) {
    if (response.status >= 200 && response.status < 300) return;
    if (response.status == 401 || response.status == 403) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status == 429) {
      throw const MusicFeedException('RATE_LIMITED', '请求过于频繁，请稍后重试');
    }
    if (response.status >= 500) {
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    throw MusicFeedException(
      'HTTP_${response.status}',
      '网易云音乐请求失败（${response.status}）',
    );
  }

  Map<String, dynamic> _decodeJson(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('invalid json');
      }
      return decoded.cast<String, dynamic>();
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐返回数据格式不正确');
    }
  }

  void _checkWrite(Map<String, dynamic> root) {
    final code = neteaseInt(root['code']);
    if (code == null || code == 200 || code == 0) return;
    _throwBusinessCode(code, root);
  }

  Never _throwBusinessCode(int code, Map<String, dynamic> root) {
    final message =
        neteaseString(root['message']) ?? neteaseString(root['msg']) ?? '';
    if (code == 301 || code == 302) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (code == 405) {
      throw const MusicFeedException('RATE_LIMITED', '操作过于频繁，请稍后重试');
    }
    if (code == -460 || code == -462) {
      throw const MusicFeedException(
        'RISK_CONTROL',
        '网易云音乐暂时拦截了本次操作，请稍后再试或切换网络',
      );
    }
    if (code == 400 || code == 401) {
      throw MusicFeedException(
        'UNSUPPORTED',
        message.isNotEmpty ? message : '该歌曲暂时无法操作',
      );
    }
    if (code == 502) {
      throw const MusicFeedException('DUPLICATE', '歌单内已存在该歌曲');
    }
    if (code == 512) {
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    throw MusicFeedException(
      'UPSTREAM',
      message.isNotEmpty ? message : '网易云音乐账号操作未生效，请稍后重试',
    );
  }
}
