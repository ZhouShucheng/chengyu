import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../capabilities/music_library/music_library.dart';
import 'music_library_store.dart';
import 'music_sources.dart';

/// 本地音乐库状态：来源模式、已授权文件夹、扫描缓存与权限。
///
/// 首页 / 本地音乐页 / 搜索页共用同一个实例（生产环境由 AppShell 持有），
/// 本机持久化模式、文件夹与最近一次扫描缓存；扫描失败保留已有缓存。
class MusicLibraryController extends ChangeNotifier {
  MusicLibraryController({MusicLibrary? library, MusicLibraryStore? store})
    : _library = library ?? createMusicLibrary(),
      _store = store ?? JsonMusicLibraryStore();

  final MusicLibrary _library;
  final MusicLibraryStore _store;

  MusicLibraryMode _mode = MusicLibraryMode.all;
  String? _artistFolder;
  String? _albumFolder;
  List<MusicFolder> _folders = const [];
  List<LocalMusicItem> _items = const [];
  List<LocalMusicItem> _allCache = const [];
  List<LocalMusicItem> _folderCache = const [];
  MusicLibraryPermission _permission = MusicLibraryPermission.denied;
  bool _askedAudioPermission = false;
  bool _loaded = false;
  bool _scanning = false;
  String? _error;
  int _scanToken = 0;
  Future<void>? _loading;
  bool _disposed = false;

  MusicLibrary get library => _library;

  bool get supported => _library.supported;

  MusicLibraryMode get mode => _mode;

  /// 艺术家视图选中的来源文件夹 uri；`null` = 全部音乐。
  String? get artistFolder => _artistFolder;

  /// 专辑视图选中的来源文件夹 uri；`null` = 全部音乐。
  String? get albumFolder => _albumFolder;

  /// 某个来源已缓存的条目（没有来源偏好时用它取数据，不改动当前歌曲列表）。
  List<LocalMusicItem> itemsFor(MusicLibraryMode source) => List.unmodifiable(
    source == MusicLibraryMode.all ? _allCache : _folderCache,
  );

  /// 某个视图要读哪一路缓存：选了文件夹就是文件夹那一路，否则全部音乐。
  MusicLibraryMode sourceFor({required bool artist}) =>
      _viewFolder(artist: artist) == null
      ? MusicLibraryMode.all
      : MusicLibraryMode.folders;

  String? _viewFolder({required bool artist}) =>
      artist ? _artistFolder : _albumFolder;

  /// 某个已添加文件夹（含子目录）里的条目；文件夹已不存在时退回整路缓存。
  ///
  /// 只在文件夹那一路的扫描缓存里筛，不会混入系统媒体库的条目。
  List<LocalMusicItem> itemsInFolder(String uri) {
    final name = _folderName(uri);
    if (name == null) return itemsFor(MusicLibraryMode.folders);
    return List.unmodifiable([
      for (final item in _folderCache)
        if (_isUnderFolder(item.folder, name)) item,
    ]);
  }

  /// 文件夹（含子目录）里的条目数，用于来源列表里的首数。
  int countInFolder(String uri) => itemsInFolder(uri).length;

  String? _folderName(String uri) {
    for (final folder in _folders) {
      if (folder.uri == uri) return folder.name;
    }
    return null;
  }

  /// 扫描结果里的 `folder` 是「根名」或「根名/子目录」，按段匹配避免同名前缀误伤。
  static bool _isUnderFolder(String folder, String root) {
    final value = folder.trim();
    if (value.isEmpty) return false;
    return value == root || value.startsWith('$root/');
  }

  /// 加载 / 移除文件夹后校正：文件夹已经不在了就回落「全部音乐」。
  String? _validFolder(String? uri) {
    if (uri == null) return null;
    return _folderName(uri) == null ? null : uri;
  }

  List<MusicFolder> get folders => List.unmodifiable(_folders);

  List<LocalMusicItem> get items => List.unmodifiable(_items);

