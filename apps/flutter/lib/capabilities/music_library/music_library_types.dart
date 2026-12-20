import 'dart:typed_data';

/// 读取本机音频的权限状态。音频权限只有授予 / 未授予两种。
enum MusicLibraryPermission { granted, denied }

/// 一条本机音频（系统媒体库或指定文件夹扫描结果）。
class LocalMusicItem {
  const LocalMusicItem({
    required this.id,
    required this.uri,
    required this.title,
    this.artist,
    this.album,
    this.duration = Duration.zero,
    this.modifiedAt,
    this.folder = '',
    this.filePath,
    this.sizeBytes = 0,
  });

  final String id;

  /// 播放地址（`content://`）。
  final String uri;

  final String title;
  final String? artist;
  final String? album;
  final Duration duration;
  final DateTime? modifiedAt;

  /// 所在文件夹（相对展示名，例如 `Music/周杰伦`）；不暴露完整绝对路径。
  final String folder;

  /// 仅用于让同一文件与已下载音频共享续播进度与最近播放；不直接用于展示。
  final String? filePath;

  final int sizeBytes;

  String get displayTitle {
    final value = title.trim();
    return value.isEmpty ? '未命名音频' : value;
  }

  String? get displayArtist {
    final value = artist?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  String get displayFolder {
    final value = folder.trim();
    return value.isEmpty ? '内部存储' : value;
  }

  factory LocalMusicItem.fromMap(Map<Object?, Object?> map) {
    final id = '${map['id'] ?? ''}';
    final uri = '${map['uri'] ?? ''}';
    if (id.isEmpty || uri.isEmpty) {
      throw const FormatException('缺少音频标识或地址');
    }
    final modifiedSeconds = (map['modifiedAt'] as num?)?.toInt() ?? 0;
    final durationMs = (map['durationMs'] as num?)?.toInt() ?? 0;
    String? text(Object? raw) {
      final value = '${raw ?? ''}'.trim();
      return value.isEmpty ? null : value;
    }

    return LocalMusicItem(
      id: id,
      uri: uri,
      title: '${map['title'] ?? ''}',
      artist: text(map['artist']),
      album: text(map['album']),
      duration: Duration(milliseconds: durationMs < 0 ? 0 : durationMs),
      modifiedAt: modifiedSeconds > 0
          ? DateTime.fromMillisecondsSinceEpoch(
              modifiedSeconds * 1000,
              isUtc: true,
            ).toLocal()
          : null,
      folder: '${map['folder'] ?? ''}',
      filePath: text(map['filePath']),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  factory LocalMusicItem.fromJson(Map<String, dynamic> json) {
    final durationMs = json['durationMs'];
    final modifiedMs = json['modifiedAtMs'];
    return LocalMusicItem(
      id: '${json['id'] ?? ''}',
      uri: '${json['uri'] ?? ''}',
      title: '${json['title'] ?? ''}',
      artist: json['artist'] is String ? json['artist'] as String : null,
      album: json['album'] is String ? json['album'] as String : null,
      duration: Duration(
        milliseconds: durationMs is num && durationMs > 0
            ? durationMs.toInt()
            : 0,
      ),
      modifiedAt: modifiedMs is num && modifiedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(modifiedMs.toInt())
          : null,
      folder: '${json['folder'] ?? ''}',
      filePath: json['filePath'] is String ? json['filePath'] as String : null,
      sizeBytes: json['sizeBytes'] is num
          ? (json['sizeBytes'] as num).toInt()
          : 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'uri': uri,
    'title': title,
    if (displayArtist != null) 'artist': artist,
    if ((album ?? '').trim().isNotEmpty) 'album': album,
    'durationMs': duration.inMilliseconds,
    if (modifiedAt != null) 'modifiedAtMs': modifiedAt!.millisecondsSinceEpoch,
    'folder': folder,
    if ((filePath ?? '').trim().isNotEmpty) 'filePath': filePath,
    'sizeBytes': sizeBytes,
  };
}

/// 用户授权扫描的一个文件夹（SAF 目录树 URI + 展示名）。
class MusicFolder {
  const MusicFolder({required this.uri, required this.name});

  final String uri;
  final String name;

  factory MusicFolder.fromMap(Map<Object?, Object?> map) {
    final uri = '${map['uri'] ?? ''}';
    if (uri.isEmpty) throw const FormatException('缺少文件夹地址');
    final rawName = '${map['name'] ?? ''}'.trim();
    return MusicFolder(uri: uri, name: rawName.isEmpty ? '文件夹' : rawName);
  }

  factory MusicFolder.fromJson(Map<String, dynamic> json) {
    final uri = '${json['uri'] ?? ''}';
    if (uri.isEmpty) throw const FormatException('缺少文件夹地址');
    final rawName = '${json['name'] ?? ''}'.trim();
    return MusicFolder(uri: uri, name: rawName.isEmpty ? '文件夹' : rawName);
  }

  Map<String, dynamic> toJson() => {'uri': uri, 'name': name};
}

/// 本机音乐库平台能力：权限、扫描、文件夹授权与内嵌封面。
abstract interface class MusicLibrary {
  bool get supported;

  Future<MusicLibraryPermission> permissionStatus();

  Future<MusicLibraryPermission> requestPermission();

  Future<void> openSettings();

  /// 读取系统媒体库里的全部音频（不做过滤）。
  Future<List<LocalMusicItem>> listAllMusic();

  /// 递归扫描已授权文件夹里的音频。
  Future<List<LocalMusicItem>> listMusicInFolders(List<String> treeUris);

  /// 打开系统文件夹选择器并持久保留只读授权；取消返回 null。
  Future<MusicFolder?> pickFolder();

  /// 释放某个文件夹的持久授权；不删除任何文件。
  Future<void> releaseFolder(String treeUri);

  /// 读取音频内嵌封面（压缩后的图片字节）；没有封面返回 null。
  Future<Uint8List?> loadArtwork(String uri);
}
