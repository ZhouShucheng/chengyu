import '../models.dart';
import '../shared/audio.dart';
import '../shared/codec.dart';
import '../shared/cover.dart';
import '../shared/quality.dart';
import 'api.dart';
import 'direct.dart';
import 'url.dart';

String? _dimensionLabel(DynamicImage? item) {
  final width = item?.width;
  final height = item?.height;
  if (width == null || width == 0 || height == null || height == 0) return null;
  return '$width×$height';
}

// 下载完成前用请求档位做占位，完成后用实测分辨率覆盖
String _qualityLabel(int qn) {
  const labels = <int, String>{
    16: '360p',
    32: '480p',
    64: '720p',
    74: '720p60',
    80: '1080p',
    112: '1080p+',
    116: '1080p60',
    120: '4K',
  };
  return labels[qn] ?? '清晰度 $qn';
}

const Map<int, int> _qnHeights = {
  16: 360,
  32: 480,
  64: 720,
  74: 720,
  80: 1080,
  112: 1080,
  116: 1080,
  120: 2160,
};

int _qnHeight(int qn) => _qnHeights[qn] ?? 0;

int? _estimateDashSize(int bandwidth, int? durationMs) {
  if (bandwidth <= 0 || durationMs == null || durationMs <= 0) return null;
  final bytes = (bandwidth * durationMs / 8000).round();
  return bytes > 0 ? bytes : null;
}

String? _videoCodecOf(DashStream stream) {
  if (stream.codecid == 7) return 'avc';
  if (stream.codecid == 12) return 'hevc';
  if (stream.codecid == 13) return 'av1';
  final raw = (stream.codecs ?? '').toLowerCase();
  if (raw.startsWith('avc') || raw.startsWith('h264')) return 'avc';
  if (raw.startsWith('hev') ||
      raw.startsWith('hvc') ||
      raw.startsWith('h265')) {
    return 'hevc';
  }
  if (raw.startsWith('av01') || raw.startsWith('av1')) return 'av1';
  return null;
}

String _audioCodecOf(DashStream stream) {
  final raw = '${stream.codecs ?? ''} ${stream.mimeType ?? ''}'.toLowerCase();
  if (raw.contains('flac')) return 'flac';
  if (raw.contains('ec-3') || raw.contains('eac3')) return 'eac3';
  if (raw.contains('ac-3') || raw.contains('ac3')) return 'ac3';
  if (raw.contains('opus')) return 'opus';
  return 'aac';
}

({int width, int height}) _dimensionsForSide(
  int side, {
  int? refWidth,
  int? refHeight,
}) {
  if (side <= 0) return (width: 0, height: 0);
  final width = refWidth ?? 0;
  final height = refHeight ?? 0;
  if (width > 0 && height > 0) {
    if (height > width) {
      return (width: side, height: (side * height / width).round());
    }
    return (width: (side * width / height).round(), height: side);
  }
  return (width: (side * 16 / 9).round(), height: side);
}

DashStream? pickDashVideo(List<DashStream> streams, [int? maxHeight]) {
  final usable = streams
      .where(
        (stream) =>
            stream.baseUrl.isNotEmpty && stream.width > 0 && stream.height > 0,
      )
      .toList();
  if (usable.isEmpty) return null;

  final pool = filterByMaxHeight(
    usable,
    maxHeight,
    (stream) => (width: stream.width, height: stream.height),
  );

  final sorted = [...pool]
    ..sort((left, right) {
      final bySide =
          shortSide(width: right.width, height: right.height) -
          shortSide(width: left.width, height: left.height);
      if (bySide != 0) return bySide;

      // 清晰度档位（qn）不同时优先更高档，例如 1080p60 高于 1080p30
      final byQuality = right.id - left.id;
      if (byQuality != 0) return byQuality;

      final byCodec =
          bilibiliCodecRank(left.codecid) - bilibiliCodecRank(right.codecid);
      if (byCodec != 0) return byCodec;

      return right.bandwidth - left.bandwidth;
    });
  return sorted.isNotEmpty ? sorted.first : null;
}