  MusicLibraryPermission get permission => _permission;

  bool get askedAudioPermission => _askedAudioPermission;

  bool get loaded => _loaded;

  bool get scanning => _scanning;

  String? get error => _error;

  Future<void> load() {
    if (_loaded) return Future.value();
    final pending = _loading;
    if (pending != null) return pending;
    final future = () async {
      final data = await _store.load();
      if (data != null) {
        _mode = data.mode;
        _folders = List.unmodifiable(data.folders);
        _artistFolder = _validFolder(data.artistFolder);
        _albumFolder = _validFolder(data.albumFolder);
        _askedAudioPermission = data.askedAudioPermission;
        _allCache = List.unmodifiable(data.allItems);
        _folderCache = List.unmodifiable(data.folderItems);
        _items = _mode == MusicLibraryMode.all ? _allCache : _folderCache;
      }
      if (supported) {
        try {
          _permission = await _library.permissionStatus();
        } catch (_) {
          _permission = MusicLibraryPermission.denied;
        }
      }
      _loaded = true;
      _loading = null;
      _notify();
    }();
    _loading = future;
    return future;
  }

  Future<void> refresh() async {
    if (!supported || _disposed) return;
    final token = ++_scanToken;
    _scanning = true;
    _error = null;
    _notify();
    try {
      if (_mode == MusicLibraryMode.all) {
        if (_permission == MusicLibraryPermission.denied) {
          _allCache = const [];
          _items = const [];
        } else {
          final raw = await _library.listAllMusic();
          if (token != _scanToken || _disposed) return;
          final deduped = _dedupe(raw);
          _allCache = deduped;
          _items = deduped;
        }
      } else {
        if (_folders.isEmpty) {
          _folderCache = const [];
          _items = const [];
        } else {
          final raw = await _library.listMusicInFolders([
            for (final folder in _folders) folder.uri,
          ]);
          if (token != _scanToken || _disposed) return;
          final deduped = _dedupe(raw);
          _folderCache = deduped;
          _items = deduped;
        }
      }
      if (token != _scanToken || _disposed) return;
      _scanning = false;
      _error = null;
      await _persist();
      _notify();
    } catch (_) {
      if (token != _scanToken || _disposed) return;
      _scanning = false;
      _error = '扫描本地音乐失败，请稍后重试。';
      _notify();
    }
  }

  /// 只扫某一个来源，不改动其它视图正在用的缓存。
  ///
  /// 艺术家 / 专辑视图各自记来源，所以不能复用 `refresh()`（它跟随 `_mode`）。
  Future<void> refreshSource(MusicLibraryMode source) async {
    if (!supported || _disposed) return;
    final token = ++_scanToken;
    _scanning = true;
    _error = null;
    _notify();
    try {
      final List<LocalMusicItem> scanned;
      if (source == MusicLibraryMode.all) {
        if (_permission == MusicLibraryPermission.denied) {
          scanned = const [];
        } else {
          final raw = await _library.listAllMusic();
          if (token != _scanToken || _disposed) return;
          scanned = _dedupe(raw);
        }
        _allCache = scanned;
        if (_mode == MusicLibraryMode.all) _items = scanned;
      } else {
        if (_folders.isEmpty) {
          scanned = const [];
        } else {
          final raw = await _library.listMusicInFolders([
            for (final folder in _folders) folder.uri,
          ]);
          if (token != _scanToken || _disposed) return;
          scanned = _dedupe(raw);
        }
        _folderCache = scanned;
        if (_mode == MusicLibraryMode.folders) _items = scanned;
      }
      if (token != _scanToken || _disposed) return;
      _scanning = false;
      await _persist();
      _notify();
    } catch (_) {
      if (token != _scanToken || _disposed) return;
      _scanning = false;
      _error = '扫描本地音乐失败，请稍后重试。';
      _notify();
    }
  }

