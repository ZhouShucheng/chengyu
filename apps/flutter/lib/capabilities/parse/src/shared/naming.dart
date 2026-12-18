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
  final base = renderFileNameBase(
    template,
    _namingFields(context, media, index),
  );
  final cleaned = truncateUtf8(
    base.isNotEmpty ? base : media.fileNameBase,
    maxFileBaseBytes - extension.length,
  );
  return '${cleaned.isNotEmpty ? cleaned : media.fileNameBase}$extension';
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
        fileName =
            '${truncateUtf8('${base}_音频', maxFileBaseBytes - extension.length)}$extension';
      }
    } else if (media.kind != MediaKind.image) {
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

  final coverFileName = resolved.cover != null && resolved.cover!.isNotEmpty
      ? resolved.kind == 'images' && archiveBase != null
            ? '${truncateUtf8('${archiveBase}_封面', maxFileBaseBytes - _imageExtension(resolved.cover).length)}${_imageExtension(resolved.cover)}'
            : _coverNameFor(context, resolved)
      : null;

  return NamedMediaAssets(
    names: names,
    archiveBase: archiveBase,
    coverFileName: coverFileName,
  );
}

String? _nonEmptyOrNull(String value) => value.isEmpty ? null : value;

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
  final base = renderCoverFileNameBase(_namingFields(context, source, 1));
  if (base.isEmpty) return null;
  final extension = _imageExtension(cover);
  return '${truncateUtf8('${base}_封面', maxFileBaseBytes - extension.length)}$extension';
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
