import 'dart:convert';
import 'dart:math';

import '../../../platform_login/providers/soda/soda_car_crypto.dart';
import '../../music_feed_types.dart';
import 'soda_car_credential.dart';
import 'soda_car_protocol.dart';
import 'soda_models.dart';

/// 汽水车机账号歌单：包含系统「我喜欢的音乐」（`isLiked`）、系统歌单
/// （如「抖音收藏的音乐」）、用户自建歌单与收藏歌单。
///
/// 官方歌单类型：`type == 1` 是「我喜欢的音乐」，`2 / 3 / 11` 是用户自建歌单，
/// `4`（以及部分账号的 `10`）是抖音收藏等系统歌单。只有 `2 / 3 / 11` 的
/// 自建歌单可以通过 `/playlist/append/` 与 `/playlist/delete/` 修改；
/// 喜欢歌单走收藏接口，其余系统歌单与未知类型只读。
class SodaAccountPlaylist {
  const SodaAccountPlaylist({
    required this.id,
    required this.title,
    this.ownerId = '',
    this.ownerName = '',
    this.coverUrl,
    this.trackCount,
    this.isOwned = true,
    this.isLiked = false,
    this.type,
    this.description = '',
  });

  final String id;
  final String title;
  final String ownerId;
  final String ownerName;
  final String? coverUrl;

  /// 官方返回的歌曲数量；`null` 表示列表接口没有返回或暂时无法确定，
  /// 不能当成 0 首展示。
  final int? trackCount;

  final bool isOwned;
  final bool isLiked;
  final int? type;
  final String description;

  bool get isEditable => isOwned && !isLiked && const {2, 3, 11}.contains(type);

  bool get isSystem => isOwned && !isLiked && !isEditable;

  bool get isReadOnly => !isEditable;

  SodaAccountPlaylist copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    String? description,
  }) => SodaAccountPlaylist(
    id: id,
    title: title ?? this.title,
    ownerId: ownerId,
    ownerName: ownerName,
    coverUrl: coverUrl ?? this.coverUrl,
    trackCount: trackCount ?? this.trackCount,
    isOwned: isOwned,
    isLiked: isLiked,
    type: type,
    description: description ?? this.description,
  );
}

