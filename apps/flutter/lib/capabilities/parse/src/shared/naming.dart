import '../models.dart';
import 'filename.dart';
import 'labels.dart';

String _imageExtension(String? url) {
  final match = RegExp(
    r'\.(jpe?g|png|webp|gif|avif)(?:[?#]|$)',
    caseSensitive: false,
  ).firstMatch(url ?? '');
  if (match == null) return '.jpg';
  return '.${match.group(1)!.toLowerCase().replaceFirst('jpeg', 'jpg')}';
}

String _extensionFor(MediaSource media, DirectInfo? direct) {
  if (media.kind == MediaKind.image) {
    return _imageExtension(direct?.fetchUrl ?? direct?.openUrl ?? media.source);
  }
  if (media.kind == MediaKind.audio) return '.m4a';
  return '.mp4';
}

class _NamingContext {
  const _NamingContext({
    required this.now,
    required this.published,
    required this.platform,
    required this.kind,
    required this.title,
    this.author,
  });

  final ({String date, String time}) now;
  final ({String date, String time})? published;
  final String platform;
  final String kind;
  final String title;
  final String? author;
}

FileNameFields _namingFields(
  _NamingContext context,
  MediaSource media,
  int? index,
) {
  return FileNameFields(
    title: context.title,
    author: context.author,
    platform: context.platform,
    kind: context.kind,
    index: index,
    label: media.label,
    resolution: resolutionOf(media.label),
    date: context.now.date,
    time: context.now.time,
    pubdate: context.published?.date,
    pubtime: context.published?.time,
  );
}

String _fileNameFor(
  FileNameTemplates templates,
  _NamingContext context,
  MediaSource media,
  int? index,
  String extension,
) {
  final template = media.kind == MediaKind.image
      ? templates.images
      : context.kind == '实况'
      ? templates.live
      : templates.video;
  final maxBase = maxFileBaseBytes - byteLength(extension);
  final base = renderFileNameBase(
    template,
    _namingFields(context, media, index),
    maxBytes: maxBase,
  );
  final cleaned = truncateUtf8(
    base.isNotEmpty ? base : media.fileNameBase,
    maxBase,
  );
  return '${cleaned.isNotEmpty ? cleaned : media.fileNameBase}$extension';
}

String _dedupeFileName(String fileName, Set<String> used) {
  if (used.add(fileName)) return fileName;
  final dot = fileName.lastIndexOf('.');
  final base = dot > 0 ? fileName.substring(0, dot) : fileName;
  final ext = dot > 0 ? fileName.substring(dot) : '';
  final maxBase = maxFileBaseBytes - byteLength(ext);
  var counter = 2;
  while (true) {
    final suffix = '_$counter';
    final candidate =
        '${truncateUtf8(base, maxBase - byteLength(suffix))}$suffix$ext';
    if (used.add(candidate)) return candidate;
    counter += 1;
  }
}

class NamedMediaAssets {
  const NamedMediaAssets({
    required this.names,
    required this.archiveBase,
    required this.coverFileName,
  });

  final Map<int, String> names;
  final String? archiveBase;
  final String? coverFileName;
}

String _dropExtension(String fileName, String extension) {
  if (fileName.endsWith(extension)) {
    return fileName.substring(0, fileName.length - extension.length);
  }
  return fileName.replaceFirst(extension, '');
}

