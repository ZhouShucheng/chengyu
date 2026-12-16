import '../models.dart';
import '../shared/audio.dart';
import '../shared/cover.dart';
import '../shared/json_utils.dart';
import 'direct.dart';
import 'live.dart';
import 'session.dart';
import 'share.dart';
import 'url.dart';

const String _shareBase = 'https://m.douyin.com/share';

Future<String> _fetchShareHtml(
  String kind,
  String id,
  String ttwid,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final response = await host.request(
    '$_shareBase/$kind/$id',
    init: HostRequest(
      headers: {
        'user-agent': host.userAgent,
        'cookie': 'ttwid=$ttwid',
        'referer': 'https://www.douyin.com/',
        'accept': 'text/html,application/xhtml+xml',
      },
      signal: signal,
    ),
  );

  if (response.status == 404) return '';
  if (!response.ok) {
    response.discard();
    throw ParseAppError('RESOLVE_FAILED', '分享页返回 ${response.status}');
  }
  return response.text();
}

Future<DouyinItem?> _tryKinds(
  List<String> kinds,
  String id,
  String ttwid,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  for (final kind in kinds) {
    final html = await _fetchShareHtml(kind, id, ttwid, signal, host);
    final item = readShareItem(html, kind);
    if (item != null) return item;
  }
  return null;
}

Future<ResolvedMedia> _withLive(
  DouyinItem item,
  String id,
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final resolved = toResolvedMedia(item, id, options.maxHeight);

  if (!options.direct) {
    final live = await getDouyinLive(item, id, input, signal, host);
    if (live.detected) {
      final info = LiveInfo(
        detected: true,
        motionAvailable: live.videos.isNotEmpty,
        provider: live.videos.isNotEmpty ? (live.provider ?? 'local') : null,
        reason: live.reason,
      );
      resolved.live = info;

      if (live.videos.isNotEmpty && resolved.items.isNotEmpty) {
        final motionMs = appendLiveMedia(
          resolved.items,
          live.videos,
          'douyin_$id',
        );
        if (motionMs > 0) resolved.durationMs = motionMs;
        resolved.kind = 'live';
      }
    }
  }

  final video = asMap(item['video']);
  final origin = options.direct || options.plan
      ? null
      : await getDouyinOriginCover(
          id,
          asIntOrNull(video?['width']),
          asIntOrNull(video?['height']),
          signal,
          host,
        );
  final coverBase = '${safeBaseName(resolved.title, 'douyin_$id')}_封面';
  resolved.coverCandidates = buildCoverCandidates(
    resolved,
    coverBase,
    isDouyinMediaHost,
    options: CoverCandidateOptions(
      origins: origin != null ? [origin.url] : [],
      thumb: resolved.cover,
    ),
  );

  if (options.direct || options.plan) {
    await enrichDouyinDirect(resolved, options.maxHeight, signal, host);
  }

  return resolved;
}

Future<ResolvedMedia> resolveDouyin(
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final extracted = extractUrl(input);
  if (extracted == null) {
    throw const ParseAppError('INVALID_URL', '没有找到抖音链接', 400);
  }

  final expanded = await expandShortLink(Uri.parse(extracted), signal, host);
  final target = parseAwemeTarget(expanded);
  if (target == null) {
    throw const ParseAppError('INVALID_URL', '链接里没有作品 ID', 400);
  }

  final kinds = <String>{
    target.kind == 'unknown' ? 'video' : target.kind,
    'video',
    'note',
    'slides',
  }.toList();

  final ttwid = await getTtwid(signal, host);
  final item = await _tryKinds(kinds, target.id, ttwid, signal, host);
  if (item != null) {
    return _withLive(item, target.id, input, signal, options, host);
  }

  final refreshed = await refreshTtwid(signal, host);
  final retried = await _tryKinds(kinds, target.id, refreshed, signal, host);
  if (retried != null) {
    return _withLive(retried, target.id, input, signal, options, host);
  }

  throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
}
