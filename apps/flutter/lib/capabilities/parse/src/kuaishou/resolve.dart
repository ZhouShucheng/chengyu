import '../models.dart';
import '../shared/audio.dart';
import '../shared/cover.dart';
import 'direct.dart';
import 'live.dart';
import 'share.dart';
import 'url.dart';

const List<String> _shareHosts = ['v.m.chenzhongtech.com', 'm.gifshow.com'];

// 必须用 Accept: */*；带 text/html 时快手会返回 200 但 INIT_STATE 是空对象。
Map<String, String> _pageHeaders(MediaHost host) {
  return {
    'user-agent': host.userAgent,
    'accept': '*/*',
    'accept-language': 'zh-CN,zh;q=0.9',
    'referer': 'https://www.kuaishou.com/',
  };
}

Future<KuaishouPhotoNode?> _fetchPhotoFromHost(
  String hostname,
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final response = await host.request(
    'https://$hostname/fw/photo/${Uri.encodeComponent(id)}',
    init: HostRequest(headers: _pageHeaders(host), signal: signal),
  );

  if (!response.ok) {
    response.discard();
    return null;
  }

  return readPhoto(response.text());
}

Future<KuaishouPhotoNode?> _fetchPhoto(
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  for (final hostname in _shareHosts) {
    try {
      final photo = await _fetchPhotoFromHost(hostname, id, signal, host);
      if (photo != null) return photo;
    } catch (_) {
      if (signal.aborted) rethrow;
    }
  }

  return null;
}

Future<ResolvedMedia> _withLive(
  KuaishouPhotoNode photo,
  String id,
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final resolved = toResolvedMedia(photo, id, options.maxHeight);
  if (!options.direct) {
    final live = await getKuaishouLive(photo, id, input, signal, host);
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
          'kuaishou_$id',
        );
        if (motionMs > 0) resolved.durationMs = motionMs;
        resolved.kind = 'live';
      } else {
        // 动图轨拿不到时，快手通常仍给实况音频，直接按字节下载
        final audio = liveAudioUrl(photo);
        if (audio != null && audio.isNotEmpty && resolved.items.isNotEmpty) {
          resolved.items.add(
            MediaSource(
              index: resolved.items.length,
              kind: MediaKind.audio,
              label: directAudioLabel,
              fileNameBase: 'kuaishou_${id}_音频',
              source: audio,
              audioDirect: true,
            ),
          );
        }
      }
    }
  }

  final origin = options.direct || options.plan
      ? null
      : await getKuaishouOriginCover(id, signal, host);
  final coverBase = '${safeBaseName(resolved.title, 'kuaishou_$id')}_封面';
  final origins = <String>[];
  final cover = resolved.cover;
  if (cover != null && cover.isNotEmpty) origins.add(cover);
  if (origin != null && origin.isNotEmpty) origins.add(origin);
  resolved.coverCandidates = buildCoverCandidates(
    resolved,
    coverBase,
    isKuaishouMediaHost,
    options: CoverCandidateOptions(origins: origins),
  );

  if (options.direct || options.plan) {
    await enrichKuaishouDirect(resolved, signal, host);
  }

  return resolved;
}

Future<ResolvedMedia> resolveKuaishou(
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final extracted = extractUrl(input);
  if (extracted == null) {
    throw const ParseAppError('INVALID_URL', '没有找到快手链接', 400);
  }

  var target = Uri.parse(extracted);
  if (parsePhotoId(target) == null) {
    target = await expandShortLink(target, signal, host);
  }

  final id = parsePhotoId(target);
  if (id == null) {
    throw const ParseAppError('INVALID_URL', '链接里没有快手作品 ID', 400);
  }

  final photo = await _fetchPhoto(id, signal, host);
  if (photo == null) {
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }

  return _withLive(photo, id, input, signal, options, host);
}
