import 'dart:typed_data';

/// 主题包携带的资源；文件名相对主题目录，字节在导入 / 启动时读入。
///
/// 主题包只允许字体、背景、预览图、图标位图与安全 SVG；不能执行代码，也不能放
/// 任意可渲染的 HTML。Web 端没有应用目录时资源只在当前会话有效。
class ThemeResources {
  const ThemeResources({
    this.fontFile,
    this.fontBytes,
    this.backgroundFile,
    this.backgroundBytes,
    this.backgroundSvgBytes,
    this.previewFile,
    this.previewBytes,
    this.previewSvgBytes,
    this.iconFiles = const <String, String>{},
    this.iconBytes = const <String, Uint8List>{},
    this.iconSvgBytes = const <String, Uint8List>{},
  });

  final String? fontFile;
  final Uint8List? fontBytes;
  final String? backgroundFile;
  final Uint8List? backgroundBytes;

  /// `backgrounds/*.svg` 的字节；与位图分开，便于选择渲染路径。
  final Uint8List? backgroundSvgBytes;
  final String? previewFile;
  final Uint8List? previewBytes;

  /// `preview.svg` 的字节；与位图分开，便于选择渲染路径。
  final Uint8List? previewSvgBytes;
  final Map<String, String> iconFiles;
  final Map<String, Uint8List> iconBytes;

  /// `icons/<name>.svg` 的字节；与 [iconBytes] 分开，便于选择渲染路径。
  final Map<String, Uint8List> iconSvgBytes;

  bool get isEmpty =>
      fontBytes == null &&
      backgroundBytes == null &&
      backgroundSvgBytes == null &&
      previewBytes == null &&
      previewSvgBytes == null &&
      iconBytes.isEmpty &&
      iconSvgBytes.isEmpty;

  /// 持久化 / 导出只写文件名；字节从主题目录重新读取。
  Map<String, Object> toJson() {
    final json = <String, Object>{};
    if (fontFile != null) json['font'] = fontFile!;
    if (backgroundFile != null) json['background'] = backgroundFile!;
    if (previewFile != null) json['preview'] = previewFile!;
    if (iconFiles.isNotEmpty) json['iconFiles'] = iconFiles;
    return json;
  }

  /// 从 `themes.json` 或 `theme.json` 读取文件名；不读字节。
  static ThemeResources fromJson(Object? raw) {
    if (raw is! Map) return const ThemeResources();
    String? name(Object? value) {
      if (value is! String) return null;
      final text = value.trim();
      return _safeRelative(text);
    }

    final icons = <String, String>{};
    final rawIcons = raw['iconFiles'] ?? raw['icons'];
    if (rawIcons is Map) {
      rawIcons.forEach((key, value) {
        final path = name(value);
        if (path == null) return;
        // icons 映射同时可能是「角色 → Material 名字」，只接受看起来像路径的值。
        if (!path.contains('/')) return;
        icons['$key'] = path;
      });
    }
    return ThemeResources(
      fontFile: name(raw['font']),
      backgroundFile: name(raw['background']),
      previewFile: name(raw['preview']),
      iconFiles: icons,
    );
  }

  ThemeResources withBytes({
    Uint8List? font,
    Uint8List? background,
    Uint8List? backgroundSvg,
    Uint8List? preview,
    Uint8List? previewSvg,
    Map<String, Uint8List>? icons,
    Map<String, Uint8List>? svgIcons,
  }) => ThemeResources(
    fontFile: fontFile,
    fontBytes: font,
    backgroundFile: backgroundFile,
    backgroundBytes: background,
    backgroundSvgBytes: backgroundSvg ?? backgroundSvgBytes,
    previewFile: previewFile,
    previewBytes: preview,
    previewSvgBytes: previewSvg ?? previewSvgBytes,
    iconFiles: iconFiles,
    iconBytes: icons ?? iconBytes,
    iconSvgBytes: svgIcons ?? iconSvgBytes,
  );

  static String? _safeRelative(String value) {
    if (value.isEmpty || value.startsWith('/') || value.contains('\\')) {
      return null;
    }
    final segments = value.split('/');
    if (segments.any((segment) => segment.isEmpty || segment == '..')) {
      return null;
    }
    return value;
  }
}
