import 'package:flutter/services.dart';

import '../../../capabilities/files/app_files.dart';

/// 已导入的字幕字体。
class VideoSubtitleFont {
  const VideoSubtitleFont({
    required this.family,
    required this.label,
    required this.path,
    required this.fileName,
  });

  final String family;
  final String label;
  final String path;
  final String fileName;

  @override
  bool operator ==(Object other) =>
      other is VideoSubtitleFont &&
      other.family == family &&
      other.path == path;

  @override
  int get hashCode => Object.hash(family, path);
}

final Set<String> _loadedSubtitleFonts = <String>{};
const int _maxFontBytes = 20 * 1024 * 1024;

String _fontStem(String name) {
  final base = name.replaceAll('\\', '/').split('/').last.trim();
  final dot = base.lastIndexOf('.');
  final stem = dot > 0 ? base.substring(0, dot) : base;
  final cleaned = stem.replaceAll(
    RegExp(r'[^A-Za-z0-9_\-\u4e00-\u9fff]+'),
    '_',
  );
  return cleaned.isEmpty ? 'font' : cleaned;
}

bool _isFontName(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.ttf') || lower.endsWith('.otf');
}

bool _looksLikeFont(List<int> bytes) {
  if (bytes.length < 12) return false;
  final b0 = bytes[0];
  final b1 = bytes[1];
  final b2 = bytes[2];
  final b3 = bytes[3];
  if (b0 == 0 && b1 == 1 && b2 == 0 && b3 == 0) return true; // TrueType
  if (b0 == 0x4F && b1 == 0x54 && b2 == 0x54 && b3 == 0x4F) return true; // OTTO
  if (b0 == 0x74 && b1 == 0x72 && b2 == 0x75 && b3 == 0x65) return true; // true
  return false;
}

/// 字幕字体库：把导入的 `.ttf/.otf` 复制到应用私有目录并用 [FontLoader] 运行时加载。
class VideoFontLibrary {
  VideoFontLibrary(this.files);

  final AppFiles files;

  Future<String> _dir() async =>
      '${await files.supportDir()}/video-subtitle-fonts';

  Future<List<VideoSubtitleFont>> listFonts() async {
    try {
      final store = files;
      if (store is! BinaryAppFiles) return const [];
      final dir = await _dir();
      final names = await (store as BinaryAppFiles).listFiles(dir);
      final result = <VideoSubtitleFont>[];
      for (final name in names) {
        if (!_isFontName(name)) continue;
        final stem = _fontStem(name);
        result.add(
          VideoSubtitleFont(
            family: 'video_sub_$stem',
            label: stem,
            path: '$dir/$name',
            fileName: name,
          ),
        );
      }
      result.sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );
      return result;
    } catch (_) {
      return const [];
    }
  }

  /// 选择一个或多个字体文件（可多选模拟字体文件夹导入）并复制、加载。
  Future<List<VideoSubtitleFont>> importFonts() async {
    final picker = files;
    if (picker is! MultiFilePicker) return const [];
    List<PickedFile> picked;
    try {
      picked = await (picker as MultiFilePicker).pickFiles();
    } catch (_) {
      return const [];
    }
    final imported = <VideoSubtitleFont>[];
    for (final entry in picked) {
      if (entry.error != null) continue;
      final bytes = entry.bytes;
      if (bytes == null || !_isFontName(entry.name)) continue;
      final font = await storeFontBytes(entry.name, bytes);
      if (font != null) imported.add(font);
    }
    return imported;
  }

  /// 写入单个字体字节并尝试运行时加载（供导入与固定样本测试使用）。
  Future<VideoSubtitleFont?> storeFontBytes(
    String name,
    List<int> bytes,
  ) async {
    try {
      if (!_isFontName(name) ||
          bytes.isEmpty ||
          bytes.length > _maxFontBytes ||
          !_looksLikeFont(bytes)) {
        return null;
      }
      final dir = await _dir();
      if (dir.trim().isEmpty) return null;
      final dot = name.lastIndexOf('.');
      final ext = dot >= 0 ? name.substring(dot).toLowerCase() : '.ttf';
      final stem = _fontStem(name);
      // 文件名直接使用清洗后的字体名，listFonts 才能还原出相同 family。
      final fileName = '$stem$ext';
      final path = '$dir/$fileName';
      await files.writeBytes(path, bytes);
      final font = VideoSubtitleFont(
        family: 'video_sub_$stem',
        label: stem,
        path: path,
        fileName: fileName,
      );
      // 同名文件重新导入时重新注册字体，避免复用旧的已加载缓存。
      _loadedSubtitleFonts.remove(font.family);
      await loadFont(font);
      return font;
    } catch (_) {
      return null;
    }
  }

  Future<void> loadFont(VideoSubtitleFont font) async {
    if (_loadedSubtitleFonts.contains(font.family)) return;
    try {
      final store = files;
      if (store is! BinaryAppFiles) return;
      final bytes = await (store as BinaryAppFiles).readBytes(font.path);
      if (bytes == null || bytes.isEmpty) return;
      final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
      final loader = FontLoader(font.family)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(data)));
      await loader.load();
      _loadedSubtitleFonts.add(font.family);
    } catch (_) {
      // 字体损坏或不支持时保持默认字体，不影响字幕显示
    }
  }

  Future<void> deleteFont(VideoSubtitleFont font) async {
    _loadedSubtitleFonts.remove(font.family);
    try {
      await files.deleteFile(font.path);
    } catch (_) {
      // 删除失败时保留文件，交由界面提示
    }
  }

  /// 启动 / 播放时按家庭名恢复上次选中的字体。
  Future<void> ensureFamilyLoaded(String family) async {
    final target = family.trim();
    if (target.isEmpty || _loadedSubtitleFonts.contains(target)) return;
    final fonts = await listFonts();
    for (final font in fonts) {
      if (font.family == target) {
        await loadFont(font);
        return;
      }
    }
  }
}
