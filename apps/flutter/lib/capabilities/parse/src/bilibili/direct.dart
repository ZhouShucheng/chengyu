import '../models.dart';
import '../shared/probe.dart';
import 'api.dart';
import 'url.dart';

const String bilibiliDirectNotice = 'B 站 1080P 及以上需要完整版软件合流下载';

class BilibiliDirectStream {
  const BilibiliDirectStream({
    required this.url,
    required this.quality,
    required this.probe,
  });

  final String url;
  final int quality;
  final DirectProbe probe;
}

Future<DirectProbe?> _probeSegment(
  ProgressiveResult segment,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  if (segment.segments.isEmpty) return null;
  final primary = segment.segments.first;
  final candidates = <String>[primary.url, ...primary.backups];
  DirectProbe? fallback;
  for (final candidate in candidates) {
    final probe = await probeDirectUrl(
      candidate,
      signal: signal,
      headers: {'user-agent': host.userAgent},
      allowHost: isBilibiliVideoHost,
      host: host,
    );
    if (!probe.ok) continue;
    if (probe.fetchable) return probe.copyWith(finalUrl: candidate);
    fallback ??= probe.copyWith(finalUrl: candidate);
  }
  return fallback;
}

/// html5 播放接口会在多个 CDN 节点间轮换，只有部分节点带 CORS。
/// 重试几次拿一个能 fetch 的地址；拿不到就返回第一个可打开的地址。
Future<BilibiliDirectStream?> resolveBilibiliDirectStream(
  String bvid,
  int cid,
  int? maxHeight,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final qn = (maxHeight != null && maxHeight != 0 && maxHeight <= 480)
      ? 32
      : 64;
  BilibiliDirectStream? navigable;

  for (var attempt = 0; attempt < 4; attempt += 1) {
    ProgressiveResult progressive;
    try {
      progressive = await fetchProgressiveHtml5(bvid, cid, signal, host, qn);
    } catch (_) {
      if (signal.aborted) rethrow;
      continue;
    }
    final probe = await _probeSegment(progressive, signal, host);
    if (probe == null) continue;
    final stream = BilibiliDirectStream(
      url: probe.finalUrl,
      quality: progressive.quality,
      probe: probe,
    );
    if (probe.fetchable) return stream;
    navigable ??= stream;
  }

  return navigable;
}

Future<void> enrichBilibiliDirectImages(
  ResolvedMedia resolved,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final images = resolved.items
      .where((item) => item.kind == MediaKind.image)
      .toList();
  final probes = await mapLimit(
    images,
    4,
    (item, index) => probeDirectUrl(
      item.source,
      signal: signal,
      headers: {'user-agent': host.userAgent},
      allowHost: isBilibiliImageHost,
      host: host,
    ),
  );
  for (var index = 0; index < images.length; index += 1) {
    final item = images[index];
    final probe = probes[index];
    if (!probe.ok) continue;
    item.direct = DirectInfo(
      openUrl: item.source,
      fetchUrl: probe.fetchable ? probe.finalUrl : null,
      size: (probe.size != null && probe.size != 0) ? probe.size : null,
    );
  }
}

/// 枚举渐进式可用档位（720p / 480p / 360p），每个档位挑一个可 fetch 或可打开的地址。
/// 某些档位不可用时返回其余档位；全部失败返回空列表。
Future<List<BilibiliDirectStream>> resolveBilibiliDirectStreams(
  String bvid,
  int cid,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  const qns = [64, 32, 16];
  final results = <BilibiliDirectStream>[];
  final seenQualities = <int>{};
  for (final qn in qns) {
    BilibiliDirectStream? navigable;
    for (var attempt = 0; attempt < 4; attempt += 1) {
      ProgressiveResult progressive;
      try {
        progressive = await fetchProgressiveHtml5(bvid, cid, signal, host, qn);
      } catch (_) {
        if (signal.aborted) rethrow;
        continue;
      }
      final probe = await _probeSegment(progressive, signal, host);
      if (probe == null) continue;
      final quality = progressive.quality > 0 ? progressive.quality : qn;
      final stream = BilibiliDirectStream(
        url: probe.finalUrl,
        quality: quality,
        probe: probe,
      );
      if (probe.fetchable) {
        navigable = stream;
        break;
      }
      navigable ??= stream;
    }
    if (navigable != null && seenQualities.add(navigable.quality)) {
      results.add(navigable);
    }
  }
  results.sort((left, right) {
    final byHeight = _qnSide(right.quality) - _qnSide(left.quality);
    return byHeight;
  });
  return results;
}

int _qnSide(int qn) {
  const heights = {
    16: 360,
    32: 480,
    64: 720,
    74: 720,
    80: 1080,
    112: 1080,
    116: 1080,
    120: 2160,
  };
  return heights[qn] ?? 0;
}
