import 'dart:convert';

import '../../music_feed_types.dart';
import 'qq_crypto.dart';
import 'qq_credential.dart';
import 'qq_endpoints.dart';

/// QQ 音乐接口客户端：统一处理 `musicu.fcg` 信封、登录态 Cookie、错误码与
/// `musics.fcg` 的 zzc 签名 + ag-1 请求加密。
class QqMusicClient {
  QqMusicClient({
    required this.transport,
    this.credential,
    this.timeout = const Duration(seconds: 15),
  });

  final MusicFeedTransport transport;
  final QqCredential? credential;
  final Duration timeout;

  static const Set<int> authExpiredCodes = {
    301,
    1000,
    1001,
    1002,
    1003,
    104009,
  };

  bool get isLoggedIn => credential?.isValid == true;

  Map<String, dynamic> _comm({Map<String, dynamic>? overrides}) {
    final current = credential;
    final uin = current?.uin ?? '0';
    final key = current?.musicKey ?? '';
    final map = qqWebComm(uin: uin);
    if (current != null) {
      map['authst'] = key;
      map['tmeLoginType'] = current.loginType;
      if (key.isNotEmpty) {
        final gtk = qqHash33(key, init: 5381);
        map['g_tk'] = gtk;
        map['g_tk_new_20200303'] = gtk;
      }
    }
    if (overrides != null) map.addAll(overrides);
    return map;
  }

  Map<String, String> _headers({bool json = true, bool withCookie = true}) => {
    'Accept': 'application/json',
    'User-Agent': qqMusicUserAgent,
    'Referer': qqMusicReferer,
    if (json) 'Content-Type': 'application/json; charset=utf-8',
    if (withCookie && isLoggedIn) 'Cookie': credential!.cookieHeader,
  };

