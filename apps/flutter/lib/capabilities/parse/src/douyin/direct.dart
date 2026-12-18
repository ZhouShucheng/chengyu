import '../models.dart';
import '../shared/probe.dart';
import 'format.dart';
import 'url.dart';

final RegExp _httpRe = RegExp(r'^https?://', caseSensitive: false);

MediaSource _videoVariant(
  MediaSource original,
  int index,
  String ratio,
  DirectInfo direct,
) {
  return MediaSource(
    index: index,
    kind: MediaKind.video,
    label: ratio,
    fileNameBase: original.fileNameBase,
    source: original.source,
    direct: direct,
    allowedHost: original.allowedHost,
    fallbackSources: original.fallbackSources,
    segmentSources: original.segmentSources,
    maxHeight: original.maxHeight,
    size: original.size,
    width: original.width,
    height: original.height,
    codec: original.codec,
    bitrate: original.bitrate,
  );
}

/// 抖音播放地址必须先由服务端跟到最终 CDN：
/// 播放接口的 302 没有 CORS，浏览器无法直接 fetch；最终 CDN 带 ACAO *，
/// 但它拒绝任何 Referer，前端要用 referrerPolicy: 'no-referrer'。
///
/// 同时探测 1080p / 720p / 540p 三个档位，把全部可用档位作为结果卡的画质选项。
Future<void> enrichDouyinDirect(
  ResolvedMedia resolved,
  int? maxHeight,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final originalVideo = resolved.items
      .where((item) => item.kind == MediaKind.video)
      .firstOrNull;
  final originalAudios = resolved.items
      .where((item) => item.kind == MediaKind.audio)
      .toList();

  if (originalVideo != null && !_httpRe.hasMatch(originalVideo.source)) {
    final probes = await mapLimit(
      videoRatios,
      3,
      (ratio, _) => probeDirectUrl(
        ratioUrl(originalVideo.source, ratio),
        signal: signal,
        headers: {'user-agent': host.userAgent},
        allowHost: isDouyinMediaHost,
        host: host,
      ),
    );

    final videos = <MediaSource>[];
    var highestVerifiedHeight = 0;
    for (var i = 0; i < videoRatios.length; i += 1) {
      final ratio = videoRatios[i];
      final playUrl = ratioUrl(originalVideo.source, ratio);
      final probe = probes[i];
      final verified =
          probe.ok && (probe.contentType?.startsWith('video/') ?? false);
      final redirected = probe.finalUrl != playUrl;
      final size = probe.size;
      final direct = DirectInfo(
        openUrl: playUrl,
        fetchUrl: verified
            ? (probe.fetchable ? probe.finalUrl : null)
            : (redirected ? probe.finalUrl : null),
        size: verified && size != null && size != 0 ? size : null,
      );
      if (verified) {
        final height = ratioHeightFor(ratio);
        if (height > highestVerifiedHeight) highestVerifiedHeight = height;
      }
      videos.add(_videoVariant(originalVideo, i, ratio, direct));
    }

    if (highestVerifiedHeight > 0 &&
        maxHeight != null &&
        maxHeight != 0 &&
        highestVerifiedHeight < maxHeight) {
      resolved.qualityFallback = true;
    }

    final rebuilt = <MediaSource>[...videos];
    for (var i = 0; i < originalAudios.length; i += 1) {
      final audio = originalAudios[i];
      rebuilt.add(
        MediaSource(
          index: videos.length + i,
          kind: MediaKind.audio,
          label: audio.label,
          fileNameBase: audio.fileNameBase,
          source: audio.source,
          direct: audio.direct,
          allowedHost: audio.allowedHost,
          fallbackSources: audio.fallbackSources,
          audioSource: audio.audioSource,
          audioFallbackSources: audio.audioFallbackSources,
          segmentSources: audio.segmentSources,
          audioDirect: audio.audioDirect,
          extractFromBase: audio.extractFromBase,
          extractVideoSource: audio.extractVideoSource,
          maxHeight: audio.maxHeight,
          size: audio.size,
          width: audio.width,
          height: audio.height,
          codec: audio.codec,
          bitrate: audio.bitrate,
        ),
      );
    }
    resolved.items = rebuilt;
  }

  final images = resolved.items
      .where((item) => item.kind == MediaKind.image)
      .toList();
  final probes = await mapLimit(
    images,
    4,
    (item, _) => probeDirectUrl(
      item.source,
      signal: signal,
      headers: {'user-agent': host.userAgent},
      allowHost: isDouyinMediaHost,
      host: host,
    ),
  );
  for (var index = 0; index < images.length; index += 1) {
    final item = images[index];
    final probe = probes[index];
    if (!probe.ok) continue;
    final size = probe.size;
    item.direct = DirectInfo(
      openUrl: item.source,
      fetchUrl: probe.fetchable ? probe.finalUrl : null,
      size: size != null && size != 0 ? size : null,
    );
  }

  for (final audio in resolved.items) {
    if (audio.kind == MediaKind.audio && audio.direct == null) {
      audio.direct = DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG');
    }
  }
}
