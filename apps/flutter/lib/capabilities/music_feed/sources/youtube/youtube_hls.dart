/// HLS 清单是否可安全交给系统播放器：必须是合法 M3U8，且不能是 DRM / 受保护加密。
///
/// [media] 为 true 时要求是带 `#EXTINF` 的媒体清单（音频子清单）；主清单只包含
/// `#EXT-X-STREAM-INF` / `#EXT-X-MEDIA`。允许 `AES-128`（ExoPlayer / AVPlayer 可
/// 直接解密），拒绝 `SAMPLE-AES` 等 DRM 方法。
bool youtubeHlsPlayable(String manifest, {required bool media}) {
  final trimmed = manifest.trimLeft();
  if (!trimmed.startsWith('#EXTM3U')) return false;
  final lines = trimmed
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  var hasMediaSegment = false;
  for (final line in lines) {
    if (line.startsWith('#EXTINF')) hasMediaSegment = true;
  }
  if (media && !hasMediaSegment) return false;
  return !youtubeHlsHasDrm(manifest);
}

/// HLS 清单是否包含需要许可证 / 不能被系统播放器直接解密的 DRM 加密。
bool youtubeHlsHasDrm(String manifest) {
  final lines = manifest
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty);
  for (final line in lines) {
    if (!line.startsWith('#EXT-X-KEY:') &&
        !line.startsWith('#EXT-X-SESSION-KEY:')) {
      continue;
    }
    final raw = line.startsWith('#EXT-X-KEY:')
        ? line.substring('#EXT-X-KEY:'.length)
        : line.substring('#EXT-X-SESSION-KEY:'.length);
    final attrs = _parseAttributes(raw);
    final method = (attrs['METHOD'] ?? '').trim().toUpperCase();
    if (method.isNotEmpty && method != 'NONE' && method != 'AES-128') {
      return true;
    }
  }
  return false;
}

/// 解析 YouTube HLS 主清单，提取纯音频子清单地址。
///
/// 优先选择与最高码率视频变体关联的 `TYPE=AUDIO` 子清单；没有独立音频轨时
/// 退回最低码率变体或直接返回已是媒体清单的地址。只做文本解析，不执行 JS。
String? parseYoutubeHlsAudioUrl(String manifest, String manifestUrl) {
  final base = Uri.tryParse(manifestUrl);
  if (base == null) return null;
  final lines = manifest
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return null;
  if (lines.any((line) => line.startsWith('#EXTINF'))) return manifestUrl;

  final audioByGroup = <String, List<_HlsAudioMedia>>{};
  for (final line in lines) {
    if (!line.startsWith('#EXT-X-MEDIA:')) continue;
    final attrs = _parseAttributes(line.substring('#EXT-X-MEDIA:'.length));
    if ((attrs['TYPE'] ?? '').toUpperCase() != 'AUDIO') continue;
    final rawUri = attrs['URI'];
    if (rawUri == null || rawUri.trim().isEmpty) continue;
    final group = attrs['GROUP-ID'] ?? '';
    audioByGroup
        .putIfAbsent(group, () => [])
        .add(
          _HlsAudioMedia(
            rawUri.trim(),
            isDefault: (attrs['DEFAULT'] ?? '').toUpperCase() == 'YES',
            autoSelect: (attrs['AUTOSELECT'] ?? '').toUpperCase() == 'YES',
          ),
        );
  }

  int? bestBandwidth;
  String? bestGroup;
  int? lowestBandwidth;
  String? lowestVariant;
  for (var i = 0; i < lines.length; i += 1) {
    if (!lines[i].startsWith('#EXT-X-STREAM-INF:')) continue;
    final attrs = _parseAttributes(
      lines[i].substring('#EXT-X-STREAM-INF:'.length),
    );
    var j = i + 1;
    while (j < lines.length && lines[j].startsWith('#')) {
      j += 1;
    }
    if (j >= lines.length) break;
    final variant = _resolve(base, lines[j]);
    final bandwidth = int.tryParse(attrs['BANDWIDTH'] ?? '') ?? 0;
    final audioGroup = attrs['AUDIO'];
    if (audioGroup != null &&
        audioGroup.isNotEmpty &&
        audioByGroup.containsKey(audioGroup)) {
      if (bestBandwidth == null || bandwidth > bestBandwidth) {
        bestBandwidth = bandwidth;
        bestGroup = audioGroup;
      }
    }
    if (lowestBandwidth == null || bandwidth < lowestBandwidth) {
      lowestBandwidth = bandwidth;
      lowestVariant = variant;
    }
  }

  if (bestGroup != null) {
    final medias = audioByGroup[bestGroup]!;
    final selected = medias.firstWhere(
      (media) => media.isDefault,
      orElse: () => medias.firstWhere(
        (media) => media.autoSelect,
        orElse: () => medias.first,
      ),
    );
    return _resolve(base, selected.uri);
  }
  if (audioByGroup.isNotEmpty) {
    final medias = audioByGroup.values.first;
    return _resolve(base, medias.first.uri);
  }
  return lowestVariant;
}