NamedMediaAssets nameMediaAssets(
  ResolvedMedia resolved,
  FileNameTemplates templates, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final context = _NamingContext(
    now: dateTimeParts(current.millisecondsSinceEpoch),
    published: resolved.publishedAt != null && resolved.publishedAt != 0
        ? dateTimeParts(resolved.publishedAt!)
        : null,
    platform: platformLabel(resolved.platform),
    kind: kindLabel(resolved.kind),
    title: resolved.title,
    author: resolved.author,
  );

  final names = <int, String>{};
  final usedNames = <String>{};
  var imageIndex = 0;
  var videoIndex = 0;
  String? firstVideoBase;
  final videoBaseBySource = <String, String>{};

  for (final media in resolved.items) {
    final isImage = media.kind == MediaKind.image;
    if (isImage) {
      imageIndex += 1;
    } else {
      videoIndex += 1;
    }

    final extension = _extensionFor(media, media.direct);
    var fileName = _fileNameFor(
      templates,
      context,
      media,
      isImage ? imageIndex : videoIndex,
      extension,
    );
    if (media.kind == MediaKind.audio) {
      final sourceBase = media.extractFromBase != null
          ? videoBaseBySource[media.extractFromBase!]
          : null;
      final base = sourceBase ?? firstVideoBase;
      if (base != null && base.isNotEmpty) {
        const suffix = '_音频';
        final maxBase = maxFileBaseBytes - byteLength(extension);
        final trimmedBase = truncateUtf8(base, maxBase - byteLength(suffix));
        fileName = '$trimmedBase$suffix$extension';
      }
    }

    fileName = _dedupeFileName(fileName, usedNames);

    if (media.kind != MediaKind.image && media.kind != MediaKind.audio) {
      final base = _dropExtension(fileName, extension);
      firstVideoBase ??= base;
      videoBaseBySource.putIfAbsent(media.fileNameBase, () => base);
    }

    names[media.index] = fileName;
  }

  final firstItem = resolved.items.isEmpty ? null : resolved.items.first;
  final archiveBase = resolved.kind == 'images' && firstItem != null
      ? _nonEmptyOrNull(
          renderFileNameBase(
            templates.images,
            _namingFields(context, firstItem, null),
          ),
        )
      : null;

  var coverFileName = resolved.cover != null && resolved.cover!.isNotEmpty
      ? resolved.kind == 'images' && firstItem != null
            ? _imageCoverName(templates, context, firstItem, resolved.cover!)
            : _coverNameFor(context, resolved)
      : null;
  if (coverFileName != null) {
    coverFileName = _dedupeFileName(coverFileName, usedNames);
  }

  return NamedMediaAssets(
    names: names,
    archiveBase: archiveBase,
    coverFileName: coverFileName,
  );
}

String? _nonEmptyOrNull(String value) => value.isEmpty ? null : value;

String? _imageCoverName(
  FileNameTemplates templates,
  _NamingContext context,
  MediaSource firstItem,
  String coverUrl,
) {
  final extension = _imageExtension(coverUrl);
  final maxBase = maxFileBaseBytes - byteLength('_封面') - byteLength(extension);
  final base = renderFileNameBase(
    templates.images,
    _namingFields(context, firstItem, null),
    maxBytes: maxBase,
  );
  if (base.isEmpty) return null;
  return '${base}_封面$extension';
}

String? _coverNameFor(_NamingContext context, ResolvedMedia resolved) {
  final cover = resolved.cover;
  if (cover == null || cover.isEmpty) return null;
  MediaSource? source;
  for (final media in resolved.items) {
    if (media.kind == MediaKind.video) {
      source = media;
      break;
    }
  }
  source ??= resolved.items.isEmpty ? null : resolved.items.first;
  if (source == null) return null;
  final extension = _imageExtension(cover);
  final base = renderCoverFileNameBase(
    _namingFields(context, source, 1),
    maxBytes: maxFileBaseBytes - byteLength('_封面') - byteLength(extension),
  );
  if (base.isEmpty) return null;
  return '${base}_封面$extension';
}

String? nameCoverFileName(ResolvedMedia resolved, {DateTime? now}) {
  if (resolved.kind == 'images' ||
      resolved.cover == null ||
      resolved.cover!.isEmpty) {
    return null;
  }
  final current = now ?? DateTime.now();
  final context = _NamingContext(
    now: dateTimeParts(current.millisecondsSinceEpoch),
    published: resolved.publishedAt != null && resolved.publishedAt != 0
        ? dateTimeParts(resolved.publishedAt!)
        : null,
    platform: platformLabel(resolved.platform),
    kind: kindLabel(resolved.kind),
    title: resolved.title,
    author: resolved.author,
  );
  return _coverNameFor(context, resolved);
}