DashStream? pickDashAudio(List<DashStream> streams) {
  final usable = streams.where((stream) => stream.baseUrl.isNotEmpty).toList()
    ..sort((left, right) => right.bandwidth - left.bandwidth);
  return usable.isNotEmpty ? usable.first : null;
}

List<DynamicImage> collectDynamicImages(DynamicMajor? major) {
  final all = <DynamicImage>[
    ...(major?.draw?.items ?? const <DynamicImage>[]),
    ...(major?.opus?.pics ?? const <DynamicImage>[]),
  ];
  final seen = <String>{};
  final images = <DynamicImage>[];
  for (final image in all) {
    final url = (image.url ?? image.src)?.trim();
    if (url == null || url.isEmpty) continue;
    Uri parsed;
    try {
      parsed = Uri.parse(url);
    } catch (_) {
      continue;
    }
    if (!parsed.hasScheme || parsed.host.isEmpty) continue;
    if (!isBilibiliImageHost(parsed.host)) continue;
    if (seen.contains(url)) continue;
    seen.add(url);
    images.add(
      DynamicImage(url: url, width: image.width, height: image.height),
    );
  }
  return images;
}

List<MediaSource>? _buildDashMedia(
  DashResult dash,
  String baseName,
  int? durationMs,
) {
  final videosSeen = <String>{};
  final videos =
      dash.video
          .where(
            (stream) =>
                stream.baseUrl.isNotEmpty &&
                stream.width > 0 &&
                stream.height > 0,
          )
          .where((stream) => videosSeen.add(normalizeMediaUrl(stream.baseUrl)))
          .toList()
        ..sort((left, right) {
          final bySide =
              shortSide(width: right.width, height: right.height) -
              shortSide(width: left.width, height: left.height);
          if (bySide != 0) return bySide;
          final byQuality = right.id - left.id;
          if (byQuality != 0) return byQuality;
          final byCodec =
              bilibiliCodecRank(left.codecid) -
              bilibiliCodecRank(right.codecid);
          if (byCodec != 0) return byCodec;
          return right.bandwidth - left.bandwidth;
        });
  if (videos.isEmpty) return null;

  final audiosSeen = <String>{};
  final audios =
      dash.audio
          .where((stream) => stream.baseUrl.isNotEmpty)
          .where((stream) => audiosSeen.add(normalizeMediaUrl(stream.baseUrl)))
          .toList()
        ..sort((left, right) => right.bandwidth - left.bandwidth);
  if (audios.isEmpty) return null;

  final dashDurationMs = dash.timelengthMs ?? durationMs;
  final defaultAudio = audios.first;
  final defaultAudioUrl = normalizeMediaUrl(defaultAudio.baseUrl);
  final items = <MediaSource>[];
  for (var index = 0; index < videos.length; index += 1) {
    final stream = videos[index];
    final backupUrls = stream.backupUrls
        .map(normalizeMediaUrl)
        .toList(growable: false);
    final size = _estimateDashSize(stream.bandwidth, dashDurationMs);
    items.add(
      MediaSource(
        index: index,
        kind: MediaKind.video,
        label: '${stream.width}×${stream.height}',
        fileNameBase: baseName,
        source: normalizeMediaUrl(stream.baseUrl),
        fallbackSources: backupUrls.isNotEmpty ? backupUrls : null,
        audioSource: defaultAudioUrl,
        audioFallbackSources: defaultAudio.backupUrls.isNotEmpty
            ? defaultAudio.backupUrls.map(normalizeMediaUrl).toList()
            : null,
        size: size,
        width: stream.width,
        height: stream.height,
        codec: _videoCodecOf(stream),
        bitrate: stream.bandwidth > 0 ? stream.bandwidth : null,
      ),
    );
  }
  for (var index = 0; index < audios.length; index += 1) {
    final stream = audios[index];
    final backupUrls = stream.backupUrls
        .map(normalizeMediaUrl)
        .toList(growable: false);
    final size = _estimateDashSize(stream.bandwidth, dashDurationMs);
    items.add(
      MediaSource(
        index: videos.length + index,
        kind: MediaKind.audio,
        label: directAudioLabel,
        fileNameBase: '${baseName}_音频',
        source: normalizeMediaUrl(stream.baseUrl),
        fallbackSources: backupUrls.isNotEmpty ? backupUrls : null,
        audioDirect: true,
        size: size,
        codec: _audioCodecOf(stream),
        bitrate: stream.bandwidth > 0 ? stream.bandwidth : null,
      ),
    );
  }
  return items;
}