/// HLS 音频子清单预检目标：初始化片段（`#EXT-X-MAP`）与首个媒体分片。
class YoutubeHlsProbeTarget {
  const YoutubeHlsProbeTarget({required this.url, this.range = 'bytes=0-1023'});

  final String url;
  final String range;
}

/// 从 HLS 音频子清单中提取需要预检字节可达性的首个媒体分片（及可选的 `#EXT-X-MAP`）。
///
/// YouTube 部分网页客户端在缺少 `poToken` 时，主清单与音频子清单仍返回 200，
/// 但实际 `googlevideo.com/videoplayback` 分片会直接返回 403；预检首个真实分片
/// 可避免把无法播放的清单交给播放器。任何分片越出 `googlevideo.com` 时返回空列表。
List<YoutubeHlsProbeTarget> parseYoutubeHlsProbeTargets(
  String manifest,
  String manifestUrl,
) {
  final base = Uri.tryParse(manifestUrl);
  if (base == null) return const [];
  final lines = manifest
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty);
  final targets = <YoutubeHlsProbeTarget>[];
  var sawMap = false;
  String? pendingRange;
  for (final line in lines) {
    if (line.startsWith('#EXT-X-MAP:')) {
      if (sawMap) continue;
      final attrs = _parseAttributes(line.substring('#EXT-X-MAP:'.length));
      final rawUri = attrs['URI'];
      if (rawUri != null && rawUri.trim().isNotEmpty) {
        final resolved = _resolve(base, rawUri);
        if (resolved == null) return const [];
        sawMap = true;
        targets.add(
          YoutubeHlsProbeTarget(
            url: resolved,
            range: _boundedByteRange(attrs['BYTERANGE']) ?? 'bytes=0-1023',
          ),
        );
      }
      continue;
    }
    if (line.startsWith('#EXT-X-BYTERANGE:')) {
      pendingRange = _boundedByteRange(
        line.substring('#EXT-X-BYTERANGE:'.length),
      );
      continue;
    }
    if (line.startsWith('#')) continue;
    final resolved = _resolve(base, line);
    if (resolved == null) return const [];
    targets.add(
      YoutubeHlsProbeTarget(
        url: resolved,
        range: pendingRange ?? 'bytes=0-1023',
      ),
    );
    return targets;
  }
  return const [];
}

String? _boundedByteRange(String? raw) {
  if (raw == null) return null;
  var value = raw.trim();
  if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
    value = value.substring(1, value.length - 1).trim();
  }
  if (value.isEmpty) return null;
  final parts = value.split('@');
  final length = int.tryParse(parts[0].trim());
  final offset = parts.length > 1 ? int.tryParse(parts[1].trim()) : 0;
  if (length == null || length <= 0 || offset == null || offset < 0) {
    return null;
  }
  final window = length < 1024 ? length : 1024;
  return 'bytes=$offset-${offset + window - 1}';
}

Map<String, String> _parseAttributes(String input) {
  final result = <String, String>{};
  for (final match in RegExp(
    r'([A-Z0-9-]+)=("[^"]*"|[^,]*)',
  ).allMatches(input)) {
    final key = match.group(1)!.toUpperCase();
    var value = match.group(2) ?? '';
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }
    result[key] = value;
  }
  return result;
}

String? _resolve(Uri base, String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  try {
    final resolved = base.resolve(value);
    if (resolved.scheme != 'https') return null;
    final host = resolved.host.toLowerCase();
    if (host != 'googlevideo.com' && !host.endsWith('.googlevideo.com')) {
      return null;
    }
    return resolved.toString();
  } catch (_) {
    return null;
  }
}

class _HlsAudioMedia {
  const _HlsAudioMedia(
    this.uri, {
    required this.isDefault,
    required this.autoSelect,
  });

  final String uri;
  final bool isDefault;
  final bool autoSelect;
}
