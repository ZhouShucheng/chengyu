import 'dart:convert';

import '../models.dart';
import '../shared/json_utils.dart';
import 'direct.dart';
import 'share.dart';
import 'url.dart';

Map<String, String> _pageHeaders(MediaHost host) => {
  'user-agent': host.userAgent,
  'accept': 'text/html,application/xhtml+xml',
  'accept-language': 'zh-CN,zh;q=0.9',
};

String _fallbackIdOf(Uri url) {
  final query = url.queryParameters;
  final nid = query['nid'];
  if (nid != null && nid.isNotEmpty) return nid;
  final context = query['context'];
  if (context != null && context.isNotEmpty) {
    try {
      final parsed = jsonDecode(context);
      final map = asMap(parsed);
      final value = map?['nid'];
      if (value is String && value.isNotEmpty) return value;
    } catch (_) {
      // 忽略非法 context
    }
  }
  final articleId = query['id'];
  if (url.host == 'baijiahao.baidu.com' &&
      articleId != null &&
      articleId.isNotEmpty) {
    return 'news_$articleId';
  }
  return 'baidu';
}

Future<ResolvedMedia> resolveBaidu(
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final extracted = extractUrl(input);
  if (extracted == null) {
    throw const ParseAppError('INVALID_URL', '没有找到百度链接', 400);
  }

  var target = Uri.parse(extracted);
  if (isShortLink(target)) {
    target = await expandShortLink(target, signal, host);
  }
  if (!isBaiduHost(target.host)) {
    throw const ParseAppError('INVALID_URL', '链接不是百度分享页面', 400);
  }

  HostResponse response;
  try {
    response = await host.request(
      target.toString(),
      init: HostRequest(headers: _pageHeaders(host), signal: signal),
    );
  } catch (_) {
    if (signal.aborted) rethrow;
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }
  if (!response.ok) {
    response.discard();
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }
  final html = response.text();
  final data = readBaiduData(html);
  if (data == null) {
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }

  final resolved = toResolvedMedia(
    data,
    fallbackId: _fallbackIdOf(target),
    maxHeight: options.maxHeight,
    direct: options.direct,
  );

  if (options.direct || options.plan) {
    await enrichBaiduDirect(resolved, signal, host);
    if (options.direct) {
      for (final item in resolved.items) {
        if (item.kind == MediaKind.audio &&
            item.extractFromBase != null &&
            item.direct == null) {
          item.direct = DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG');
        }
      }
    }
  }

  return resolved;
}
