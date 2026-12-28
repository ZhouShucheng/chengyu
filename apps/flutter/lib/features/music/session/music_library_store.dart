import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_library/music_library.dart';

/// 本地音乐来源模式：全部音乐（系统媒体库）或指定文件夹（SAF 目录树）。
enum MusicLibraryMode { all, folders }

/// 本地音乐配置与扫描缓存快照。
class MusicLibraryData {
  const MusicLibraryData({
    this.mode = MusicLibraryMode.all,
    this.artistFolder,
    this.albumFolder,
    this.folders = const [],
    this.askedAudioPermission = false,
    this.allItems = const [],
    this.folderItems = const [],
  });

  /// 歌曲列表用的来源。
  final MusicLibraryMode mode;

  /// 艺术家视图选中的来源文件夹 uri；`null` 表示「全部音乐」。
  ///
  /// 艺术家 / 专辑各记自己的来源，互不影响（也不影响歌曲列表的 [mode]）。
  final String? artistFolder;

  /// 专辑视图选中的来源文件夹 uri；`null` 表示「全部音乐」。
  final String? albumFolder;
  final List<MusicFolder> folders;
  final bool askedAudioPermission;
  final List<LocalMusicItem> allItems;
  final List<LocalMusicItem> folderItems;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'mode': mode.name,
    'artistFolder': artistFolder,
    'albumFolder': albumFolder,
    'folders': [for (final folder in folders) folder.toJson()],
    'askedAudioPermission': askedAudioPermission,
    'allItems': [for (final item in allItems) item.toJson()],
    'folderItems': [for (final item in folderItems) item.toJson()],
  };

  static List<LocalMusicItem> _parseItems(Object? raw) {
    if (raw is! List) return const [];
    final items = <LocalMusicItem>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        items.add(LocalMusicItem.fromJson(entry.cast<String, dynamic>()));
      } catch (_) {
        // 跳过损坏缓存
      }
    }
    return items;
  }

  static MusicLibraryData? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final mode = raw['mode'] == MusicLibraryMode.folders.name
        ? MusicLibraryMode.folders
        : MusicLibraryMode.all;
    String? parseFolder(Object? value) {
      final text = '${value ?? ''}'.trim();
      return text.isEmpty ? null : text;
    }

    final folders = <MusicFolder>[];
    final rawFolders = raw['folders'];
    if (rawFolders is List) {
      for (final entry in rawFolders) {
        if (entry is! Map) continue;
        try {
          folders.add(MusicFolder.fromJson(entry.cast<String, dynamic>()));
        } catch (_) {
          // 跳过损坏文件夹
        }
      }
    }
    return MusicLibraryData(
      mode: mode,
      artistFolder: parseFolder(raw['artistFolder']),
      albumFolder: parseFolder(raw['albumFolder']),
      folders: List.unmodifiable(folders),
      askedAudioPermission: raw['askedAudioPermission'] == true,
      allItems: List.unmodifiable(_parseItems(raw['allItems'])),
      folderItems: List.unmodifiable(_parseItems(raw['folderItems'])),
    );
  }
}

/// 本地音乐配置与缓存存储。
abstract interface class MusicLibraryStore {
  Future<MusicLibraryData?> load();

  Future<void> save(MusicLibraryData data);
}

/// `<support>/music-library.json`：只保存在本机，读写失败静默降级。
class JsonMusicLibraryStore implements MusicLibraryStore {
  JsonMusicLibraryStore({AppFiles? files}) : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-library.json';

  @override
  Future<MusicLibraryData?> load() async {
    try {
      final raw = await _files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return null;
      return MusicLibraryData.tryParse(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(MusicLibraryData data) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(data.toJson()));
    } catch (_) {
      // 写入失败不阻塞扫描与播放
    }
  }
}

/// 测试 / 无文件系统环境使用的内存实现。
class MemoryMusicLibraryStore implements MusicLibraryStore {
  MusicLibraryData? data;

  MemoryMusicLibraryStore([this.data]);

  @override
  Future<MusicLibraryData?> load() async => data;

  @override
  Future<void> save(MusicLibraryData data) async {
    this.data = data;
  }
}
