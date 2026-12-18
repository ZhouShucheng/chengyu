import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:web/web.dart';

import '../web/legacy_web_migration.dart';
import '../web/opfs_interop.dart';
import '../web/web_dom.dart';
import 'app_files_types.dart';
import 'binary_files.dart';

/// 浏览器虚拟应用文件层：没有系统文件系统，用“虚拟路径 + 浏览器存储”实现
/// 现有 AppFiles / DownloadStorage 契约。
///
/// - 文档、主题包、资源、历史和设置都按虚拟路径保存，业务层仍按 `/app/...` 拼路径
/// - 优先 OPFS，不支持或不可用时回退 IndexedDB，再不行保持会话内内存
/// - 旧 Web 的 localStorage 数据在首次启动时只读迁移，旧键保留便于回滚
const String _virtualAppRoot = '/app';
const String _legacyMigrationMarker = 'chengyu:legacy-migration-v1';
const int _maxBatchFiles = 20;

abstract interface class _FileStore {
  Future<List<int>?> read(String path);
  Future<void> write(String path, List<int> bytes);
  Future<bool> deleteFile(String path);
  Future<void> deleteDir(String path);
  Future<int?> size(String path);
  Future<List<String>> listFiles(String path);
  Future<List<String>> listSubdirs(String path);
}

