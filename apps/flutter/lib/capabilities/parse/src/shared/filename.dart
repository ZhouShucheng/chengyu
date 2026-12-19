import '../models.dart';

const List<String> fileNameTokens = [
  'title',
  'author',
  'platform',
  'kind',
  'index',
  'label',
  'resolution',
  'date',
  'time',
  'pubdate',
  'pubtime',
];

class FileNameTemplates {
  const FileNameTemplates({
    required this.video,
    required this.images,
    required this.live,
  });

  final String video;
  final String images;
  final String live;

  FileNameTemplates copyWith({String? video, String? images, String? live}) =>
      FileNameTemplates(
        video: video ?? this.video,
        images: images ?? this.images,
        live: live ?? this.live,
      );

  Map<String, String> toJson() => {
    'video': video,
    'images': images,
    'live': live,
  };
}

const FileNameTemplates defaultFileNameTemplates = FileNameTemplates(
  video: '{platform}_{author}_{title}_{pubdate}_{resolution}',
  images: '{platform}_{author}_{title}_{pubdate}_{resolution}_{index}',
  live: '{platform}_{author}_{title}_{pubdate}_{resolution}_live{index}',
);

const String coverFileTemplate = '{platform}_{author}_{title}_{pubdate}_封面';
const int maxTemplateLength = 200;
const int maxFileBaseBytes = 200;

final RegExp _tokenRe = RegExp(r'\{([^{}]*)\}');
final RegExp _illegalChars = RegExp(r'[\\/:*?"<>|]');

String _stripControl(String value) {
  final buffer = StringBuffer();
  for (final code in value.runes) {
    if (code >= 0x20 && code != 0x7f) buffer.writeCharCode(code);
  }
  return buffer.toString();
}

class FileNameFields {
  const FileNameFields({
    required this.title,
    required this.platform,
    required this.kind,
    this.author,
    this.index,
    this.label,
    this.resolution,
    this.date,
    this.time,
    this.pubdate,
    this.pubtime,
  });

  final String title;
  final String? author;
  final String platform;
  final String kind;
  final int? index;
  final String? label;
  final String? resolution;
  final String? date;
  final String? time;
  final String? pubdate;
  final String? pubtime;

  FileNameFields copyWith({
    String? title,
    String? author,
    String? platform,
    String? kind,
    int? index,
    String? label,
    String? resolution,
    String? date,
    String? time,
    String? pubdate,
    String? pubtime,
  }) => FileNameFields(
    title: title ?? this.title,
    author: author ?? this.author,
    platform: platform ?? this.platform,
    kind: kind ?? this.kind,
    index: index ?? this.index,
    label: label ?? this.label,
    resolution: resolution ?? this.resolution,
    date: date ?? this.date,
    time: time ?? this.time,
    pubdate: pubdate ?? this.pubdate,
    pubtime: pubtime ?? this.pubtime,
  );
}

String _formatNumber(int? value) => value != null && value > 0 ? '$value' : '';

String _sanitizeBase(String value) {
  return _stripControl(value)
      .replaceAll(_illegalChars, ' ')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s._-]+|[\s._-]+$'), '');
}

