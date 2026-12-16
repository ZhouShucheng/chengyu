import '../models.dart';

const Set<String> weiboHosts = {
  'weibo.com',
  'www.weibo.com',
  'm.weibo.cn',
  'video.weibo.com',
  'h5.video.weibo.com',
  't.cn',
};

final RegExp _schemeRe = RegExp(
  r'''https?://[^\s"'<>，。！？；：、（）()【】《》￥]+''',
  caseSensitive: false,
);
final RegExp _trailingRe = RegExp(r'[),.;!?，。！？；：、」』】》）]+$');
final RegExp _oidRe = RegExp(r'^\d+:\d+$');
final RegExp _statusIdRe = RegExp(r'^[0-9A-Za-z]{5,32}$');

enum WeiboLinkKind { video, status }

class WeiboLink {
  const WeiboLink.video(this.oid, this.fallbackId)
    : kind = WeiboLinkKind.video,
      id = null;

  const WeiboLink.status(this.id, this.fallbackId)
    : kind = WeiboLinkKind.status,
      oid = null;

  final WeiboLinkKind kind;
  final String? oid;
  final String? id;
  final String fallbackId;
}

bool isWeiboHost(String hostname) =>
    weiboHosts.contains(hostname.toLowerCase());

bool isWeiboMediaHost(String hostname) {
  final host = hostname.toLowerCase();
  const imageSuffix = '.sinaimg.cn';
  if (host.endsWith(imageSuffix) && host.length > imageSuffix.length) {
    return true;
  }
  const videoSuffix = '.weibocdn.com';
  if (host.endsWith(videoSuffix) && host.length > videoSuffix.length) {
    return true;
  }
  return false;
}

bool isShortLink(Uri url) => url.host.toLowerCase() == 't.cn';

Uri? parseAbsoluteUrl(String value) {
  try {
    final parsed = Uri.parse(value);
    if (!parsed.hasScheme || parsed.host.isEmpty) return null;
    return parsed;
  } catch (_) {
    return null;
  }
}

String? extractUrl(String? text) {
  final source = text ?? '';
  for (final match in _schemeRe.allMatches(source)) {
    final candidate = match.group(0)!.replaceFirst(_trailingRe, '');
    final parsed = parseAbsoluteUrl(candidate);
    if (parsed != null && isWeiboHost(parsed.host)) {
      return parsed.toString();
    }
  }
  return null;
}

Uri _normalizedLink(Uri url) {
  if (url.scheme == 'http' && isWeiboHost(url.host)) {
    return url.replace(scheme: 'https');
  }
  return url;
}

String? _headerIgnoreCase(HostResponse response, String name) {
  final direct = response.header(name);
  if (direct != null) return direct;
  final lower = name.toLowerCase();
  for (final entry in response.headers.entries) {
    if (entry.key.toLowerCase() == lower) return entry.value;
  }
  return null;
}

Future<Uri> expandShortLink(
  Uri url,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  var current = _normalizedLink(url);

  for (var hop = 0; hop < 6; hop += 1) {
    if (!isWeiboHost(current.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳到了非微博域名');
    }
    if (!isShortLink(current)) return _normalizedLink(current);

    HostResponse response;
    try {
      response = await host.request(
        current.toString(),
        init: HostRequest(
          redirectManual: true,
          headers: {
            'user-agent': host.userAgent,
            'accept': 'text/html,application/xhtml+xml',
            'accept-language': 'zh-CN,zh;q=0.9',
          },
          signal: signal,
        ),
      );
    } catch (_) {
      if (signal.aborted) rethrow;
      throw const ParseAppError('SHORTLINK_FAILED', '短链展开失败，请稍后重试');
    }
    final location = _headerIgnoreCase(response, 'location');
    response.discard();
    if (location == null || location.isEmpty) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链展开失败，请稍后重试');
    }

    Uri next;
    try {
      next = current.resolve(location);
    } catch (_) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转地址不合法');
    }
    if (!isWeiboHost(next.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳到了非微博域名');
    }
    current = _normalizedLink(next);
  }

  throw const ParseAppError('SHORTLINK_FAILED', '短链跳转次数过多');
}

String _safeDecode(String value) {
  try {
    return Uri.decodeComponent(value);
  } catch (_) {
    return value;
  }
}

String? _oidOf(String? value) {
  if (value == null) return null;
  final cleaned = _safeDecode(value.trim());
  return _oidRe.hasMatch(cleaned) ? cleaned : null;
}

