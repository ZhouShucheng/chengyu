import '../models.dart';
import 'api.dart';
import 'direct.dart';
import 'share.dart';
import 'url.dart';

Future<ResolvedMedia> resolveWeibo(
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final extracted = extractUrl(input);
  if (extracted == null) {
    throw const ParseAppError('INVALID_URL', '没有找到微博链接', 400);
  }

  var target = Uri.parse(extracted);
  if (isShortLink(target)) {
    target = await expandShortLink(target, signal, host);
  }
  final link = parseWeiboLink(target);
  if (link == null) {
    throw const ParseAppError('INVALID_URL', '链接不是微博视频或图文页面', 400);
  }

  final ResolvedMedia resolved;
  if (link.kind == WeiboLinkKind.video) {
    final info = await fetchWeiboVideoInfo(link.oid!, signal, host);
    resolved = resolveWeiboVideoInfo(
      info,
      fallbackId: link.fallbackId,
      maxHeight: options.maxHeight,
    );
  } else {
    final data = await fetchWeiboStatus(link.id!, signal, host);
    resolved = resolveWeiboStatus(
      data,
      fallbackId: link.fallbackId,
      maxHeight: options.maxHeight,
    );
  }

  if (options.direct || options.plan) {
    await enrichWeiboDirect(resolved, signal, host);
    if (options.direct) {
      for (final item in resolved.items) {
        if (item.kind == MediaKind.audio && item.extractFromBase != null) {
          item.direct = DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG');
        } else if (item.kind == MediaKind.video ||
            item.kind == MediaKind.image) {
          item.direct ??= DirectInfo(openUrl: item.source);
          if (item.direct!.fetchUrl == null) {
            item.direct!.reason = 'REFERER_REQUIRED';
          }
        }
      }
    }
  }

  return resolved;
}
