import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../music_feed_types.dart';
import 'youtube_endpoints.dart';

/// YouTube 页面 HTML 的体积上限：首页现在 2 MB 以上（约 2.4 MB），
/// 沿用传输层 2 MB 的 JSON 默认上限会直接截断，会话拿不到 `STS`。
const int youtubeHtmlMaxBytes = 8 * 1024 * 1024;

/// 从 YouTube 首页 HTML 解析出的网页会话配置。
///
/// 登录态播放使用当前 Cookie 会话的 `visitorData` 与完整客户端上下文，
/// 避免把匿名 `visitorData` 配到登录 Cookie 上。
class YoutubeWebSession {
  const YoutubeWebSession({
    this.apiKey = youtubePublicApiKey,
    this.clientVersion = youtubeWebClientVersion,
    this.visitorData = '',
    this.webClientContext = const {},
    this.loggedIn = false,
    this.sessionIndex,
    this.delegatedSessionId = '',
    this.sts,
    this.encryptedHostFlags = '',
    this.playerJsUrl = '',
  });

  final String apiKey;
  final String clientVersion;
  final String visitorData;
  final Map<String, dynamic> webClientContext;
  final bool loggedIn;
  final int? sessionIndex;
  final String delegatedSessionId;
  final int? sts;
  final String encryptedHostFlags;
  final String playerJsUrl;
}

/// YouTube InnerTube 客户端：统一处理不同客户端配置、Cookie 认证、
/// SAPISIDHASH 请求头、HTTP / 业务错误与公开配置刷新。
class YoutubeClient {
  YoutubeClient({
    required this.transport,
    this.timeout = const Duration(seconds: 15),
    DateTime Function()? now,
    this.apiKey = youtubePublicApiKey,
    this.clientVersion = youtubeWebClientVersion,
  }) : _now = now ?? DateTime.now;