class SodaAccountPlaylistPage {
  const SodaAccountPlaylistPage({
    required this.items,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<SodaAccountPlaylist> items;
  final bool hasMore;
  final String nextCursor;
}

class SodaAccountTrackPage {
  const SodaAccountTrackPage({
    required this.tracks,
    required this.hasMore,
    required this.nextCursor,
    this.playlist,
  });

  final List<SodaTrack> tracks;
  final bool hasMore;
  final String nextCursor;
  final SodaAccountPlaylist? playlist;
}

/// 汽水音乐车机账号库客户端：读取歌单 / 喜欢歌曲，收藏歌曲与维护歌单。
///
/// 使用与登录相同的 ticket-guard 签名头和 `common_params.user_id`；凭据由
/// 控制器从保险库读取并在登录失效时刷新一次，本类不落盘、不打印凭据。
class SodaCarAccountApi {
  SodaCarAccountApi({
    required this.transport,
    required this.credential,
    required this.now,
    this.timeout = const Duration(seconds: 15),
  });

  static const _oauthBase = 'https://open.douyin.com';
  static const _qishuiBase = 'https://open.qishui.com';
  static const _platformPrefix = '/api/luna/v1/platform';

  final MusicFeedTransport transport;
  final SodaCarCredential credential;
  final DateTime Function() now;
  final Duration timeout;
  final Random _random = Random();
  String? _clientToken;

  String get _userId => credential.userId.trim().isNotEmpty
      ? credential.userId.trim()
      : credential.openId.trim();

  Future<SodaAccountPlaylistPage> fetchMyPlaylists({
    int count = 100,
    String cursor = '',
  }) async {
    final data = await _post('/me/playlist/', {
      'count': count.clamp(1, 100),
      'cursor': cursor,
      'item_types': const ['playlist'],
    });
    final rows = _list(data['playlists']) ?? _list(data['playlist_list']);
    final items = <SodaAccountPlaylist>[];
    if (rows != null) {
      for (final raw in rows) {
        final playlist = _parsePlaylist(raw, owned: true);
        if (playlist != null) items.add(playlist);
      }
    }
    return SodaAccountPlaylistPage(
      items: items,
      hasMore: data['has_more'] == true,
      nextCursor: _idString(data['next_cursor']) ?? '',
    );
  }

  Future<SodaAccountPlaylistPage> fetchCollectedPlaylists({
    int count = 100,
    String cursor = '',
  }) async {
    final data = await _post('/me/collection/mixed/', {
      'count': count.clamp(1, 100),
      'cursor': cursor,
      'item_types': const ['playlist'],
    });
    final rows = _list(data['mixed_collections']);
    final items = <SodaAccountPlaylist>[];
    if (rows != null) {
      for (final raw in rows) {
        final map = _map(raw);
        if (map == null) continue;
        final itemType =
            _string(map['item_type']) ??
            _string(map['type']) ??
            _string(_map(map['playlist'])?['item_type']);
        if (itemType != null && itemType != 'playlist') continue;
        final playlist = _parsePlaylist(map, owned: false);
        if (playlist != null) items.add(playlist);
      }
    }
    return SodaAccountPlaylistPage(
      items: items,
      hasMore: data['has_more'] == true,
      nextCursor: _idString(data['next_cursor']) ?? '',
    );
  }

  Future<SodaAccountTrackPage> fetchPlaylistTracks(
    SodaAccountPlaylist playlist, {
    int count = 100,
    String? cursor,
  }) async {
    final initialCursor = cursor ?? (playlist.isLiked ? '' : '0');
    final data = await _postWithClientToken('/playlist/detail/', {
      'playlist_id': playlist.id,
      'owner_id': playlist.ownerId,
      'count': count.clamp(1, 100),
      'cursor': initialCursor,
      'type': playlist.isLiked ? 1 : null,
    });
    final rows =
        _list(data['media_entities']) ??
        _list(data['media_list']) ??
        _list(data['media_resources']);
    final tracks = <SodaTrack>[];
    final seen = <String>{};
    if (rows != null) {
      for (final raw in rows) {
        final track = parseSodaCarTrack(
          raw,
          collectedFallback: playlist.isLiked,
        );
        if (track != null && seen.add(track.id)) tracks.add(track);
      }
    }
    final rawPlaylist = _map(data['playlist']);
    final parsedPlaylist = rawPlaylist == null
        ? null
        : _parsePlaylist(
            rawPlaylist,
            owned: playlist.isOwned,
            fallbackTitle: playlist.title,
          );
    return SodaAccountTrackPage(
      tracks: tracks,
      hasMore: data['has_more'] == true,
      nextCursor: _idString(data['next_cursor']) ?? '',
      playlist: parsedPlaylist,
    );
  }

  Future<void> collectTrack(String trackId) async {
    await _post('/media/collect/', {
      'media': [
        {'id': trackId, 'type': 'track'},
      ],
      'scene': '',
      'collect_action': 1,
    }, allowEmptyData: true);
  }

  Future<void> uncollectTrack(String trackId) async {
    await _post('/media/cancel/collect/', {
      'media': [
        {'id': trackId, 'type': 'track'},
      ],
    }, allowEmptyData: true);
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    await _post('/playlist/append/', {
      'playlist_id': playlistId,
      'media': [
        {'id': trackId, 'type': 'track'},
      ],
    }, allowEmptyData: true);
  }

  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    await _post('/playlist/delete/', {
      'playlist_id': playlistId,
      'media': [
        {'id': trackId, 'type': 'track'},
      ],
    }, allowEmptyData: true);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool allowEmptyData = false,
  }) async {
    final uri = Uri.parse('$_oauthBase$_platformPrefix$path').replace(
      queryParameters: sodaCarPlatformParams(
        credential.deviceId,
        now: now(),
        nonce: _random.nextInt(65536),
      ),
    );
    final payload = <String, dynamic>{
      ...body,
      'common_params': {if (_userId.isNotEmpty) 'user_id': _userId},
    };
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: uri.toString(),
        headers: {
          'Accept': 'application/json',
          'User-Agent': sodaCarUserAgent,
          'Content-Type': 'application/json; charset=utf-8',
          ...sodaCarGuardHeaders(
            ticket: credential.ticket,
            guardTsSign: credential.guardTsSign,
            guardCert: credential.guardCert,
            privateKeyB64: credential.guardKey,
            path: path,
            now: now(),
          ),
        },
        body: jsonEncode(payload),
        timeout: timeout,
      ),
    );
    if (response.status == 401 || response.status == 403) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status < 200 || response.status >= 300) {
      if (response.status >= 500) {
        throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
      }
      throw MusicFeedException(
        'HTTP_${response.status}',
        '汽水音乐请求失败（${response.status}）',
      );
    }
    final root = _decodeJsonBody(response.body);
    final data = _map(root['data']);
    final code =
        _int(root['err_no']) ??
        _int(root['error_code']) ??
        _int(data?['error_code']) ??
        0;
    if (code != 0) {
      if (const {
        28001003,
        28001007,
        28001008,
        10007,
        28003048,
      }.contains(code)) {
        throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      if (code == 28035006) {
        throw const MusicFeedException('UNSUPPORTED', '当前账号暂不支持该操作');
      }
      throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
    }
    if (data == null) {
      if (allowEmptyData) return const <String, dynamic>{};
      throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    return data;
  }

  /// 公开客户端令牌读取接口（如 `/playlist/detail/`）：使用公开 `client_token`
  /// 而不是账号 ticket-guard；令牌过期时刷新一次，不触发账号重新扫码。
  Future<Map<String, dynamic>> _postWithClientToken(
    String path,
    Map<String, dynamic> body, {
    bool allowEmptyData = false,
  }) async {
    final userId = _userId;
    for (var attempt = 0; attempt < 2; attempt += 1) {
      final token = await _getClientToken(forceRefresh: attempt > 0);
      final uri = Uri.parse('$_oauthBase$_platformPrefix$path').replace(
        queryParameters: sodaCarPlatformParams(
          credential.deviceId,
          now: now(),
          nonce: _random.nextInt(65536),
        ),
      );
      final payload = <String, dynamic>{
        ...body,
        'common_params': {if (userId.isNotEmpty) 'user_id': userId},
      };
      final response = await _send(
        MusicFeedHttpRequest(
          method: 'POST',
          url: uri.toString(),
          headers: {
            'Accept': 'application/json',
            'User-Agent': sodaCarUserAgent,
            'Content-Type': 'application/json; charset=utf-8',
            'access-token': token,
          },
          body: jsonEncode(payload),
          timeout: timeout,
        ),
      );
      if (response.status == 401 || response.status == 403) {
        if (attempt == 0) {
          _clientToken = null;
          continue;
        }
        throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
      }
      if (response.status < 200 || response.status >= 300) {
        if (response.status >= 500) {
          throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
        }
        throw MusicFeedException(
          'HTTP_${response.status}',
          '汽水音乐请求失败（${response.status}）',
        );
      }
      final root = _decodeJsonBody(response.body);
      final data = _map(root['data']);
      final code =
          _int(root['err_no']) ??
          _int(root['error_code']) ??
          _int(data?['error_code']) ??
          0;
      if (code != 0) {
        if (const {28001003, 28001007, 28001008, 10007}.contains(code)) {
          if (attempt == 0) {
            _clientToken = null;
            continue;
          }
          throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
        }
        if (code == 28035006) {
          throw const MusicFeedException('UNSUPPORTED', '当前账号暂不支持该操作');
        }
        throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
      }
      if (data == null) {
        if (allowEmptyData) return const <String, dynamic>{};
        throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
      }
      return data;
    }
    throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
  }

  Future<String> _getClientToken({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = _clientToken;
      if (cached != null && cached.isNotEmpty) return cached;
    }
    final uri = Uri.parse('$_qishuiBase$_platformPrefix/client/token/get/')
        .replace(
          queryParameters: {
            ...sodaCarPlatformParams(
              credential.deviceId,
              now: now(),
              nonce: _random.nextInt(65536),
            ),
            'trigger_type': 'cold_start',
          },
        );
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: uri.toString(),
        headers: const {
          'Accept': 'application/json',
          'User-Agent': sodaCarUserAgent,
        },
        timeout: timeout,
      ),
    );
    if (response.status == 401 ||
        response.status == 403 ||
        response.status >= 500) {
      throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
    }
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        '汽水音乐请求失败（${response.status}）',
      );
    }
    final root = _decodeJsonBody(response.body);
    final data = _map(root['data']);
    final code =
        _int(root['err_no']) ??
        _int(root['error_code']) ??
        _int(data?['error_code']) ??
        0;
    if (code != 0) {
      throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
    }
    final token =
        _string(root['client_token']) ?? _string(data?['client_token']);
    if (token == null) {
      throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    _clientToken = token;
    return token;
  }

  Future<MusicFeedHttpResponse> _send(MusicFeedHttpRequest request) async {
    try {
      return await transport.send(request);
    } on MusicFeedException {
      rethrow;
    } catch (_) {
      throw const MusicFeedException('NETWORK', '网络异常，请检查网络后重试');
    }
  }

  Map<String, dynamic> _decodeJsonBody(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('invalid account json');
      }
      return decoded.cast<String, dynamic>();
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
  }
}