String _sanitizePart(String value) {
  return _stripControl(value)
      .replaceAll(_illegalChars, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

FileNameTemplates validateFileNameTemplates(Object? input) {
  if (input == null) {
    return defaultFileNameTemplates;
  }
  if (input is! Map) {
    throw const ParseAppError('INVALID_TEMPLATE', '文件名模板格式不正确', 400);
  }
  final result = <String, String>{
    'video': defaultFileNameTemplates.video,
    'images': defaultFileNameTemplates.images,
    'live': defaultFileNameTemplates.live,
  };
  for (final key in const ['video', 'images', 'live']) {
    if (!input.containsKey(key)) continue;
    final value = input[key];
    if (value is! String) {
      throw const ParseAppError('INVALID_TEMPLATE', '文件名模板必须是文本', 400);
    }
    result[key] = validateTemplateString(value);
  }
  return FileNameTemplates(
    video: result['video']!,
    images: result['images']!,
    live: result['live']!,
  );
}

String validateTemplateString(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    throw const ParseAppError('INVALID_TEMPLATE', '文件名模板不能为空', 400);
  }
  if (trimmed.length > maxTemplateLength) {
    throw const ParseAppError(
      'INVALID_TEMPLATE',
      '文件名模板不能超过 $maxTemplateLength 个字符',
      400,
    );
  }

  var unknown = '';
  for (final match in _tokenRe.allMatches(trimmed)) {
    final name = match.group(1) ?? '';
    if (!fileNameTokens.contains(name)) unknown = name;
  }
  final leftover = trimmed.replaceAll(_tokenRe, '');
  if (unknown.isNotEmpty || leftover.contains('{') || leftover.contains('}')) {
    throw ParseAppError(
      'INVALID_TEMPLATE',
      '文件名模板里有不支持的字段${unknown.isNotEmpty ? ' {$unknown}' : ''}',
      400,
    );
  }
  return trimmed;
}

String _tokenValue(FileNameFields fields, String token) {
  return switch (token) {
    'title' => fields.title,
    'author' => fields.author ?? '',
    'platform' => fields.platform,
    'kind' => fields.kind,
    'index' => _formatNumber(fields.index),
    'label' => fields.label ?? '',
    'resolution' => fields.resolution ?? '',
    'date' => fields.date ?? '',
    'time' => fields.time ?? '',
    'pubdate' => fields.pubdate ?? '',
    'pubtime' => fields.pubtime ?? '',
    _ => '',
  };
}

String _renderRaw(String template, FileNameFields fields) {
  return template.replaceAllMapped(
    _tokenRe,
    (match) => _tokenValue(fields, match.group(1) ?? ''),
  );
}

int byteLength(String value) {
  var bytes = 0;
  for (final code in value.runes) {
    if (code <= 0x7f) {
      bytes += 1;
    } else if (code <= 0x7ff) {
      bytes += 2;
    } else if (code <= 0xffff) {
      bytes += 3;
    } else {
      bytes += 4;
    }
  }
  return bytes;
}

String truncateUtf8(String value, int maxBytes) {
  if (maxBytes <= 0) return '';
  if (byteLength(value) <= maxBytes) return value;
  var used = 0;
  final result = StringBuffer();
  for (final code in value.runes) {
    final size = code <= 0x7f
        ? 1
        : code <= 0x7ff
        ? 2
        : code <= 0xffff
        ? 3
        : 4;
    if (used + size > maxBytes) break;
    used += size;
    result.writeCharCode(code);
  }
  return result.toString();
}

FileNameFields _cleanFields(FileNameFields fields) {
  return FileNameFields(
    title: _sanitizePart(fields.title),
    author: _sanitizePart(fields.author ?? ''),
    platform: _sanitizePart(fields.platform),
    kind: _sanitizePart(fields.kind),
    index: fields.index,
    label: _sanitizePart(fields.label ?? ''),
    resolution: _sanitizePart(fields.resolution ?? ''),
    date: fields.date,
    time: fields.time,
    pubdate: fields.pubdate,
    pubtime: fields.pubtime,
  );
}

String renderFileNameBase(
  String template,
  FileNameFields input, {
  int maxBytes = maxFileBaseBytes,
}) {
  final fields = _cleanFields(input);
  final full = _sanitizeBase(_renderRaw(template, fields));
  if (byteLength(full) <= maxBytes) return full;

  final slots = RegExp(r'\{title\}').allMatches(template).length;
  if (slots > 0) {
    final withoutTitle = _sanitizeBase(
      _renderRaw(template, fields.copyWith(title: '')),
    );
    var available = maxBytes - byteLength(withoutTitle);
    while (available > 0) {
      final truncatedTitle = truncateUtf8(fields.title, available ~/ slots);
      final candidate = _sanitizeBase(
        _renderRaw(template, fields.copyWith(title: truncatedTitle)),
      );
      final bytes = byteLength(candidate);
      if (candidate.isNotEmpty && bytes <= maxBytes) {
        return candidate;
      }
      final excess = bytes - maxBytes;
      available -= excess > 0 ? excess : 1;
    }
  }

  return truncateUtf8(full, maxBytes);
}

String renderCoverFileNameBase(
  FileNameFields fields, {
  int maxBytes = maxFileBaseBytes - 7,
}) {
  final template = coverFileTemplate.replaceFirst('_封面', '');
  return renderFileNameBase(template, fields, maxBytes: maxBytes);
}

({String date, String time}) dateTimeParts(int timestamp) {
  final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
  String pad(int value) => value.toString().padLeft(2, '0');
  return (
    date: '${date.year}${pad(date.month)}${pad(date.day)}',
    time: '${pad(date.hour)}${pad(date.minute)}${pad(date.second)}',
  );
}