Future<List<MediaSource>> _buildProgressiveVariants(
  BilibiliView view,
  String bvid,
  int cid,
  String baseName,
  ParseAbortSignal signal,
  MediaHost host, {
  int? refWidth,
  int? refHeight,
}) async {
  final byQuality = <int, ProgressiveResult>{};
  Object? firstError;
  for (final qn in const [64, 32, 16]) {
    try {
      final result = await fetchProgressive(bvid, cid, signal, host, qn);
      final quality = result.quality > 0 ? result.quality : qn;
      byQuality.putIfAbsent(quality, () => result);
    } catch (error) {
      if (signal.aborted) rethrow;
      firstError ??= error;
    }
  }
  if (byQuality.isEmpty && firstError != null) throw firstError;

  final results = byQuality.entries.toList()
    ..sort((left, right) => right.key.compareTo(left.key));
  if (results.isEmpty) return const [];

  final items = <MediaSource>[];
  for (var index = 0; index < results.length; index += 1) {
    final progressive = results[index].value;
    if (progressive.segments.isEmpty) continue;
    final primary = progressive.segments.first;
    final totalSize = progressive.segments.fold<int>(
      0,
      (sum, segment) => sum + (segment.size ?? 0),
    );
    final side = _qnHeight(results[index].key) > 0
        ? _qnHeight(results[index].key)
        : _qnHeight(progressive.quality);
    final dims = _dimensionsForSide(
      side,
      refWidth: refWidth,
      refHeight: refHeight,
    );
    items.add(
      MediaSource(
        index: items.length,
        kind: MediaKind.video,
        label: _qualityLabel(
          results[index].key > 0 ? results[index].key : progressive.quality,
        ),
        fileNameBase: baseName,
        source: normalizeMediaUrl(primary.url),
        fallbackSources: primary.backups.isNotEmpty
            ? primary.backups.map(normalizeMediaUrl).toList()
            : null,
        segmentSources: progressive.segments.length > 1
            ? progressive.segments
                  .map((segment) => normalizeMediaUrl(segment.url))
                  .toList()
            : null,
        size: totalSize > 0 ? totalSize : null,
        width: dims.width > 0 ? dims.width : null,
        height: dims.height > 0 ? dims.height : null,
      ),
    );
  }
  if (items.isEmpty) return const [];
  final first = results.first.value.segments.first;
  items.add(
    MediaSource(
      index: items.length,
      kind: MediaKind.audio,
      label: extractedAudioLabel,
      fileNameBase: '${baseName}_音频',
      source: normalizeMediaUrl(first.url),
      fallbackSources: first.backups.isNotEmpty
          ? first.backups.map(normalizeMediaUrl).toList()
          : null,
      extractFromBase: baseName,
      extractVideoSource: normalizeMediaUrl(first.url),
    ),
  );
  return items;
}

