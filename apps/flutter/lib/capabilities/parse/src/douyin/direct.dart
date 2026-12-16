import '../models.dart';
import '../shared/probe.dart';
import 'format.dart';
import 'url.dart';

const Map<String, int> _ratioHeights = {
  '1080p': 1080,
  '720p': 720,
  '540p': 540,
};

final RegExp _httpRe = RegExp(r'^https?://', caseSensitive: false);

/// 抖音播放地址必须先由服务端跟到最终 CDN：
/// 播放接口的 302 没有 CORS，浏览器无法直接 fetch；最终 CDN 带 ACAO *，
/// 但它拒绝任何 Referer，前端要用 referrerPolicy: 'no-referrer'。
Future<void> enrichDouyinDirect(
  ResolvedMedia resolved,
  int? maxHeight,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  MediaSource? video;
  for (final item in resolved.items) {
    if (item.kind == MediaKind.video) {
      video = item;
      break;
    }
  }
  if (video != null && !_httpRe.hasMatch(video.source)) {
    var chosenHeight = 0;
    var fallbackPlayUrl = '';
    var fallbackRatio = '';
    ({String ratio, String playUrl, String cdnUrl})? redirected;
    for (final ratio in ratiosForMaxHeight(maxHeight)) {
      final playUrl = ratioUrl(video.source, ratio);
      if (fallbackPlayUrl.isEmpty) fallbackPlayUrl = playUrl;
      if (fallbackRatio.isEmpty) fallbackRatio = ratio;
      final probe = await probeDirectUrl(
        playUrl,
        signal: signal,
        headers: {'user-agent': host.userAgent},
        allowHost: isDouyinMediaHost,
        host: host,
      );
      if (!probe.ok || !(probe.contentType?.startsWith('video/') ?? false)) {
        // 机房 IP 可能跟完了 302、却连不上 CDN 或拿不到大小；记下 CDN 地址，
        // 让设备用自己的网络直接 fetch，比强制「打开」少一步。
        if (redirected == null && probe.finalUrl != playUrl) {
          redirected = (ratio: ratio, playUrl: playUrl, cdnUrl: probe.finalUrl);
        }
        continue;
      }

      video.label = ratio;
      final size = probe.size;
      video.direct = DirectInfo(
        openUrl: playUrl,
        fetchUrl: probe.fetchable ? probe.finalUrl : null,
        size: size != null && size != 0 ? size : null,
      );
      chosenHeight = _ratioHeights[ratio] ?? 0;
      break;
    }
    // 云端机房 IP 可能无法探测抖音 CDN；仍把地址交给客户端，
    // 由设备网络直接下载或跟随 302，避免整条计划没有可用地址。
    if (video.direct == null && fallbackPlayUrl.isNotEmpty) {
      final redirect = redirected;
      if (redirect != null) {
        video.label = redirect.ratio;
        video.direct = DirectInfo(
          openUrl: redirect.playUrl,
          fetchUrl: redirect.cdnUrl,
        );
      } else {
        video.label = fallbackRatio;
        video.direct = DirectInfo(openUrl: fallbackPlayUrl);
      }
    }
    if (chosenHeight > 0 &&
        maxHeight != null &&
        maxHeight != 0 &&
        chosenHeight < maxHeight) {
      resolved.qualityFallback = true;
    }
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
