import '../models.dart';

const Set<String> kuaishouHosts = {
  'kuaishou.com',
  'www.kuaishou.com',
  'v.kuaishou.com',
  'video.kuaishou.com',
  'm.kuaishou.com',
  'gifshow.com',
  'www.gifshow.com',
  'm.gifshow.com',
  'chenzhongtech.com',
  'www.chenzhongtech.com',
  'm.chenzhongtech.com',
  'v.m.chenzhongtech.com',
};

final RegExp _schemeRe = RegExp(
  r'''https?://[^\s"'<>，。！？；：、（）()【】《》]+''',
  caseSensitive: false,
);
final RegExp _bareRe = RegExp(
  r'''(^|[^a-z0-9.-])((?:[a-z0-9-]+\.)*(?:kuaishou\.com|gifshow\.com|chenzhongtech\.com)(?::\d+)?/[^\s"'<>，。！？；：、（）()【】《》]*)''',
  caseSensitive: false,
);
final RegExp _trailingRe = RegExp(r'[),.;!?，。！？；：、」』】》）]+$');
final RegExp _photoIdRe = RegExp(
  r'^(?:3x[a-z0-9]{6,}|\d{10,})$',
  caseSensitive: false,
);

// 本机网络对部分 *.a.yximgs.com 节点会直接重置连接，下载时按这个顺序换节点。
// 路径在快手 CDN 之间是同一份对象，换 host 不影响内容。
const List<String> _preferredImageHosts = [
  'p6.a.yximgs.com',
  'p17.a.yximgs.com',
  'p24.a.yximgs.com',
  'p3.a.yximgs.com',
];

bool isKuaishouHost(String hostname) {
  return kuaishouHosts.contains(hostname.toLowerCase());
}

bool isKuaishouMediaHost(String hostname) {
  final host = hostname.toLowerCase();
  const yximgs = '.a.yximgs.com';
  const kwimgs = '.a.kwimgs.com';
  const kwaicdn = '.kwaicdn.com';
  return (host.endsWith(yximgs) && host.length > yximgs.length) ||
      (host.endsWith(kwimgs) && host.length > kwimgs.length) ||
      (host.endsWith(kwaicdn) && host.length > kwaicdn.length);
}

/// 解析绝对 URL；无效或缺少 host 的字符串返回 null（对应 JS `new URL`）。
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
    if (parsed != null && isKuaishouHost(parsed.host)) {
      return parsed.toString();
    }
  }

  final bare = _bareRe.firstMatch(source);
  final captured = bare?.group(2);
  if (captured != null && captured.isNotEmpty) {
    final parsed = parseAbsoluteUrl(
      'https://${captured.replaceFirst(_trailingRe, '')}',
    );
    if (parsed != null && isKuaishouHost(parsed.host)) {
      return parsed.toString();
    }
  }

  return null;
}

bool _isPhotoId(String? value) {
  return value != null && _photoIdRe.hasMatch(value);
}

String? parsePhotoId(Uri url) {
  final segments = url.path
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .map(Uri.decodeComponent)
      .toList();

  for (var index = 0; index < segments.length; index += 1) {
    final segment = segments[index].toLowerCase();

    if (segment == 'short-video' || segment == 'long-video') {
      final candidate = index + 1 < segments.length
          ? segments[index + 1]
          : null;
      if (_isPhotoId(candidate)) return candidate;
    }

    if (segment == 'fw' &&
        index + 1 < segments.length &&
        segments[index + 1].toLowerCase() == 'photo') {
      final candidate = index + 2 < segments.length
          ? segments[index + 2]
          : null;
      if (_isPhotoId(candidate)) return candidate;
    }

    if (segment == 'photo') {
      final candidate = segments.last;
      if (candidate != segment && _isPhotoId(candidate)) return candidate;
    }
  }

  for (final key in const ['photoId', 'photo_id']) {
    List<String>? values;
    try {
      values = url.queryParametersAll[key];
    } catch (_) {
      values = null;
    }
    final value = values != null && values.isNotEmpty ? values.first : '';
    if (_isPhotoId(value)) return value;
  }

  return null;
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
    if (parsePhotoId(current) != null) return current;

    HostResponse response;
    try {
      response = await host.request(
        current.toString(),
        init: HostRequest(
          redirectManual: true,
          headers: {'user-agent': host.userAgent, 'accept': '*/*'},
          signal: signal,
        ),
      );
    } catch (_) {
      if (signal.aborted) rethrow;
      throw const ParseAppError('SHORTLINK_FAILED', '短链展开失败，请稍后重试');
    }
    response.discard();

    final location = _headerIgnoreCase(response, 'location');
    if (location == null || location.isEmpty) return current;

    Uri next;
    try {
      next = current.resolve(location);
    } catch (_) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转地址不合法');
    }
    if (!isKuaishouHost(next.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转到了非快手域名');
    }
    current = next;
  }

  throw const ParseAppError('SHORTLINK_FAILED', '短链跳转次数过多');
}

String safeBaseName(String? input, String fallback) {
  final cleaned = (input ?? '')
      .replaceAll(RegExp(r'''[\\/:*?"<>|\r\n\t]+'''), ' ')
      .replaceAll(RegExp(r'#+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return fallback;
  final sliced = cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
  return sliced.isNotEmpty ? sliced : fallback;
}

List<String> imageUrlCandidates(String source) {
  final parsed = parseAbsoluteUrl(source);
  if (parsed == null || !isKuaishouMediaHost(parsed.host)) return [];

  final hostname = parsed.host.toLowerCase();
  if (!hostname.endsWith('.a.yximgs.com')) return [parsed.toString()];

  final hosts = [..._preferredImageHosts];
  if (!hosts.contains(hostname)) hosts.add(hostname);

  return [for (final host in hosts) parsed.replace(host: host).toString()];
}

String? preferredImageUrl(String source) {
  final candidates = imageUrlCandidates(source);
  return candidates.isEmpty ? null : candidates.first;
}