  /// 调用 `musicu.fcg`，返回 `req_0.data`；业务块 / 外层错误码均检查。
  Future<Map<String, dynamic>> postMusicu({
    required String module,
    required String method,
    required Map<String, dynamic> param,
    Map<String, dynamic>? commOverrides,
    bool allowEmptyData = false,
  }) async {
    final payload = <String, dynamic>{
      'comm': _comm(overrides: commOverrides),
      'req_0': {'module': module, 'method': method, 'param': param},
    };
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: qqMusicGateway,
        headers: _headers(),
        body: jsonEncode(payload),
        timeout: timeout,
      ),
    );
    _throwForHttp(response, action: 'QQ 音乐');
    final root = _decodeJson(response.body);
    _checkEnvelope(root, action: 'QQ 音乐');
    final block = qqMap(root['req_0']);
    final data = qqMap(block?['data']);
    if (data == null) {
      if (allowEmptyData) return const <String, dynamic>{};
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
    return data;
  }

  /// 登录后的账号写接口：`musics.fcg` + zzc 签名 + ag-1 请求加密。
  Future<Map<String, dynamic>> postSigned({
    required String module,
    required String method,
    required Map<String, dynamic> param,
    bool allowEmptyData = false,
  }) async {
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_REQUIRED', '请先登录 QQ 音乐');
    }
    final payload = <String, dynamic>{
      'comm': _comm(),
      'req_0': {'module': module, 'method': method, 'param': param},
    };
    final plainBody = jsonEncode(payload);
    final sign = qqWebSign(plainBody);
    final encrypted = qqEncryptAg1(plainBody);
    final uri = Uri.parse(qqMusicSignedGateway)
        .replace(queryParameters: {'sign': sign, 'encoding': 'ag-1'});
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: uri.toString(),
        headers: {
          'Accept': '*/*',
          'User-Agent': qqMusicUserAgent,
          'Referer': qqMusicReferer,
          'Origin': 'https://y.qq.com',
          'Content-Type': 'text/plain;charset=UTF-8',
          'Cookie': credential!.cookieHeader,
        },
        body: encrypted,
        timeout: timeout,
      ),
    );
    _throwForHttp(response, action: 'QQ 音乐');
    final bytes = response.bodyBytes;
    Map<String, dynamic> root;
    try {
      if (bytes != null && bytes.isNotEmpty) {
        root = qqDecodeAg1(bytes);
      } else {
        root = _decodeJson(response.body);
      }
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
    _checkEnvelope(root, action: 'QQ 音乐');
    final block = qqMap(root['req_0']);
    final data = qqMap(block?['data']);
    if (data == null) {
      if (allowEmptyData) return const <String, dynamic>{};
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
    return data;
  }

  /// GET 请求（歌词 / 账号资料 / 歌单列表等旧 CGI）。
  Future<MusicFeedHttpResponse> get(
    String url, {
    bool withAuth = true,
    bool allowEmptyBody = false,
  }) async {
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: url,
        headers: _headers(json: false, withCookie: withAuth),
        timeout: timeout,
      ),
    );
    _throwForHttp(response, action: 'QQ 音乐');
    if (!allowEmptyBody && response.body.trim().isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
    return response;
  }

  Future<Map<String, dynamic>> getJson(
    String url, {
    bool withAuth = true,
  }) async {
    final response = await get(url, withAuth: withAuth);
    return _decodeJson(response.body);
  }

  void _throwForHttp(MusicFeedHttpResponse response, {required String action}) {
    if (response.status == 401 || response.status == 403) {
      if (!isLoggedIn) {
        throw MusicFeedException('UPSTREAM', '$action暂时不可用，请稍后重试');
      }
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status >= 200 && response.status < 300) return;
    if (response.status == 429) {
      throw const MusicFeedException('RATE_LIMITED', '请求过于频繁，请稍后重试');
    }
    if (response.status >= 500) {
      throw MusicFeedException('UPSTREAM', '$action暂时不可用，请稍后重试');
    }
    throw MusicFeedException(
      'HTTP_${response.status}',
      '$action请求失败（${response.status}）',
    );
  }

  void _checkEnvelope(Map<String, dynamic> root, {required String action}) {
    final outer = qqInt(root['code']);
    if (outer != null && outer != 0) {
      _throwBusinessCode(outer, action: action);
    }
    final block = qqMap(root['req_0']);
    final code = qqInt(block?['code']);
    if (code != null && code != 0) {
      _throwBusinessCode(code, action: action);
    }
    if (block == null) {
      throw MusicFeedException('BAD_RESPONSE', '$action返回数据格式不正确');
    }
  }

  Never _throwBusinessCode(int code, {required String action}) {
    if (authExpiredCodes.contains(code)) {
      if (!isLoggedIn) {
        throw MusicFeedException('UPSTREAM', '$action暂时不可用，请稍后重试');
      }
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (code == 104003) {
      throw const MusicFeedException('UNSUPPORTED', '该歌曲需要会员或暂无版权，暂不支持播放');
    }
    if (code == 2000) {
      throw const MusicFeedException('UNSUPPORTED', '当前请求需要签名，请稍后重试');
    }
    if (code == 80105) {
      throw const MusicFeedException('UPSTREAM', 'QQ 音乐账号操作未生效，请稍后重试');
    }
    if (code == 104013) {
      throw const MusicFeedException('UNSUPPORTED', '当前设备暂不支持该操作');
    }
    throw MusicFeedException('UPSTREAM', '$action暂时不可用，请稍后重试');
  }

  Map<String, dynamic> _decodeJson(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('invalid json');
      }
      return decoded.cast<String, dynamic>();
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
  }
}

Map<String, dynamic>? qqMap(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? qqList(Object? raw) => raw is List ? raw : null;

String? qqString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

String? qqIdString(Object? raw) {
  if (raw is num) return raw.toString();
  return qqString(raw);
}

int? qqInt(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

/// 校验 QQ 媒体地址必须为 HTTPS 且位于允许域名。
String? validateQqMediaUrl(String raw, {required String label}) {
  final value = raw.trim();
  if (value.isEmpty) return '$label不能为空';
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    return '$label必须使用 HTTPS';
  }
  final host = uri.host.toLowerCase();
  final allowed = qqMediaHostSuffixes.any(
    (suffix) => host == suffix.substring(1) || host.endsWith(suffix),
  );
  if (!allowed) return '$label域名不受支持';
  return null;
}