  final MusicFeedTransport transport;
  final Duration timeout;
  final DateTime Function() _now;
  String apiKey;
  String clientVersion;
  String? visitorData;

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    String? cookie,
    bool auth = false,
    YoutubeClientProfile profile = youtubeWebProfile,
    String? visitorData,
    String? referer,
    Map<String, dynamic>? clientContext,
    Map<String, dynamic>? extraContext,
    bool bootstrapLoggedIn = false,
    int sessionIndex = 0,
    String? delegatedSessionId,
    String? clientVersionOverride,
    String? apiKeyOverride,
  }) async {
    final baseVersion = profile.usesWebClientVersion
        ? clientVersion
        : profile.clientVersion;
    final version = clientVersionOverride ?? baseVersion;
    final effectiveVisitor = visitorData ?? this.visitorData;
    final headers = youtubeClientHeaders(
      profile,
      visitorData: effectiveVisitor,
      withOrigin: true,
      clientVersion: version,
    );
    headers['Content-Type'] = 'application/json; charset=UTF-8';
    if (referer != null && referer.trim().isNotEmpty) {
      headers['Referer'] = referer;
    }
    final trimmedCookie = cookie?.trim() ?? '';
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    if (auth) {
      headers.addAll(
        youtubeAuthHeaders(
          cookie: trimmedCookie,
          now: _now(),
          sessionIndex: sessionIndex,
          delegatedSessionId: delegatedSessionId,
        ),
      );
      if (bootstrapLoggedIn) {
        headers['X-Youtube-Bootstrap-Logged-In'] = 'true';
      }
    }
    final context = <String, dynamic>{};
    if (clientContext != null && clientContext.isNotEmpty) {
      final client = Map<String, dynamic>.from(clientContext);
      client['clientName'] = profile.clientName;
      client['clientVersion'] = version;
      client['userAgent'] = profile.userAgent;
      client['hl'] = 'zh-CN';
      client['gl'] = 'US';
      for (final entry in profile.extra.entries) {
        client[entry.key] = entry.value;
      }
      if (effectiveVisitor != null && effectiveVisitor.trim().isNotEmpty) {
        client['visitorData'] = effectiveVisitor.trim();
      }
      context['client'] = client;
    } else {
      context.addAll(
        youtubeClientContext(
          profile,
          visitorData: effectiveVisitor,
          clientVersion: version,
        ),
      );
    }
    if (extraContext != null) {
      for (final entry in extraContext.entries) {
        if (entry.key == 'client') continue;
        context[entry.key] = entry.value;
      }
    }
    final payload = jsonEncode({'context': context, ...body});
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: youtubeApiUrl(path, apiKey: apiKeyOverride ?? apiKey),
        headers: headers,
        body: payload,
        timeout: timeout,
      ),
    );
    return _handleResponse(response);
  }

  /// 请求 YouTube 首页 HTML，刷新公开 API Key / 网页客户端版本 / 访客标识。
  Future<void> refreshConfig() async {
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: youtubeOrigin,
        headers: {
          'Accept': 'text/html,application/xhtml+xml',
          'User-Agent': youtubeUserAgent,
          'Accept-Language': 'zh-CN,zh;q=0.9',
        },
        timeout: timeout,
        maxBodyBytes: youtubeHtmlMaxBytes,
      ),
    );
    if (response.status < 200 || response.status >= 300) return;
    final session = parseYoutubeWebSession(response.body);
    apiKey = session.apiKey;
    clientVersion = session.clientVersion;
    if (session.visitorData.trim().isNotEmpty) {
      visitorData = session.visitorData.trim();
    }
  }

  /// 用登录 Cookie 读取网页会话配置（`visitorData`、完整客户端上下文、
  /// 客户端版本、`STS` 与会话序号）；失败时返回 `null` 由调用方回退。
  Future<YoutubeWebSession?> fetchWebSession({
    String? cookie,
    bool auth = false,
    int sessionIndex = 0,
    String? delegatedSessionId,
  }) async {
    final trimmedCookie = cookie?.trim() ?? '';
    final headers = <String, String>{
      'Accept': 'text/html,application/xhtml+xml',
      'User-Agent': youtubeUserAgent,
      'Accept-Language': 'zh-CN,zh;q=0.9',
    };
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    try {
      final response = await transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: youtubeOrigin,
          headers: headers,
          timeout: timeout,
          maxBodyBytes: youtubeHtmlMaxBytes,
        ),
      );
      if (response.status < 200 || response.status >= 300) return null;
      return parseYoutubeWebSession(
        response.body,
        cookieAuthenticated: auth && trimmedCookie.isNotEmpty,
      );
    } catch (_) {
      return null;
    }
  }

  /// 用当前 Cookie 请求视频 embed 页面，读取该视频专属的 visitorData、
  /// embedded 客户端上下文、`encryptedHostFlags` 与播放器 JS 地址。
  Future<YoutubeWebSession?> fetchEmbedSession(
    String videoId, {
    String? cookie,
    bool auth = false,
  }) async {
    final id = videoId.trim();
    if (id.isEmpty) return null;
    final trimmedCookie = cookie?.trim() ?? '';
    final headers = <String, String>{
      'Accept': 'text/html,application/xhtml+xml',
      'User-Agent': youtubeSafariUserAgent,
      'Accept-Language': 'zh-CN,zh;q=0.9',
      'Referer': 'https://www.reddit.com/',
    };
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    try {
      final response = await transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: Uri.https(youtubeApiHost, '/embed/$id', {
            'html5': '1',
          }).toString(),
          headers: headers,
          timeout: timeout,
          maxBodyBytes: youtubeHtmlMaxBytes,
        ),
      );
      if (response.status < 200 || response.status >= 300) return null;
      final session = parseYoutubeWebSession(
        response.body,
        cookieAuthenticated: auth && trimmedCookie.isNotEmpty,
      );
      if (session.visitorData.trim().isEmpty) return null;
      return session;
    } catch (_) {
      return null;
    }
  }

  /// 用当前 Cookie 请求 `/tv`，读取 TVHTML5 会话上下文、visitorData、
  /// 客户端版本与 TV 播放器 JS 地址。
  Future<YoutubeWebSession?> fetchTvSession({
    String? cookie,
    bool auth = false,
  }) async {
    final trimmedCookie = cookie?.trim() ?? '';
    final headers = <String, String>{
      'Accept': 'text/html,application/xhtml+xml',
      'User-Agent': youtubeTvUserAgent,
      'Accept-Language': 'zh-CN,zh;q=0.9',
    };
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    try {
      final response = await transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: '$youtubeOrigin/tv',
          headers: headers,
          timeout: timeout,
          maxBodyBytes: youtubeHtmlMaxBytes,
        ),
      );
      if (response.status < 200 || response.status >= 300) return null;
      final session = parseYoutubeWebSession(
        response.body,
        cookieAuthenticated: auth && trimmedCookie.isNotEmpty,
      );
      if (session.visitorData.trim().isEmpty) return null;
      return session;
    } catch (_) {
      return null;
    }
  }

  /// 读取播放器 JS 并提取 `signatureTimestamp`；只做正则解析，不执行 JS。
  Future<int?> fetchSignatureTimestamp(
    String jsUrl, {
    required String userAgent,
  }) async {
    final raw = jsUrl.trim();
    if (raw.isEmpty) return null;
    final Uri uri;
    try {
      uri = raw.startsWith('http')
          ? Uri.parse(raw)
          : Uri.parse('$youtubeOrigin$raw');
    } catch (_) {
      return null;
    }
    final host = uri.host.toLowerCase();
    if (uri.scheme != 'https' ||
        (host != 'youtube.com' && !host.endsWith('.youtube.com'))) {
      return null;
    }
    try {
      final response = await transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: uri.toString(),
          headers: {
            'User-Agent': userAgent,
            'Accept': '*/*',
            'Accept-Language': 'zh-CN,zh;q=0.9',
          },
          timeout: Duration(milliseconds: timeout.inMilliseconds * 2),
        ),
      );
      if (response.status < 200 || response.status >= 300) return null;
      return parseYoutubeSignatureTimestamp(response.body);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _handleResponse(MusicFeedHttpResponse response) {
    if (response.status == 401 || response.status == 403) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
    }
    if (response.status == 429) {
      throw const MusicFeedException('RATE_LIMITED', '请求过于频繁，请稍后重试');
    }
    if (response.status == 400) {
      final root = _decodeJsonOrNull(response.body);
      final detail = _errorMessage(root);
      throw MusicFeedException(
        'CONFIG_EXPIRED',
        detail.isNotEmpty ? detail : 'YouTube 接口参数已更新，请稍后重试',
      );
    }
    if (response.status >= 500) {
      throw const MusicFeedException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
    }
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        'YouTube 请求失败（${response.status}）',
      );
    }
    final root = _decodeJsonOrNull(response.body);
    if (root == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'YouTube 返回数据格式不正确');
    }
    final error = youtubeMap(root['error']);
    if (error != null) {
      final code = youtubeInt(error['code']);
      final message = youtubeString(error['message']) ?? '';
      final status = youtubeString(error['status']) ?? '';
      if (code == 401 || code == 403) {
        throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
      }
      if (code == 400 || status == 'INVALID_ARGUMENT') {
        throw MusicFeedException(
          'CONFIG_EXPIRED',
          message.isNotEmpty ? message : 'YouTube 接口参数已更新，请稍后重试',
        );
      }
      throw MusicFeedException(
        'UPSTREAM',
        message.isNotEmpty ? message : 'YouTube 暂时不可用，请稍后重试',
      );
    }
    return root;
  }

  Map<String, dynamic>? _decodeJsonOrNull(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      return decoded.cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  String _errorMessage(Map<String, dynamic>? root) {
    final error = youtubeMap(root?['error']);
    return youtubeString(error?['message']) ?? '';
  }
}