class WebAppFiles
    implements
        AppFiles,
        BinaryAppFiles,
        DownloadStorage,
        MultiFilePicker,
        SharedFileSource {
  WebAppFiles._();

  static final WebAppFiles _shared = WebAppFiles._();

  Future<_FileStore>? _storeFuture;
  bool _legacyHintRead = false;

  Future<_FileStore> _store() => _storeFuture ??= _initStore();

  Future<_FileStore> _initStore() async {
    _FileStore store;
    try {
      final root = await window.navigator.storage.getDirectory().toDart;
      store = _OpfsStore(root);
    } catch (_) {
      try {
        store = await _IdbStore.open();
      } catch (_) {
        store = _MemoryStore();
      }
    }
    try {
      await _migrateLegacyLocalStorage(store);
    } catch (_) {
      // 迁移失败不阻塞新站点启动，旧键保留待下次重试
    }
    try {
      await window.navigator.storage.persist().toDart;
    } catch (_) {
      // 浏览器可能拒绝持久存储；仍可在当前站点数据生命周期内保存
    }
    return store;
  }

  String normalizePath(String path) {
    final cleaned = path.trim().replaceAll('\\', '/');
    final parts = <String>[];
    for (final segment in cleaned.split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        parts.clear();
        continue;
      }
      parts.add(segment);
    }
    if (parts.isEmpty) return '/';
    return '/${parts.join('/')}';
  }

  @override
  Future<String> supportDir() async => _virtualAppRoot;

  @override
  Future<String> downloadsDir() async => '$_virtualAppRoot/downloads';

  @override
  Future<String?> readText(String path) async {
    final bytes = await readBytes(path);
    if (bytes == null) return null;
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeText(String path, String content) async {
    await writeBytes(path, utf8.encode(content));
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    final store = await _store();
    await store.write(normalizePath(path), bytes);
  }

  @override
  Future<List<int>?> readBytes(String path) async {
    try {
      final store = await _store();
      return await store.read(normalizePath(path));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> deleteFile(String path) async {
    try {
      final store = await _store();
      await store.deleteFile(normalizePath(path));
    } catch (_) {
      // 清理失败不影响已保存的文件
    }
  }

  @override
  Future<void> deleteDir(String path) async {
    try {
      final store = await _store();
      await store.deleteDir(normalizePath(path));
    } catch (_) {
      // 清理失败不影响任务本身
    }
  }

  @override
  Future<int?> fileSize(String path) async {
    try {
      final store = await _store();
      return await store.size(normalizePath(path));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<String>> listFiles(String path) async {
    try {
      final store = await _store();
      return await store.listFiles(normalizePath(path));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<String>> listSubdirs(String path) async {
    try {
      final store = await _store();
      return await store.listSubdirs(normalizePath(path));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {
    final archive = Archive();
    for (final entry in entries.entries) {
      final bytes = await readBytes(entry.key);
      if (bytes == null) continue;
      final file = ArchiveFile.noCompress(
        entry.value,
        bytes.length,
        Uint8List.fromList(bytes),
      );
      archive.addFile(file);
    }
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw StateError('ZIP 打包失败');
    await writeBytes(zipPath, encoded);
  }

  @override
  Future<List<int>?> pickFile() async {
    try {
      final files = await _pickWebFiles(multiple: false);
      if (files.isEmpty) return null;
      final buffer = await files.first.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<PickedFile>> pickFiles() async {
    final List<File> files;
    try {
      files = await _pickWebFiles(multiple: true);
    } on PickedFilesException {
      rethrow;
    } catch (_) {
      return const [];
    }
    final picked = <PickedFile>[];
    for (final file in files) {
      final name = file.name.trim().isEmpty ? '未命名文件' : file.name.trim();
      try {
        final buffer = await file.arrayBuffer().toDart;
        picked.add(PickedFile(name: name, bytes: buffer.toDart.asUint8List()));
      } catch (_) {
        picked.add(PickedFile(name: name, error: '读取失败'));
      }
    }
    return picked;
  }

  @override
  Future<List<PickedFile>> takeSharedFiles() async => const [];

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async {
    final bytes = await readBytes(sourcePath);
    if (bytes == null) return sourcePath;
    final safeName = _safeFileName(fileName) ?? 'download.bin';
    saveBytesAsFile(bytes, safeName);
    return safeName;
  }

  // DownloadStorage：Web 不跑后台任务，媒体保存由 BrowserDownloader 直接处理。
  @override
  bool get supportsFolderPicker => false;

  @override
  String displayPath(String folder) {
    final normalized = normalizeDownloadFolder(folder);
    return normalized.isEmpty ? '/' : '$normalized/';
  }

  @override
  Future<String?> pickFolder() async => null;

  @override
  Future<String?> prepareWorkspace(String folder) async => null;

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async => sourcePath;

  @override
  Future<void> cleanupTaskWork(String folder, String taskId) async {}

  @override
  Future<void> cleanupOrphans(String folder, Set<String> keepIds) async {}

  // ---------------------------------------------------------------------------
  // 旧 Web localStorage 迁移

  Future<void> _migrateLegacyLocalStorage(_FileStore store) async {
    if (_legacyHintRead) return;
    _legacyHintRead = true;
    if (readWebLocalStorage(_legacyMigrationMarker) != null) return;
    final legacy = <String, String?>{
      legacyBookmarksKey: readWebLocalStorage(legacyBookmarksKey),
      legacyBookmarkSortKey: readWebLocalStorage(legacyBookmarkSortKey),
      legacyBookmarkTrashKey: readWebLocalStorage(legacyBookmarkTrashKey),
      legacyJsonDraftKey: readWebLocalStorage(legacyJsonDraftKey),
      legacyThemeKey: readWebLocalStorage(legacyThemeKey),
    };
    final migrated = buildLegacyWebMigrationFiles(legacy);
    for (final entry in migrated.entries) {
      await _writeIfMissing(
        store,
        '$_virtualAppRoot/${entry.key}',
        entry.value,
      );
    }
    writeWebLocalStorage(_legacyMigrationMarker, '1');
  }

  Future<bool> _writeIfMissing(
    _FileStore store,
    String path,
    String content,
  ) async {
    final normalized = normalizePath(path);
    if (await store.read(normalized) != null) return false;
    await store.write(normalized, utf8.encode(content));
    return true;
  }

  String? _safeFileName(String fileName) {
    final raw = fileName.replaceAll('\\', '/').split('/').last.trim();
    if (raw.isEmpty || raw == '.' || raw == '..') return null;
    final cleaned = raw.replaceAll('\x00', '');
    return cleaned.isEmpty ? null : cleaned;
  }
}

WebAppFiles createWebAppFiles() => WebAppFiles._shared;

AppFiles createAppFiles() => WebAppFiles._shared;

DownloadStorage createDownloadStorage() => WebAppFiles._shared;

// -----------------------------------------------------------------------------
// 浏览器文件选择

Future<List<File>> _pickWebFiles({required bool multiple}) async {
  final completer = Completer<List<File>>();
  final input = HTMLInputElement()
    ..type = 'file'
    ..multiple = multiple
    ..style.position = 'fixed'
    ..style.left = '-9999px'
    ..style.opacity = '0';
  document.body?.appendChild(input);
  var settled = false;
  Timer? focusTimer;

  late JSFunction changeHandler;
  late JSFunction focusHandler;

  void cleanup() {
    focusTimer?.cancel();
    input.removeEventListener('change', changeHandler);
    window.removeEventListener('focus', focusHandler);
    input.remove();
  }

  void settle(List<File> files, [Object? error]) {
    if (settled) return;
    settled = true;
    cleanup();
    if (error != null) {
      completer.completeError(error);
    } else {
      completer.complete(files);
    }
  }

  changeHandler =
      ((Event _) {
            final files = input.files;
            final picked = <File>[];
            if (files != null) {
              if (files.length > _maxBatchFiles) {
                settle(
                  const [],
                  PickedFilesException('一次最多选择 $_maxBatchFiles 个文件'),
                );
                return;
              }
              for (var index = 0; index < files.length; index += 1) {
                final file = files.item(index);
                if (file != null) picked.add(file);
              }
            }
            settle(picked);
          }).toJS
          as JSFunction;

  focusHandler =
      ((Event _) {
            focusTimer?.cancel();
            focusTimer = Timer(const Duration(milliseconds: 1000), () {
              if (settled) return;
              final files = input.files;
              if (files == null || files.length == 0) settle(const []);
            });
          }).toJS
          as JSFunction;

  input.addEventListener('change', changeHandler);
  window.addEventListener('focus', focusHandler);
  input.click();
  return completer.future;
}

// -----------------------------------------------------------------------------
// OPFS

class _OpfsStore implements _FileStore {
  _OpfsStore(this._root);

  final FileSystemDirectoryHandle _root;

  List<String> _segments(String path) => path
      .split('/')
      .where((segment) => segment.isNotEmpty && segment != '.')
      .toList(growable: false);

  Future<FileSystemDirectoryHandle> _directory(
    String path, {
    required bool create,
  }) async {
    var directory = _root;
    for (final segment in _segments(path)) {
      directory = await directory
          .getDirectoryHandle(
            segment,
            FileSystemGetDirectoryOptions(create: create),
          )
          .toDart;
    }
    return directory;
  }

  Future<FileSystemDirectoryHandle> _parentDirectory(
    String path, {
    required bool create,
  }) {
    final segments = _segments(path);
    final parentPath = segments.length <= 1
        ? ''
        : segments.sublist(0, segments.length - 1).join('/');
    return _directory(parentPath, create: create);
  }

  Future<FileSystemFileHandle> _fileHandle(
    String path, {
    required bool create,
  }) async {
    final segments = _segments(path);
    if (segments.isEmpty) throw StateError('文件路径为空');
    final parent = await _parentDirectory(path, create: create);
    return parent
        .getFileHandle(segments.last, FileSystemGetFileOptions(create: create))
        .toDart;
  }

  @override
  Future<List<int>?> read(String path) async {
    try {
      final handle = await _fileHandle(path, create: false);
      final file = await handle.getFile().toDart;
      final buffer = await file.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String path, List<int> bytes) async {
    final handle = await _fileHandle(path, create: true);
    final writable = await handle.createWritable().toDart;
    try {
      final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
      await writable.write(data.toJS).toDart;
    } finally {
      await writable.close().toDart;
    }
  }

  @override
  Future<bool> deleteFile(String path) async {
    try {
      final segments = _segments(path);
      if (segments.isEmpty) return false;
      final parent = await _parentDirectory(path, create: false);
      await parent.removeEntry(segments.last).toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> deleteDir(String path) async {
    final segments = _segments(path);
    if (segments.isEmpty) return;
    try {
      final parent = await _parentDirectory(path, create: false);
      await parent
          .removeEntry(segments.last, FileSystemRemoveOptions(recursive: true))
          .toDart;
    } catch (_) {
      // 目录不存在时忽略
    }
  }

  @override
  Future<int?> size(String path) async {
    try {
      final handle = await _fileHandle(path, create: false);
      final file = await handle.getFile().toDart;
      return file.size;
    } catch (_) {
      return null;
    }
  }

  Future<List<({String name, String kind})>> _entries(String path) async {
    try {
      final directory = await _directory(path, create: false);
      return await opfsListDirectory(directory);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<String>> listFiles(String path) async {
    final entries = await _entries(path);
    final names = [
      for (final entry in entries)
        if (entry.kind == 'file') entry.name,
    ]..sort();
    return names;
  }

  @override
  Future<List<String>> listSubdirs(String path) async {
    final entries = await _entries(path);
    final names = [
      for (final entry in entries)
        if (entry.kind == 'directory') entry.name,
    ]..sort();
    return names;
  }
}

// -----------------------------------------------------------------------------
// IndexedDB 回退

class _IdbStore implements _FileStore {
  _IdbStore(this._db);

  static const _dbName = 'chengyu-app-files';
  static const _storeName = 'files';

  final IDBDatabase _db;

  static Future<_IdbStore> open() async {
    final completer = Completer<IDBDatabase>();
    final request = window.indexedDB.open(_dbName, 1);
    request.onupgradeneeded = ((Event _) {
      final database = request.result as IDBDatabase;
      if (!database.objectStoreNames.contains(_storeName)) {
        database.createObjectStore(_storeName);
      }
    }).toJS;
    request.onsuccess = ((Event _) {
      if (!completer.isCompleted) {
        completer.complete(request.result as IDBDatabase);
      }
    }).toJS;
    request.onerror = ((Event _) {
      if (!completer.isCompleted) {
        completer.completeError(request.error ?? StateError('无法打开浏览器本地存储'));
      }
    }).toJS;
    return _IdbStore(await completer.future);
  }

  Future<JSAny?> _awaitRequest(IDBRequest request) {
    final completer = Completer<JSAny?>();
    request.onsuccess = ((Event _) {
      if (!completer.isCompleted) completer.complete(request.result);
    }).toJS;
    request.onerror = ((Event _) {
      if (!completer.isCompleted) {
        completer.completeError(request.error ?? StateError('浏览器本地存储操作失败'));
      }
    }).toJS;
    return completer.future;
  }

  IDBTransaction _tx(String mode) => _db.transaction(_storeName.toJS, mode);

  @override
  Future<List<int>?> read(String path) async {
    try {
      final store = _tx('readonly').objectStore(_storeName);
      final raw = await _awaitRequest(store.get(path.toJS));
      if (raw == null) return null;
      if (raw.isA<JSUint8Array>()) {
        return (raw as JSUint8Array).toDart;
      }
      if (raw.isA<JSArrayBuffer>()) {
        return (raw as JSArrayBuffer).toDart.asUint8List();
      }
      final dart = raw.dartify();
      if (dart is Uint8List) return dart;
      if (dart is List) {
        return [
          for (final item in dart)
            if (item is num) item.toInt(),
        ];
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String path, List<int> bytes) async {
    final store = _tx('readwrite').objectStore(_storeName);
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    await _awaitRequest(store.put(data.toJS, path.toJS));
  }

  @override
  Future<bool> deleteFile(String path) async {
    try {
      final store = _tx('readwrite').objectStore(_storeName);
      await _awaitRequest(store.delete(path.toJS));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<String>> _allKeys() async {
    try {
      final store = _tx('readonly').objectStore(_storeName);
      final result = await _awaitRequest(store.getAllKeys());
      final dart = result?.dartify();
      if (dart is! List) return const [];
      return [for (final item in dart) '$item'];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> deleteDir(String path) async {
    final prefix = path == '/' ? '/' : '$path/';
    final keys = await _allKeys();
    final targets = keys.where((key) => key.startsWith(prefix)).toList();
    if (targets.isEmpty) return;
    final store = _tx('readwrite').objectStore(_storeName);
    final deletes = <Future<JSAny?>>[];
    for (final key in targets) {
      deletes.add(_awaitRequest(store.delete(key.toJS)));
    }
    await Future.wait(deletes);
  }

  @override
  Future<int?> size(String path) async {
    final bytes = await read(path);
    return bytes?.length;
  }

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = path == '/' ? '/' : '$path/';
    final result = <String>[];
    for (final key in await _allKeys()) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.isEmpty || rest.contains('/')) continue;
      result.add(rest);
    }
    result.sort();
    return result;
  }

  @override
  Future<List<String>> listSubdirs(String path) async {
    final prefix = path == '/' ? '/' : '$path/';
    final result = <String>{};
    for (final key in await _allKeys()) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash <= 0) continue;
      result.add(rest.substring(0, slash));
    }
    final names = result.toList()..sort();
    return names;
  }
}

// -----------------------------------------------------------------------------
// 内存兜底

class _MemoryStore implements _FileStore {
  final Map<String, List<int>> _files = {};

  @override
  Future<List<int>?> read(String path) async {
    final bytes = _files[path];
    return bytes == null ? null : List<int>.of(bytes);
  }

  @override
  Future<void> write(String path, List<int> bytes) async {
    _files[path] = List<int>.of(bytes);
  }

  @override
  Future<bool> deleteFile(String path) async => _files.remove(path) != null;

  @override
  Future<void> deleteDir(String path) async {
    final prefix = path == '/' ? '/' : '$path/';
    _files.removeWhere((key, _) => key.startsWith(prefix));
  }

  @override
  Future<int?> size(String path) async => _files[path]?.length;

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = path == '/' ? '/' : '$path/';
    final result = <String>[];
    for (final key in _files.keys) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.isEmpty || rest.contains('/')) continue;
      result.add(rest);
    }
    result.sort();
    return result;
  }

  @override
  Future<List<String>> listSubdirs(String path) async {
    final prefix = path == '/' ? '/' : '$path/';
    final result = <String>{};
    for (final key in _files.keys) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash <= 0) continue;
      result.add(rest.substring(0, slash));
    }
    final names = result.toList()..sort();
    return names;
  }
}