  /// 切换艺术家 / 专辑视图的来源文件夹（`null` = 全部音乐）并持久化。
  Future<void> setViewFolder(String? uri, {required bool artist}) async {
    final current = _viewFolder(artist: artist);
    final next = _validFolder(uri);
    if (current == next) return;
    if (artist) {
      _artistFolder = next;
    } else {
      _albumFolder = next;
    }
    await _persist();
    _notify();
  }

  /// 不弹权限申请、只使用已有授权在后台刷新（供搜索页使用）。
  Future<void> refreshSilently() async {
    if (!supported || _disposed || !_loaded) return;
    if (_mode == MusicLibraryMode.all) {
      if (_permission == MusicLibraryPermission.granted) await refresh();
      return;
    }
    if (_folders.isNotEmpty) await refresh();
  }

  Future<MusicLibraryPermission> requestPermission() async {
    if (!supported) return MusicLibraryPermission.denied;
    if (!_askedAudioPermission) {
      _askedAudioPermission = true;
      await _persist();
    }
    var permission = MusicLibraryPermission.denied;
    try {
      permission = await _library.requestPermission();
    } catch (_) {
      permission = MusicLibraryPermission.denied;
    }
    _permission = permission;
    _notify();
    if (permission == MusicLibraryPermission.granted &&
        _mode == MusicLibraryMode.all) {
      await refresh();
    }
    return permission;
  }

  Future<void> refreshPermission() async {
    if (!supported) return;
    MusicLibraryPermission permission;
    try {
      permission = await _library.permissionStatus();
    } catch (_) {
      permission = MusicLibraryPermission.denied;
    }
    if (permission == _permission) return;
    _permission = permission;
    _notify();
  }

  Future<void> openSettings() => _library.openSettings();

  Future<void> setMode(MusicLibraryMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    _items = mode == MusicLibraryMode.all ? _allCache : _folderCache;
    _error = null;
    await _persist();
    _notify();
    if (mode == MusicLibraryMode.all) {
      await refreshPermission();
      if (_permission == MusicLibraryPermission.denied) {
        _allCache = const [];
        _items = const [];
        await _persist();
        _notify();
        return;
      }
    }
    await refresh();
  }

  Future<void> addFolder() async {
    if (!supported) return;
    MusicFolder? picked;
    try {
      picked = await _library.pickFolder();
    } catch (_) {
      picked = null;
    }
    if (picked == null || _disposed) return;
    if (_folders.any((folder) => folder.uri == picked!.uri)) return;
    _folders = List.unmodifiable([..._folders, picked]);
    _folderCache = const [];
    if (_mode == MusicLibraryMode.folders) _items = const [];
    await _persist();
    _notify();
    if (_mode == MusicLibraryMode.folders) await refresh();
  }

  Future<void> removeFolder(String uri) async {
    final before = _folders.length;
    _folders = List.unmodifiable(_folders.where((folder) => folder.uri != uri));
    if (_folders.length == before) return;
    await _library.releaseFolder(uri);
    if (_artistFolder == uri) _artistFolder = null;
    if (_albumFolder == uri) _albumFolder = null;
    _folderCache = const [];
    if (_mode == MusicLibraryMode.folders) _items = const [];
    await _persist();
    _notify();
    if (_mode == MusicLibraryMode.folders) await refresh();
  }

  List<LocalMusicItem> _dedupe(List<LocalMusicItem> raw) {
    final seen = <String>{};
    final result = <LocalMusicItem>[];
    for (final item in raw) {
      if (seen.add(localMusicIdentity(item))) result.add(item);
    }
    return List.unmodifiable(result);
  }

  Future<void> _persist() async {
    try {
      await _store.save(
        MusicLibraryData(
          mode: _mode,
          artistFolder: _artistFolder,
          albumFolder: _albumFolder,
          folders: _folders,
          askedAudioPermission: _askedAudioPermission,
          allItems: _allCache,
          folderItems: _folderCache,
        ),
      );
    } catch (_) {
      // 持久化失败不阻塞扫描与播放
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