/// 解析首页 HTML 中的 `ytcfg.set({...})`；部分旧样本 / 精简页面没有 ytcfg，
/// 调用方会回退到字段正则。
Map<String, dynamic>? parseYoutubeYtCfg(String html) {
  final matches = RegExp(
    r'ytcfg\.set\s*\(\s*(\{.+?\})\s*\)\s*;',
    dotAll: true,
  ).allMatches(html);
  for (final match in matches) {
    try {
      final decoded = jsonDecode(match.group(1)!);
      if (decoded is! Map) continue;
      final map = decoded.cast<String, dynamic>();
      if (map['INNERTUBE_API_KEY'] != null ||
          map['INNERTUBE_CONTEXT'] != null ||
          map['VISITOR_DATA'] != null) {
        return map;
      }
    } catch (_) {
      // 单个 ytcfg 解析失败时继续尝试下一个
    }
  }
  return null;
}

YoutubeWebSession parseYoutubeWebSession(
  String html, {
  bool cookieAuthenticated = false,
}) {
  final cfg = parseYoutubeYtCfg(html);
  if (cfg != null) {
    final context = youtubeMap(cfg['INNERTUBE_CONTEXT']);
    final client = youtubeMap(context?['client']);
    final visitor = _normalizeVisitorData(
      youtubeString(cfg['VISITOR_DATA']) ??
          youtubeString(client?['visitorData']),
    );
    return YoutubeWebSession(
      apiKey: youtubeString(cfg['INNERTUBE_API_KEY']) ?? youtubePublicApiKey,
      clientVersion:
          youtubeString(cfg['INNERTUBE_CLIENT_VERSION']) ??
          youtubeWebClientVersion,
      visitorData: visitor,
      webClientContext: client == null
          ? const {}
          : Map.unmodifiable(Map<String, dynamic>.from(client)),
      loggedIn: cfg['LOGGED_IN'] == true || cookieAuthenticated,
      sessionIndex: youtubeInt(cfg['SESSION_INDEX']),
      delegatedSessionId: youtubeString(cfg['DELEGATED_SESSION_ID']) ?? '',
      sts: youtubeInt(cfg['STS']),
      encryptedHostFlags: _extractEncryptedHostFlags(cfg),
      playerJsUrl: normalizeYoutubePlayerUrl(_extractPlayerJsUrl(cfg)),
    );
  }
  final key = RegExp(r'"INNERTUBE_API_KEY":"([^"]+)"')
      .firstMatch(html)
      ?.group(1);
  final version = RegExp(r'"INNERTUBE_CLIENT_VERSION":"([^"]+)"')
      .firstMatch(html)
      ?.group(1);
  final visitor = RegExp(r'"VISITOR_DATA":"([^"]+)"')
      .firstMatch(html)
      ?.group(1);
  final sts = RegExp(r'"STS":(\d+)').firstMatch(html)?.group(1);
  return YoutubeWebSession(
    apiKey: key?.trim().isNotEmpty == true ? key!.trim() : youtubePublicApiKey,
    clientVersion: version?.trim().isNotEmpty == true
        ? version!.trim()
        : youtubeWebClientVersion,
    visitorData: visitor?.trim() ?? '',
    loggedIn: cookieAuthenticated,
    sts: sts == null ? null : int.tryParse(sts),
  );
}

