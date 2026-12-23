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
