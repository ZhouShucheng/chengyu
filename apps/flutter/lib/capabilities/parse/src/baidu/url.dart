import '../models.dart';

const Set<String> baiduHosts = {
  'mr.baidu.com',
  'ml.mbd.baidu.com',
  'mbd.baidu.com',
  'm.baidu.com',
  'baijiahao.baidu.com',
};

final RegExp _schemeRe = RegExp(
  r'''https?://[^\s"'<>，。！？；：、（）()【】《》]+''',
  caseSensitive: false,
);
final RegExp _trailingRe = RegExp(r'[),.;!?，。！？；：、」』】》）]+$');
final RegExp _picsHostRe = RegExp(r'^(?:pics\d+|f\d+|gimg\d+)\.baidu\.com$');

bool isBaiduHost(String hostname) =>
    baiduHosts.contains(hostname.toLowerCase());

bool isBaiduMediaHost(String hostname) {
  final host = hostname.toLowerCase();
  const suffix = '.bdstatic.com';
  if (host.endsWith(suffix) && host.length > suffix.length) return true;
  return _picsHostRe.hasMatch(host);
}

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
    if (parsed != null && isBaiduHost(parsed.host)) {
      return parsed.toString();
    }
  }
  return null;
}

bool isShortLink(Uri url) {
  final host = url.host.toLowerCase();
  if (host == 'mr.baidu.com' ||
      host == 'ml.mbd.baidu.com' ||
      host == 'm.baidu.com') {
    return true;
  }
  return (host == 'mbd.baidu.com' || host.endsWith('.mbd.baidu.com')) &&
      url.path.startsWith('/r/');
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
  var current = url;

  for (var hop = 0; hop < 6; hop += 1) {
    if (!isBaiduHost(current.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳到了非百度域名');
    }
    if (!isShortLink(current)) return current;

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
    if (location == null || location.isEmpty) return current;

    Uri next;
    try {
      next = current.resolve(location);
    } catch (_) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转地址不合法');
    }
    if (!isBaiduHost(next.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳到了非百度域名');
    }
    current = next;
  }

  throw const ParseAppError('SHORTLINK_FAILED', '短链跳转次数过多');
}

String normalizeMediaUrl(String url) => url.trim().replaceFirst(
  RegExp(r'^http://', caseSensitive: false),
  'https://',
);

/// 百家号 / 动态的原图地址带百度图片处理参数（水印、缩放等）。
/// 去除 query 拿原始干净图片；只允许百度 CDN。
String? cleanOriginalImageUrl(String? input) {
  if (input == null || input.trim().isEmpty) return null;
  final parsed = parseAbsoluteUrl(normalizeMediaUrl(input));
  if (parsed == null || !isBaiduMediaHost(parsed.host)) return null;
  if (parsed.host.endsWith('.bdstatic.com') && parsed.hasQuery) {
    return Uri(
      scheme: parsed.scheme,
      host: parsed.host,
      path: parsed.path,
    ).toString();
  }
  return parsed.toString();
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