String _normalizeVisitorData(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty || !value.contains('%')) return value;
  try {
    return Uri.decodeComponent(value);
  } catch (_) {
    return value;
  }
}

String _extractPlayerJsUrl(Map<String, dynamic> cfg) {
  final configs = youtubeMap(cfg['WEB_PLAYER_CONTEXT_CONFIGS']);
  if (configs != null) {
    const preferred = [
      'WEB_PLAYER_CONTEXT_CONFIG_ID_EMBEDDED_PLAYER',
      'WEB_PLAYER_CONTEXT_CONFIG_ID_LIVING_ROOM_WATCH',
      'WEB_PLAYER_CONTEXT_CONFIG_ID_KEVLAR_WATCH',
    ];
    for (final id in preferred) {
      final map = youtubeMap(configs[id]);
      final url = youtubeString(map?['jsUrl']);
      if (url != null) return url;
    }
    for (final value in configs.values) {
      final map = youtubeMap(value);
      final url = youtubeString(map?['jsUrl']);
      if (url != null) return url;
    }
  }
  return youtubeString(cfg['PLAYER_JS_URL']) ?? '';
}

String _extractEncryptedHostFlags(Map<String, dynamic> cfg) {
  final configs = youtubeMap(cfg['WEB_PLAYER_CONTEXT_CONFIGS']);
  if (configs == null) return '';
  final embedded = youtubeMap(
    configs['WEB_PLAYER_CONTEXT_CONFIG_ID_EMBEDDED_PLAYER'],
  );
  return youtubeString(embedded?['encryptedHostFlags']) ?? '';
}