SodaAccountPlaylist? _parsePlaylist(
  Object? raw, {
  required bool owned,
  String? fallbackTitle,
}) {
  final outer = _map(raw);
  if (outer == null) return null;
  final pl = _map(outer['playlist']) ?? outer;
  final base = _map(pl['base_info']) ?? pl;
  final id = _idString(base['id']) ?? _idString(pl['id']);
  if (id == null) return null;
  final type = _int(base['type']) ?? _int(pl['type']);
  final isLiked = type == 1;
  final title =
      _string(base['title']) ??
      _string(base['name']) ??
      _string(pl['title']) ??
      _string(pl['name']) ??
      fallbackTitle ??
      (isLiked ? '我喜欢的音乐' : null);
  if (title == null) return null;
  final relation = _map(pl['relation_info']);
  final owner = _map(pl['owner_info']) ?? _map(relation?['owner']);
  final ownerId =
      _string(base['owner_id']) ??
      _string(pl['owner_id']) ??
      _string(owner?['id']) ??
      '';
  final ownerName =
      _string(owner?['nickname']) ??
      _string(owner?['name']) ??
      _string(pl['owner_name']) ??
      '';
  final display = _map(pl['display_info']);
  final coverUrl =
      _coverUrl(base['cover_url']) ??
      _coverUrl(display?['url_cover']) ??
      _coverUrl(display?['cover_url']) ??
      _coverUrl(pl['url_cover']) ??
      _coverUrl(pl['cover_url']);
  final stats = _map(pl['stats_info']);
  final trackCount = _playlistTrackCount(pl, base, stats);
  return SodaAccountPlaylist(
    id: id,
    title: isLiked && title.isEmpty ? '我喜欢的音乐' : title,
    ownerId: ownerId,
    ownerName: ownerName,
    coverUrl: coverUrl,
    trackCount: trackCount == null ? null : (trackCount < 0 ? 0 : trackCount),
    isOwned: owned,
    isLiked: isLiked,
    type: type,
    description: _string(base['desc']) ?? _string(pl['desc']) ?? '',
  );
}

