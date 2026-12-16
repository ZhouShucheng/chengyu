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

// 下载完成前用请求档位做占位，完成后 jobs.ts 会用 ffprobe 的实测分辨率覆盖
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

int _dashQn(int? maxHeight) {
  if (maxHeight == null || maxHeight == 0 || maxHeight >= 2160) return 120;
  if (maxHeight >= 1080) return 116;
  return 74;
}

int _progressiveQn(int? maxHeight) {
  return maxHeight != null && maxHeight != 0 && maxHeight <= 720 ? 64 : 80;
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

  MediaSource? item;
  MediaSource? audioItem;
  var qualityFallback = false;
  var dashQualityTooLow = false;
  if (direct) {
    final stream = await resolveBilibiliDirectStream(
      view.bvid,
      cid,
      maxHeight,
      signal,
      host,
    );
    if (stream != null) {
      final height = _qnHeight(stream.quality);
      qualityFallback =
          maxHeight != null &&
          maxHeight != 0 &&
          height > 0 &&
          maxHeight > height;
      item = MediaSource(
        index: 0,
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
      );
      audioItem = MediaSource(
        index: 1,
        kind: MediaKind.audio,
        label: extractedAudioLabel,
        fileNameBase: '${baseName}_音频',
        source: stream.url,
        direct: DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG'),
        extractFromBase: baseName,
      );
    } else {
      item = MediaSource(
        index: 0,
        kind: MediaKind.video,
        label: '720p',
        fileNameBase: baseName,
        source: '',
        direct: DirectInfo(reason: 'REFERER_REQUIRED'),
      );
      audioItem = MediaSource(
        index: 1,
        kind: MediaKind.audio,
        label: extractedAudioLabel,
        fileNameBase: '${baseName}_音频',
        source: '',
        direct: DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG'),
        extractFromBase: baseName,
      );
    }
  } else if (credential != null) {
    try {
      final dash = await fetchDash(
        view.bvid,
        cid,
        signal,
        host,
        credential.cookie,
        _dashQn(maxHeight),
      );
      final usable = dash.video
          .where(
            (stream) =>
                stream.baseUrl.isNotEmpty &&
                stream.width > 0 &&
                stream.height > 0,
          )
          .toList();
      final range = qualityRange(<({int? width, int? height})>[
        for (final stream in usable)
          (width: stream.width, height: stream.height),
      ]);
      if (maxHeight != null &&
          maxHeight != 0 &&
          range != null &&
          range.min > maxHeight) {
        dashQualityTooLow = true;
      } else {
        final video = pickDashVideo(usable, maxHeight);
        final audio = pickDashAudio(dash.audio);
        if (video != null && audio != null) {
          qualityFallback =
              maxHeight != null &&
              maxHeight != 0 &&
              range != null &&
              maxHeight > range.max;
          final dashDurationMs = dash.timelengthMs ?? durationMs;
          item = MediaSource(
            index: 0,
            kind: MediaKind.video,
            label: '${video.width}×${video.height}',
            fileNameBase: baseName,
            source: normalizeMediaUrl(video.baseUrl),
            fallbackSources: video.backupUrls.isNotEmpty
                ? video.backupUrls.map(normalizeMediaUrl).toList()
                : null,
            audioSource: normalizeMediaUrl(audio.baseUrl),
            audioFallbackSources: audio.backupUrls.isNotEmpty
                ? audio.backupUrls.map(normalizeMediaUrl).toList()
                : null,
            size: _estimateDashSize(video.bandwidth, dashDurationMs),
          );
          audioItem = MediaSource(
            index: 1,
            kind: MediaKind.audio,
            label: directAudioLabel,
            fileNameBase: '${baseName}_音频',
            source: normalizeMediaUrl(audio.baseUrl),
            fallbackSources: audio.backupUrls.isNotEmpty
                ? audio.backupUrls.map(normalizeMediaUrl).toList()
                : null,
            audioDirect: true,
            size: _estimateDashSize(audio.bandwidth, dashDurationMs),
          );
        }
      }
    } catch (_) {
      if (signal.aborted) rethrow;
    }
  }

  if (dashQualityTooLow) {
    throw const ParseAppError(
      'QUALITY_NOT_AVAILABLE',
      '没有这个低档位的画质，请选择更高档画质或默认',
      422,
    );
  }

  if (item == null && !direct) {
    final progressive = await fetchProgressive(
      view.bvid,
      cid,
      signal,
      host,
      _progressiveQn(maxHeight),
    );
    final primary = progressive.segments.first;
    final height = _qnHeight(progressive.quality);
    final totalSize = progressive.segments.fold<int>(
      0,
      (sum, segment) => sum + (segment.size ?? 0),
    );
    qualityFallback =
        maxHeight != null && maxHeight != 0 && height > 0 && maxHeight > height;
    item = MediaSource(
      index: 0,
      kind: MediaKind.video,
      label: _qualityLabel(progressive.quality),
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
    );
    audioItem = MediaSource(
      index: 1,
      kind: MediaKind.audio,
      label: extractedAudioLabel,
      fileNameBase: '${baseName}_音频',
      source: normalizeMediaUrl(primary.url),
      extractFromBase: baseName,
    );
  }

  if (item == null) {
    throw const ParseAppError('RESOLVE_FAILED', '没有找到视频流', 422);
  }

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
    items: audioItem != null ? [item, audioItem] : [item],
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
