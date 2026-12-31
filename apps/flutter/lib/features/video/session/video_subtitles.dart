import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/files/text_decoding.dart';
import 'video_models.dart';

/// 选择并写入本机字幕文件后的挂载信息。
class MountedSubtitleFile {
  const MountedSubtitleFile({
    required this.path,
    required this.label,
    required this.language,
    required this.mimeType,
    this.text = '',
    this.detectedEncoding = '',
  });

  final String path;
  final String label;
  final String language;
  final String mimeType;

  /// 解码后的字幕文本（用于时间轴校准 / 外挂字幕渲染）。
  final String text;
  final String detectedEncoding;
}

const Map<String, String> _subtitleMimeTypes = {
  '.srt': 'application/x-subrip',
  '.ass': 'text/x-ssa',
  '.ssa': 'text/x-ssa',
  '.vtt': 'text/vtt',
  '.ttml': 'application/ttml+xml',
  '.xml': 'application/ttml+xml',
};

const int _maxSubtitleBytes = 8 * 1024 * 1024;

String? subtitleMimeTypeForName(String name) {
  final lower = name.toLowerCase();
  for (final entry in _subtitleMimeTypes.entries) {
    if (lower.endsWith(entry.key)) return entry.value;
  }
  return null;
}

String _subtitleBaseLabel(String name) {
  final slash = name.lastIndexOf(RegExp(r'[/\\]'));
  final base = slash >= 0 ? name.substring(slash + 1) : name;
  final dot = base.lastIndexOf('.');
  final stem = dot > 0 ? base.substring(0, dot) : base;
  final trimmed = stem.trim();
  return trimmed.isEmpty ? '外挂字幕' : trimmed;
}

String _safeFileToken(String value) {
  final cleaned = value.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  if (cleaned.isEmpty) return 'subtitle';
  return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
}

/// 让用户选择一个本机字幕文件（SRT / ASS / SSA / VTT / TTML）并复制到应用私有目录。
///
/// 取消、平台不支持或文件不可用时都返回 null，不抛出异常。
Future<MountedSubtitleFile?> pickAndStoreSubtitleFile(AppFiles files) async {
  try {
    if (files is! MultiFilePicker) return null;
    final picked = (files as MultiFilePicker).pickFiles();
    final entries = await picked;
    for (final entry in entries) {
      if (entry.error != null) continue;
      final bytes = entry.bytes;
      if (bytes == null || bytes.isEmpty) continue;
      if (bytes.length > _maxSubtitleBytes) continue;
      final mimeType = subtitleMimeTypeForName(entry.name);
      if (mimeType == null) continue;
      final lower = entry.name.toLowerCase();
      final dot = lower.lastIndexOf('.');
      final ext = dot >= 0 ? lower.substring(dot) : '.srt';
      final safe = _safeFileToken(_subtitleBaseLabel(entry.name));
      final support = await files.supportDir();
      if (support.isEmpty) return null;
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final path = '$support/video-subtitles/$stamp-$safe$ext';
      await files.writeBytes(path, bytes);
      return MountedSubtitleFile(
        path: path,
        label: _subtitleBaseLabel(entry.name),
        language: 'und',
        mimeType: mimeType,
      );
    }
  } catch (_) {
    return null;
  }
  return null;
}

String _encodingWireName(VideoSubtitleEncoding encoding) => switch (encoding) {
  VideoSubtitleEncoding.auto => 'auto',
  VideoSubtitleEncoding.utf8 => 'utf8',
  VideoSubtitleEncoding.utf16Le => 'utf16Le',
  VideoSubtitleEncoding.utf16Be => 'utf16Be',
  VideoSubtitleEncoding.gb18030 => 'gb18030',
  VideoSubtitleEncoding.big5 => 'big5',
  VideoSubtitleEncoding.latin1 => 'latin1',
};

/// 选择本地字幕并按偏好编码探测 / 转写为 UTF-8 后保存，同时返回解码文本。
Future<MountedSubtitleFile?> pickAndStoreSubtitleFileWithEncoding(
  AppFiles files, {
  VideoSubtitleEncoding encoding = VideoSubtitleEncoding.auto,
}) async {
  try {
    if (files is! MultiFilePicker) return null;
    final picked = await (files as MultiFilePicker).pickFiles();
    for (final entry in picked) {
      if (entry.error != null) continue;
      final bytes = entry.bytes;
      if (bytes == null || bytes.isEmpty) continue;
      if (bytes.length > _maxSubtitleBytes) continue;
      final mimeType = subtitleMimeTypeForName(entry.name);
      if (mimeType == null) continue;
      return await storeDecodedSubtitleBytes(
        files,
        name: entry.name,
        bytes: bytes,
        label: _subtitleBaseLabel(entry.name),
        language: 'und',
        mimeType: mimeType,
        encoding: encoding,
      );
    }
  } catch (_) {
    return null;
  }
  return null;
}

/// 把已下载 / 已选择的字幕字节探测编码并写入 `<support>/video-subtitles/`。
Future<MountedSubtitleFile?> storeDecodedSubtitleBytes(
  AppFiles files, {
  required String name,
  required List<int> bytes,
  String? label,
  String language = 'und',
  String? mimeType,
  VideoSubtitleEncoding encoding = VideoSubtitleEncoding.auto,
}) async {
  try {
    if (bytes.isEmpty || bytes.length > _maxSubtitleBytes) return null;
    final resolvedMime = mimeType ?? subtitleMimeTypeForName(name);
    if (resolvedMime == null) return null;
    final decoded = await decodeTextBytes(
      bytes,
      encoding: _encodingWireName(encoding),
    );
    final text = decoded.text.replaceFirst('\uFEFF', '');
    if (text.trim().isEmpty) return null;
    final lower = name.toLowerCase();
    final dot = lower.lastIndexOf('.');
    final ext = dot >= 0 ? lower.substring(dot) : '.srt';
    final safe = _safeFileToken(_subtitleBaseLabel(name));
    final support = await files.supportDir();
    if (support.isEmpty) return null;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = '$support/video-subtitles/$stamp-$safe$ext';
    final utf8Bytes = utf8.encode(text);
    await files.writeBytes(path, utf8Bytes);
    return MountedSubtitleFile(
      path: path,
      label: label?.trim().isNotEmpty == true
          ? label!.trim()
          : _subtitleBaseLabel(name),
      language: language.trim().isEmpty ? 'und' : language.trim(),
      mimeType: resolvedMime,
      text: text,
      detectedEncoding: decoded.encoding,
    );
  } catch (_) {
    return null;
  }
}
