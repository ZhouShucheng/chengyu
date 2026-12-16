import '../models.dart';

const Set<String> _shareHosts = {'b23.tv', 'bili2233.cn'};
final RegExp _shareUrlPattern = RegExp(
  r'https?://(?:[a-z0-9-]+\.)*(?:b23\.tv|bili2233\.cn|bilibili\.com)/',
  caseSensitive: false,
);
const Set<String> _webHosts = {
  'bilibili.com',
  'www.bilibili.com',
  'm.bilibili.com',
  't.bilibili.com',
  'space.bilibili.com',
};

// B 站官方 playurl 会在这几类 CDN 之间轮换，且 .bilivideo.com 可能 302 到 .v.smtcdns.com
const List<String> _videoSuffixes = [
  '.bilivideo.com',
  '.bilivideo.cn',
  '.akamaized.net',
  '.v.smtcdns.com',
  '.edge.mountaintoys.cn',
];
const List<String> _imageSuffixes = ['.hdslb.com'];

class BilibiliTarget {
  const BilibiliTarget({
    this.kind = 'video',
    this.bvid,
    this.aid,
    this.page = 1,
    this.id,
  });

  const BilibiliTarget.video({this.bvid, this.aid, this.page = 1})
    : kind = 'video',
      id = null;

  const BilibiliTarget.dynamic(this.id)
    : kind = 'dynamic',
      bvid = null,
      aid = null,
      page = 1;

  final String kind;
  final String? bvid;
  final int? aid;
  final int page;
  final String? id;

  @override
  bool operator ==(Object other) =>
      other is BilibiliTarget &&
      other.kind == kind &&
      other.bvid == bvid &&
      other.aid == aid &&
      other.page == page &&
      other.id == id;

  @override
  int get hashCode => Object.hash(kind, bvid, aid, page, id);
}

bool isShareHost(String hostname) {
  return _shareHosts.contains(hostname.toLowerCase());
}

bool isBilibiliHost(String hostname) {
  final host = hostname.toLowerCase();
  return _shareHosts.contains(host) ||
      _webHosts.contains(host) ||
      host.endsWith('.bilibili.com');
}

bool isBilibiliVideoHost(String hostname) {
  final host = hostname.toLowerCase();
  return _videoSuffixes.any(
    (suffix) => host.endsWith(suffix) && host.length > suffix.length,
  );
}

bool isBilibiliImageHost(String hostname) {
  final host = hostname.toLowerCase();
  return _imageSuffixes.any(
    (suffix) => host.endsWith(suffix) && host.length > suffix.length,
  );
}

bool matchBilibiliInput(String input) {
  return _shareUrlPattern.hasMatch(input);
}

String? extractUrl(String text) {
  final matches = RegExp(
    r'''https?://[^\s"'<>]+''',
    caseSensitive: false,
  ).allMatches(text);
  for (final match in matches) {
    final value = match.group(0)!;
    Uri parsed;
    try {
      parsed = Uri.parse(value);
    } catch (_) {
      continue;
    }
    if (!parsed.hasScheme || parsed.host.isEmpty) continue;
    if (isBilibiliHost(parsed.host)) return parsed.toString();
  }
  return null;
}

Future<Uri> expandShortLink(
  Uri url,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  var current = url;
  for (var hop = 0; hop < 5; hop += 1) {
    if (!isBilibiliHost(current.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳到了非 B 站域名', 502);
    }
    if (!isShareHost(current.host)) return current;

    HostResponse response;
    try {
      response = await host.request(
        current.toString(),
        init: HostRequest(
          method: 'GET',
          redirectManual: true,
          headers: {
            'user-agent': host.userAgent,
            'accept': 'text/html,application/xhtml+xml',
            'referer': 'https://www.bilibili.com/',
          },
          signal: signal,
        ),
      );
    } catch (_) {
      if (signal.aborted) rethrow;
      throw const ParseAppError('SHORTLINK_FAILED', '短链展开失败', 502);
    }

    final location = response.header('location');
    response.discard();
    if (location == null || location.isEmpty) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链没有跳转地址', 502);
    }

    Uri next;
    try {
      next = current.resolve(location);
    } catch (_) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转地址不合法', 502);
    }
    if (!isBilibiliHost(next.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳到了非 B 站域名', 502);
    }
    current = next;
  }

  throw const ParseAppError('SHORTLINK_FAILED', '短链跳转次数过多', 502);
}

int _pageFromQuery(Uri url) {
  final raw = url.queryParameters['p'] ?? '1';
  final page = double.tryParse(raw.trim());
  if (page == null || !page.isFinite) return 1;
  if (page != page.truncateToDouble()) return 1;
  if (page <= 0) return 1;
  return page.toInt();
}

BilibiliTarget? parseTarget(Uri url) {
  final host = url.host.toLowerCase();

  if (host == 't.bilibili.com') {
    final match = RegExp(r'^/(\d{5,})').firstMatch(url.path);
    return match != null ? BilibiliTarget.dynamic(match.group(1)!) : null;
  }

  if (!host.endsWith('bilibili.com')) return null;

  final opus = RegExp(r'^/opus/(\d{5,})').firstMatch(url.path);
  if (opus != null) return BilibiliTarget.dynamic(opus.group(1)!);

  final bv = RegExp(
    r'^/video/(BV[0-9A-Za-z]+)',
    caseSensitive: false,
  ).firstMatch(url.path);
  if (bv != null) {
    return BilibiliTarget.video(bvid: bv.group(1), page: _pageFromQuery(url));
  }

  final av = RegExp(
    r'^/video/av(\d+)',
    caseSensitive: false,
  ).firstMatch(url.path);
  if (av != null) {
    return BilibiliTarget.video(
      aid: int.tryParse(av.group(1)!) ?? 0,
      page: _pageFromQuery(url),
    );
  }

  return null;
}

String safeBaseName(String? input, String fallback) {
  final cleaned = (input ?? '')
      .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), ' ')
      .replaceAll(RegExp(r'#+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final sliced = cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
  return sliced.isNotEmpty ? sliced : fallback;
}

String normalizeMediaUrl(String url) {
  return url.replaceFirst(
    RegExp(r'^http://', caseSensitive: false),
    'https://',
  );
}
