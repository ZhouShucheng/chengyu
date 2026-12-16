import '../models.dart';

const String directAudioLabel = '音频（AAC）';
const String extractedAudioLabel = '音频（AAC_抽轨）';

class LiveMotionSource {
  const LiveMotionSource({
    required this.source,
    required this.label,
    this.allowedHost,
    this.durationMs,
  });

  final String source;
  final String label;
  final String? allowedHost;
  final int? durationMs;
}

/// 实况动图追加为 video + 音频条目，返回动图总时长（毫秒）。
int appendLiveMedia(
  List<MediaSource> items,
  List<LiveMotionSource> motions,
  String fileNamePrefix,
) {
  var motionMs = 0;
  for (var i = 0; i < motions.length; i += 1) {
    final video = motions[i];
    final base = '${fileNamePrefix}_live${i + 1}';
    motionMs += video.durationMs ?? 0;
    items.add(
      MediaSource(
        index: items.length,
        kind: MediaKind.video,
        label: video.label,
        fileNameBase: base,
        source: video.source,
        allowedHost: video.allowedHost,
      ),
    );
    items.add(
      MediaSource(
        index: items.length,
        kind: MediaKind.audio,
        label: extractedAudioLabel,
        fileNameBase: '${base}_音频',
        source: video.source,
        extractFromBase: base,
      ),
    );
  }
  return motionMs;
}