Future<ResolvedMedia> _resolveVideo(
  BilibiliTarget target,
  String? dynamicText,
  ParseAbortSignal signal,
  MediaHost host,
  int? maxHeight, [
  bool direct = false,
]) async {
  final credential = direct ? null : host.getCredential('bilibili');
  final view = await fetchView(target, signal, credential?.cookie, host);
  final pages = view.pages;
  if (pages.isNotEmpty && target.page > pages.length) {
    throw const ParseAppError('INVALID_URL', '视频没有这个分 P', 400);
  }
  final page = target.page >= 1 && target.page <= pages.length
      ? pages[target.page - 1]
      : (pages.isNotEmpty ? pages.first : null);
  final cid = page?.cid;
  if (cid == null || cid == 0) {
    throw const ParseAppError('RESOLVE_FAILED', '没有找到视频分 P', 422);
  }

  final titleTrimmed = view.title?.trim();
  final title = (titleTrimmed != null && titleTrimmed.isNotEmpty)
      ? titleTrimmed
      : 'B 站视频 ${view.bvid}';
  final desc = dynamicText ?? view.desc?.trim();
  final authorTrimmed = view.owner?.name?.trim();
  final author = (authorTrimmed != null && authorTrimmed.isNotEmpty)
      ? authorTrimmed
      : null;
  final cover = view.pic.isNotEmpty ? normalizeMediaUrl(view.pic) : null;
  final baseName = safeBaseName(title, 'bilibili_${view.bvid}');
  final durationMs = view.duration > 0 ? view.duration * 1000 : null;
  final refWidth = page?.dimension?.width ?? view.dimension?.width;
  final refHeight = page?.dimension?.height ?? view.dimension?.height;

  List<MediaSource>? items;
  if (direct) {
    final streams = await resolveBilibiliDirectStreams(
      view.bvid,
      cid,
      signal,
      host,
    );
    if (streams.isNotEmpty) {
      final videos = <MediaSource>[];
      for (var index = 0; index < streams.length; index += 1) {
        final stream = streams[index];
        final side = _qnHeight(stream.quality);
        final dims = _dimensionsForSide(
          side,
          refWidth: refWidth,
          refHeight: refHeight,
        );
        videos.add(
          MediaSource(
            index: index,
            kind: MediaKind.video,
            label: _qualityLabel(stream.quality),
            fileNameBase: baseName,
            source: stream.url,
            direct: DirectInfo(
              openUrl: stream.url,
              fetchUrl: stream.probe.fetchable ? stream.url : null,
              size: (stream.probe.size != null && stream.probe.size != 0)
                  ? stream.probe.size
                  : null,
            ),
            width: dims.width > 0 ? dims.width : null,
            height: dims.height > 0 ? dims.height : null,
          ),
        );
      }
      final firstUrl = streams.first.url;
      videos.add(
        MediaSource(
          index: videos.length,
          kind: MediaKind.audio,
          label: extractedAudioLabel,
          fileNameBase: '${baseName}_音频',
          source: firstUrl,
          direct: DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG'),
          extractFromBase: baseName,
          extractVideoSource: firstUrl,
        ),
      );
      items = videos;
    } else {
      items = [
        MediaSource(
          index: 0,
          kind: MediaKind.video,
          label: '720p',
          fileNameBase: baseName,
          source: '',
          direct: DirectInfo(reason: 'REFERER_REQUIRED'),
        ),
        MediaSource(
          index: 1,
          kind: MediaKind.audio,
          label: extractedAudioLabel,
          fileNameBase: '${baseName}_音频',
          source: '',
          direct: DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG'),
          extractFromBase: baseName,
        ),
      ];
    }
  } else {
    if (credential != null) {
      try {
        final dash = await fetchDash(
          view.bvid,
          cid,
          signal,
          host,
          credential.cookie,
          120,
        );
        final dashItems = _buildDashMedia(dash, baseName, durationMs);
        if (dashItems != null) items = dashItems;
      } catch (_) {
        if (signal.aborted) rethrow;
      }
    }
    if (items == null) {
      final progressive = await _buildProgressiveVariants(
        view,
        view.bvid,
        cid,
        baseName,
        signal,
        host,
        refWidth: refWidth,
        refHeight: refHeight,
      );
      if (progressive.isNotEmpty) items = progressive;
    }
  }

  if (items == null || items.isEmpty) {
    throw const ParseAppError('RESOLVE_FAILED', '没有找到视频流', 422);
  }

  var maxAvailable = 0;
  for (final item in items) {
    if (item.kind != MediaKind.video) continue;
    final width = item.width ?? 0;
    final height = item.height ?? 0;
    final side = width > 0 && height > 0
        ? shortSide(width: width, height: height)
        : 0;
    if (side > maxAvailable) maxAvailable = side;
  }
  final qualityFallback =
      maxHeight != null &&
      maxHeight != 0 &&
      maxAvailable > 0 &&
      maxHeight > maxAvailable;

  final resolved = ResolvedMedia(
    platform: 'bilibili',
    kind: 'video',
    title: title,
    desc: (desc != null && desc.isNotEmpty) ? desc : null,
    author: author,
    cover: cover,
    durationMs: durationMs,
    publishedAt: (view.pubdate != null && view.pubdate! > 0)
        ? view.pubdate! * 1000
        : null,
    qualityFallback: qualityFallback,
    items: items,
  );

  resolved.coverCandidates = buildCoverCandidates(
    resolved,
    '${baseName}_封面',
    isBilibiliImageHost,
    options: cover != null
        ? CoverCandidateOptions(origins: [cover], thumb: cover)
        : const CoverCandidateOptions(),
  );

  if (direct) resolved.directNotices = [bilibiliDirectNotice];

  return resolved;
}