const List<String> _trackCountKeys = [
  'track_count',
  'track_cnt',
  'count_tracks',
  'media_count',
  'song_count',
  'song_cnt',
];

int? _playlistTrackCount(
  Map<String, dynamic> pl,
  Map<String, dynamic> base,
  Map<String, dynamic>? stats,
) {
  int? readMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    for (final key in _trackCountKeys) {
      final value = _int(map[key]);
      if (value != null) return value;
    }
    for (final key in const [
      'resource_cnt',
      'resource_count',
      'stats_info',
      'stats',
      'stat_info',
    ]) {
      final nested = _map(map[key]);
      if (nested == null) continue;
      for (final countKey in _trackCountKeys) {
        final value = _int(nested[countKey]);
        if (value != null) return value;
      }
    }
    return null;
  }

  return readMap(base) ??
      readMap(pl) ??
      readMap(stats) ??
      _searchTrackCount(pl, 0);
}

int? _searchTrackCount(Object? raw, int depth) {
  if (depth > 4) return null;
  final map = _map(raw);
  if (map == null) return null;
  for (final key in _trackCountKeys) {
    final value = _int(map[key]);
    if (value != null) return value;
  }
  for (final entry in map.entries) {
    if (const {
      'owner_info',
      'relation_info',
      'display_info',
      'url_cover',
      'cover_url',
    }.contains(entry.key)) {
      continue;
    }
    final value = entry.value;
    if (value is Map) {
      final found = _searchTrackCount(value, depth + 1);
      if (found != null) return found;
    }
  }
  return null;
}

String? _coverUrl(Object? raw) {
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

Map<String, dynamic>? _map(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? _list(Object? raw) => raw is List ? raw : null;

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

String? _idString(Object? raw) {
  if (raw is num) return raw.toString();
  return _string(raw);
}

int? _int(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}
