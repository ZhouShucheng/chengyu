import 'dart:typed_data';

/// 读取本机视频的权限状态。Android 14+ 允许“仅选中的视频”部分授权。
enum VideoLibraryPermission { granted, limited, denied }

/// 一条系统媒体库里的本地视频。
class LocalVideoItem {
  const LocalVideoItem({
    required this.id,
    required this.uri,
    required this.name,
    required this.duration,
    required this.sizeBytes,
    required this.width,
    required this.height,
    required this.modifiedAt,
    required this.folder,
  });

  final String id;
  final String uri;
  final String name;
  final Duration duration;
  final int sizeBytes;
  final int width;
  final int height;
  final DateTime modifiedAt;

  /// 相对目录（例如 `Download/chengyu/`），不暴露绝对路径。
  final String folder;

  String get title {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  factory LocalVideoItem.fromMap(Map<Object?, Object?> map) {
    final id = '${map['id'] ?? ''}';
    final uri = '${map['uri'] ?? ''}';
    if (id.isEmpty || uri.isEmpty) {
      throw const FormatException('缺少视频标识或地址');
    }
    final modifiedSeconds = (map['modifiedAt'] as num?)?.toInt() ?? 0;
    return LocalVideoItem(
      id: id,
      uri: uri,
      name: '${map['name'] ?? '未命名视频'}',
      duration: Duration(
        milliseconds: (map['durationMs'] as num?)?.toInt() ?? 0,
      ),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      modifiedAt: DateTime.fromMillisecondsSinceEpoch(
        modifiedSeconds * 1000,
        isUtc: true,
      ).toLocal(),
      folder: '${map['folder'] ?? ''}',
    );
  }
}

/// 本地视频库平台能力：权限、扫描、缩略图。
abstract interface class VideoLibrary {
  bool get supported;

  Future<VideoLibraryPermission> permissionStatus();

  Future<VideoLibraryPermission> requestPermission();

  Future<void> openSettings();

  Future<List<LocalVideoItem>> listVideos();

  Future<Uint8List?> loadThumbnail(
    String uri, {
    int width = 320,
    int height = 320,
  });
}