String? _statusIdOf(String? value) {
  if (value == null) return null;
  final cleaned = _safeDecode(value.trim());
  return _statusIdRe.hasMatch(cleaned) ? cleaned : null;
}

WeiboLink _videoLink(String oid) {
  final parts = oid.split(':');
  final fallback = parts.length > 1 && parts[1].isNotEmpty
      ? parts[1]
      : oid.replaceAll(':', '_');
  return WeiboLink.video(oid, fallback);
}

WeiboLink _statusLink(String id) => WeiboLink.status(id, id);

WeiboLink? parseWeiboLink(Uri url) {
  final host = url.host.toLowerCase();
  final segments = url.pathSegments.where((part) => part.isNotEmpty).toList();
  final query = url.queryParameters;

  if (host == 'video.weibo.com') {
    final oid =
        _oidOf(query['fid']) ??
        (segments.isNotEmpty && segments[0] == 'show' && segments.length > 1
            ? _oidOf(segments[1])
            : null);
    return oid == null ? null : _videoLink(oid);
  }

  if (host == 'h5.video.weibo.com') {
    String? oid;
    if (segments.isNotEmpty && segments[0] == 'show' && segments.length > 1) {
      oid = _oidOf(segments[1]);
    } else if (segments.length > 2 &&
        segments[0] == 'tv' &&
        segments[1] == 'show') {
      oid = _oidOf(segments[2]);
    }
    oid ??= _oidOf(query['fid']) ?? _oidOf(query['object_id']);
    return oid == null ? null : _videoLink(oid);
  }

  if (host == 'weibo.com' || host == 'www.weibo.com') {
    if (segments.length > 2 && segments[0] == 'tv' && segments[1] == 'show') {
      final oid = _oidOf(segments[2]);
      if (oid != null) return _videoLink(oid);
    }
    if (segments.isNotEmpty && segments[0] == 'detail' && segments.length > 1) {
      final id = _statusIdOf(segments[1]);
      if (id != null) return _statusLink(id);
    }
    if (segments.isNotEmpty && segments[0] == 'status' && segments.length > 1) {
      final id = _statusIdOf(segments[1]);
      if (id != null) return _statusLink(id);
    }
    final layerId = query['layerid'] ?? query['mid'];
    if ((segments.length <= 1 || segments[0] == 'u') && layerId != null) {
      final id = _statusIdOf(layerId);
      if (id != null) return _statusLink(id);
    }
    if (segments.length >= 2 && RegExp(r'^\d+$').hasMatch(segments[0])) {
      final id = _statusIdOf(segments[1]);
      if (id != null) return _statusLink(id);
    }
    return null;
  }

  if (host == 'm.weibo.cn') {
    if (segments.isNotEmpty &&
        (segments[0] == 'status' || segments[0] == 'detail') &&
        segments.length > 1) {
      final id = _statusIdOf(segments[1]);
      if (id != null) return _statusLink(id);
    }
    if (segments.length > 1 &&
        segments[0] == 'statuses' &&
        segments[1] == 'show') {
      final id = _statusIdOf(query['id']);
      if (id != null) return _statusLink(id);
    }
    if (segments.length > 2 &&
        segments[0] == 's' &&
        segments[1] == 'video' &&
        segments[2] == 'index') {
      final oid = _oidOf(query['object_id']) ?? _oidOf(query['fid']);
      if (oid != null) return _videoLink(oid);
    }
    return null;
  }

  return null;
}

/// 校验媒体地址并补全协议；保留原始查询串和签名，不重新编码。
String? toWeiboMediaUrl(String? input) {
  if (input == null) return null;
  var raw = input.trim();
  if (raw.isEmpty) return null;
  if (raw.startsWith('//')) {
    raw = 'https:$raw';
  } else if (RegExp(r'^http://', caseSensitive: false).hasMatch(raw)) {
    raw = raw.replaceFirst(
      RegExp(r'^http://', caseSensitive: false),
      'https://',
    );
  }
  final parsed = parseAbsoluteUrl(raw);
  if (parsed == null || !isWeiboMediaHost(parsed.host)) return null;
  return raw;
}

String safeBaseName(String? input, String fallback) {
  final cleaned = (input ?? '')
      .replaceAll(RegExp(r'''[\\/:*?"<>|\r\n\t]+'''), ' ')
      .replaceAll(RegExp(r'#+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return fallback;
  return cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
}
