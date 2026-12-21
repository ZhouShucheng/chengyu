import 'dart:convert';
import 'dart:math';

import '../../music_feed_types.dart';
import '../../shared/music_feed_validation.dart';
import 'soda_car_protocol.dart';
import 'soda_models.dart';

/// 车机开放平台推荐流客户端：公开 client_token 读取 `feed/song-tab`，
/// 登录后通过 `common_params.user_id` 传递账号标识；不使用账号 ticket-guard
/// 读取账号私有数据，也不解析加密播放信息。
class SodaCarApi {
  SodaCarApi({
    required this.transport,
    required this.now,
    required this.deviceId,
    this.timeout = const Duration(seconds: 15),
  });

  static const _oauthBase = 'https://open.douyin.com';
  static const _qishuiBase = 'https://open.qishui.com';

  final MusicFeedTransport transport;
  final DateTime Function() now;
  final String deviceId;
  final Duration timeout;
  final Random _random = Random();
  String? _clientToken;

  /// 拉取默认车机推荐流（登录后带 user_id），返回解析后的曲目。
  Future<List<SodaTrack>> fetchFeedTracks({
    String credential = '',
    int count = 20,
    int requestIndex = 0,
  }) async {
    final index = requestIndex < 0 ? 0 : requestIndex;
    final body = <String, dynamic>{
      'played_media': const [],
      'is_first_request': index == 0,
      'with_client_cache': index != 0,
      'is_did_first_request': false,
      'count': count.clamp(1, 50),
      'feed_preference': {
        'scene_mode_id': null,
        'scene_mode_select_time': null,
        'preference_mode': null,
        'total_request_count': index + 1,
        'preference_mode_request_count': index + 1,
        'current_mode_request_count': index + 1,
      },
    };
    final data = await _postPlatform(
      '/feed/song-tab/',
      body,
      credential: credential,
    );
    final items = data['items'];
    if (items is! List) {
      throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    final tracks = <SodaTrack>[];
    final seen = <String>{};
    for (final raw in items) {
      final item = _map(raw);
      if (item == null) continue;
      final track = parseSodaCarTrack(item);
      if (track != null && seen.add(track.id)) tracks.add(track);
    }
    return tracks;
  }

  Future<Map<String, dynamic>> _postPlatform(
    String path,
    Map<String, dynamic> body, {
    String credential = '',
    bool retry = true,
  }) async {
    final userId = _credentialUserId(credential);
    var token = await _getClientToken();
    final uri = Uri.parse('$_oauthBase$sodaCarPlatformPrefix$path').replace(
      queryParameters: sodaCarPlatformParams(
        deviceId,
        now: now(),
        nonce: _random.nextInt(65536),
      ),
    );
    final payload = <String, dynamic>{
      ...body,
      'common_params': {if (userId.isNotEmpty) 'user_id': userId},
    };
    final response = await _send(
      'POST',
      uri.toString(),
      headers: {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
        'Content-Type': 'application/json; charset=utf-8',
        'access-token': token,
      },
      body: jsonEncode(payload),
    );
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        feedHttpFailureMessage(
          response.status,
          authMessage: '汽水音乐暂时无法访问，请稍后重试',
          notFoundMessage: '汽水音乐接口暂时不可用，请稍后重试',
          serverMessage: '汽水音乐暂时不可用，请稍后重试',
          fallbackPrefix: '汽水音乐请求失败',
        ),
      );
    }
    final json = decodeMusicFeedObject(
      response.body,
      invalidJsonMessage: '汽水音乐返回数据格式不正确',
      invalidShapeMessage: '汽水音乐返回数据格式不正确',
    );
    final data = _map(json['data']);
    final code =
        _int(json['err_no']) ??
        _int(json['error_code']) ??
        _int(data?['error_code']) ??
        0;
    if (code == 28001008 && retry) {
      _clientToken = null;
      return _postPlatform(path, body, credential: credential, retry: false);
    }
    if (code != 0) {
      throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
    }
    if (data == null) {
      throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    return data;
  }

  Future<String> _getClientToken() async {
    final cached = _clientToken;
    if (cached != null && cached.isNotEmpty) return cached;
    final uri =
        Uri.parse('$_qishuiBase$sodaCarPlatformPrefix/client/token/get/')
            .replace(
              queryParameters: {
                ...sodaCarPlatformParams(
                  deviceId,
                  now: now(),
                  nonce: _random.nextInt(65536),
                ),
                'trigger_type': 'cold_start',
              },
            );
    final response = await _send(
      'GET',
      uri.toString(),
      headers: const {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
      },
    );
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        feedHttpFailureMessage(
          response.status,
          authMessage: '汽水音乐暂时无法访问，请稍后重试',
          notFoundMessage: '汽水音乐接口暂时不可用，请稍后重试',
          serverMessage: '汽水音乐暂时不可用，请稍后重试',
          fallbackPrefix: '汽水音乐请求失败',
        ),
      );
    }
    final json = decodeMusicFeedObject(
      response.body,
      invalidJsonMessage: '汽水音乐返回数据格式不正确',
      invalidShapeMessage: '汽水音乐返回数据格式不正确',
    );
    final data = _map(json['data']);
    final token =
        musicFeedString(json['client_token']) ??
        musicFeedString(data?['client_token']);
    if (token == null) {
      throw const MusicFeedException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    _clientToken = token;
    return token;
  }

  Future<MusicFeedHttpResponse> _send(
    String method,
    String url, {
    required Map<String, String> headers,
    String? body,
  }) async {
    try {
      return await transport.send(
        MusicFeedHttpRequest(
          method: method,
          url: url,
          headers: headers,
          body: body,
          timeout: timeout,
        ),
      );
    } on MusicFeedException {
      rethrow;
    } catch (_) {
      throw const MusicFeedException('NETWORK', '网络异常，请检查网络后重试');
    }
  }

  String _credentialUserId(String credential) {
    final trimmed = credential.trim();
    if (trimmed.isEmpty) return '';
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return '';
      final map = decoded.cast<String, dynamic>();
      return musicFeedString(map['userId']) ??
          musicFeedString(map['openId']) ??
          '';
    } catch (_) {
      return '';
    }
  }
}

Map<String, dynamic>? _map(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

int? _int(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}