Future<ResolvedMedia> _resolveDynamic(
  String id,
  ParseAbortSignal signal,
  MediaHost host,
  int? maxHeight, [
  bool direct = false,
]) async {
  final detail = await fetchDynamic(id, signal, host);
  final outerText = detail.modules?.moduleDynamic?.desc?.text?.trim() ?? '';
  final authorTrimmed = detail.modules?.moduleAuthor?.name?.trim();
  final author = (authorTrimmed != null && authorTrimmed.isNotEmpty)
      ? authorTrimmed
      : null;
  final item = detail.type == 'DYNAMIC_TYPE_FORWARD' && detail.orig != null
      ? detail.orig!
      : detail;
  final rawPubTs = item.modules?.moduleAuthor?.pubTs;
  final publishedAt = (rawPubTs != null && rawPubTs != 0)
      ? rawPubTs * 1000
      : null;
  final major = item.modules?.moduleDynamic?.major;

  final archiveBvid = major?.archive?.bvid;
  if (archiveBvid != null && archiveBvid.isNotEmpty) {
    return _resolveVideo(
      BilibiliTarget.video(bvid: archiveBvid, page: 1),
      outerText.isNotEmpty ? outerText : null,
      signal,
      host,
      maxHeight,
      direct,
    );
  }

  final images = collectDynamicImages(major);
  if (images.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '这条动态没有可下载的媒体', 422);
  }

  final String title;
  if (outerText.isNotEmpty) {
    title = outerText.length > 60 ? outerText.substring(0, 60) : outerText;
  } else if (author != null) {
    title = '$author的 B 站动态';
  } else {
    title = 'B 站动态 $id';
  }
  final baseName = safeBaseName(title, 'bilibili_$id');

  final items = <MediaSource>[];
  final limited = images.take(40).toList();
  for (var index = 0; index < limited.length; index += 1) {
    final image = limited[index];
    final raw = image.url ?? image.src;
    final source = (raw != null && raw.isNotEmpty)
        ? normalizeMediaUrl(raw)
        : '';
    if (source.isEmpty) continue;
    items.add(
      MediaSource(
        index: index,
        kind: MediaKind.image,
        label: _dimensionLabel(image) ?? '图片 ${index + 1}',
        fileNameBase: '${baseName}_${index + 1}',
        source: source,
      ),
    );
  }

  final resolved = ResolvedMedia(
    platform: 'bilibili',
    kind: 'images',
    title: title,
    desc: outerText.isNotEmpty ? outerText : null,
    author: author,
    cover: items.isNotEmpty ? items.first.source : null,
    publishedAt: publishedAt,
    items: items,
  );

  if (direct) await enrichBilibiliDirectImages(resolved, signal, host);

  return resolved;
}

Future<ResolvedMedia> resolveBilibili(
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final extracted = extractUrl(input);
  if (extracted == null) {
    throw const ParseAppError('UNSUPPORTED_PLATFORM', '没有找到 B 站链接', 400);
  }

  final expanded = await expandShortLink(Uri.parse(extracted), signal, host);
  final target = parseTarget(expanded);
  if (target == null) {
    throw const ParseAppError('INVALID_URL', '链接里没有视频或动态 ID', 400);
  }

  if (target.kind == 'dynamic') {
    return _resolveDynamic(
      target.id ?? '',
      signal,
      host,
      options.maxHeight,
      options.direct,
    );
  }
  return _resolveVideo(
    target,
    null,
    signal,
    host,
    options.maxHeight,
    options.direct,
  );
}