/// 从 YouTube 播放器 JS 中提取 `signatureTimestamp`；只做正则提取，不执行 JS。
int? parseYoutubeSignatureTimestamp(String js) {
  final match = RegExp(
    r'''(?:signatureTimestamp|sts)\s*["']?\s*:\s*["']?(\d{5,8})''',
  ).firstMatch(js);
  if (match == null) return null;
  return int.tryParse(match.group(1) ?? '');
}

Map<String, dynamic> youtubeClientContext(
  YoutubeClientProfile profile, {
  String? visitorData,
  String? clientVersion,
}) => {
  'client': {
    'clientName': profile.clientName,
    'clientVersion': clientVersion ?? profile.clientVersion,
    'hl': 'zh-CN',
    'gl': 'US',
    'userAgent': profile.userAgent,
    ...profile.extra,
    if (visitorData != null && visitorData.trim().isNotEmpty)
      'visitorData': visitorData.trim(),
  },
};

Map<String, dynamic> youtubeWebContext({
  String? visitorData,
  String? clientVersion,
}) => youtubeClientContext(
  youtubeWebProfile,
  visitorData: visitorData,
  clientVersion: clientVersion,
);

Map<String, dynamic> youtubeVrContext({String? visitorData}) =>
    youtubeClientContext(youtubeAndroidVrProfile, visitorData: visitorData);

/// 生成 YouTube 网页账号接口使用的 `SAPISIDHASH` 认证头。
Map<String, String> youtubeAuthHeaders({
  required String cookie,
  required DateTime now,
  int sessionIndex = 0,
  String? delegatedSessionId,
}) {
  final sapisid =
      _cookieValue(cookie, 'SAPISID') ??
      _cookieValue(cookie, '__Secure-3PAPISID') ??
      _cookieValue(cookie, '__Secure-1PAPISID') ??
      '';
  if (sapisid.isEmpty) return const {};
  final timestamp = (now.millisecondsSinceEpoch ~/ 1000).toString();
  String buildHash(String token) =>
      sha1.convert(utf8.encode('$timestamp $token $youtubeOrigin')).toString();
  final authParts = <String>['SAPISIDHASH ${timestamp}_${buildHash(sapisid)}'];
  final sapisid1p = _cookieValue(cookie, '__Secure-1PAPISID');
  if (sapisid1p != null) {
    authParts.add('SAPISID1PHASH ${timestamp}_${buildHash(sapisid1p)}');
  }
  final sapisid3p = _cookieValue(cookie, '__Secure-3PAPISID');
  if (sapisid3p != null) {
    authParts.add('SAPISID3PHASH ${timestamp}_${buildHash(sapisid3p)}');
  }
  final delegated = delegatedSessionId?.trim() ?? '';
  return {
    'Authorization': authParts.join(' '),
    'X-Origin': youtubeOrigin,
    'X-Goog-AuthUser': '$sessionIndex',
    if (delegated.isNotEmpty) 'X-Goog-PageId': delegated,
  };
}

String? _cookieValue(String cookieHeader, String name) {
  for (final part in cookieHeader.split(';')) {
    final pair = part.trim();
    final index = pair.indexOf('=');
    if (index <= 0) continue;
    if (pair.substring(0, index).trim() != name) continue;
    final value = pair.substring(index + 1).trim();
    return value.isEmpty ? null : value;
  }
  return null;
}

Map<String, dynamic>? youtubeMap(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? youtubeList(Object? raw) => raw is List ? raw : null;

String? youtubeString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

int? youtubeInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

String? youtubeIdString(Object? raw) {
  if (raw is String) {
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }
  if (raw is num) return raw.toInt().toString();
  return null;
}
