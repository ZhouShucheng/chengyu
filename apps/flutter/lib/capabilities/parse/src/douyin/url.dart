import '../models.dart';

const Set<String> douyinHosts = {
  'douyin.com',
  'www.douyin.com',
  'm.douyin.com',
  'v.douyin.com',
  'iesdouyin.com',
  'www.iesdouyin.com',
  'so.douyin.com',
};

final RegExp _schemeRe = RegExp(
  r'''https?://[^\s"'<>，。！？；：、（）()【】《》]+''',
  caseSensitive: false,
);

final RegExp _bareRe = RegExp(
  r'''(^|[^a-z0-9.-])((?:[a-z0-9-]+\.)*(?:douyin\.com|iesdouyin\.com)(?::\d+)?\/[^\s"'<>，。！？；：、（）()【】《》]*)''',
  caseSensitive: false,
);

final RegExp _trailingRe = RegExp(r'[),.;!?，。！？；：、」』】》）]+$');

typedef AwemeKind = String;

class AwemeTarget {
  const AwemeTarget({required this.kind, required this.id});

  final AwemeKind kind;
  final String id;
}

bool isDouyinHost(String hostname) {
  return douyinHosts.contains(hostname.toLowerCase());
}

const List<String> _mediaSuffixes = [
  '.douyinpic.com',
  '.douyinstatic.com',
  '.douyinvod.com',
  '.amemv.com',
  '.snssdk.com',
  '.ixigua.com',
  '.bytecdn.cn',
  '.bdcgslb.com',
  '.zjcdn.com',
];

bool isDouyinMediaHost(String hostname) {
  final host = hostname.toLowerCase();
  return _mediaSuffixes.any(
    (suffix) => host.endsWith(suffix) && host.length > suffix.length,
  );
}

String? extractUrl(String text) {
  final source = text;

  for (final match in _schemeRe.allMatches(source)) {
    final candidate = match.group(0)!.replaceFirst(_trailingRe, '');
    try {
      final parsed = Uri.parse(candidate);
      if (isDouyinHost(parsed.host)) return parsed.toString();
    } catch (_) {
      // 不是合法 URL，继续尝试下一个候选
    }
  }

  final bare = _bareRe.firstMatch(source);
  if (bare != null && bare.group(2) != null) {
    try {
      final parsed = Uri.parse(
        'https://${bare.group(2)!.replaceFirst(_trailingRe, '')}',
      );
      if (isDouyinHost(parsed.host)) return parsed.toString();
    } catch (_) {
      return null;
    }
  }

  return null;
}

const Map<String, AwemeKind> _kindSegments = {
  'video': 'video',
  'shipin': 'video',
  'lvdetail': 'video',
  'vsdetail': 'video',
  'note': 'note',
  'slides': 'slides',
};

final RegExp _awemeIdRe = RegExp(r'^\d{6,}$');

AwemeTarget? parseAwemeTarget(Uri url) {
  final segments = url.path
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .map(Uri.decodeComponent)
      .toList();
  for (var index = 0; index < segments.length - 1; index += 1) {
    final kind = _kindSegments[segments[index].toLowerCase()];
    final id = segments[index + 1];
    if (kind != null && _awemeIdRe.hasMatch(id)) {
      return AwemeTarget(kind: kind, id: id);
    }
  }

  for (final key in const ['aweme_id', 'modal_id', 'vid']) {
    final values = url.queryParametersAll[key];
    final value = values != null && values.isNotEmpty ? values.first : '';
    if (_awemeIdRe.hasMatch(value)) {
      return AwemeTarget(kind: 'unknown', id: value);
    }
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
    if (current.host.toLowerCase() != 'v.douyin.com') return current;

    final response = await host.request(
      current.toString(),
      init: HostRequest(
        redirectManual: true,
        headers: {'user-agent': host.userAgent, 'accept': 'text/html,*/*'},
        signal: signal,
      ),
    );
    response.discard();

    final location = response.header('location');
    if (location == null || location.isEmpty) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链没有返回跳转地址');
    }

    Uri next;
    try {
      next = current.resolve(location);
    } catch (_) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转地址不合法');
    }
    if (!isDouyinHost(next.host)) {
      throw const ParseAppError('SHORTLINK_FAILED', '短链跳转到了非抖音域名');
    }
    current = next;
  }
  throw const ParseAppError('SHORTLINK_FAILED', '短链跳转次数过多');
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
