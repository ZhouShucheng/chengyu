import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_files_types.dart';
import 'binary_files.dart';

/// 原生文件与下载存储实现（Android 当前实现；iOS 以后按同一契约接 App Documents）。
///
/// Android 11+（以及已授予旧存储权限的 Android 10）把所选下载目录当作任务工作
/// 根目录，下载、合流、打包都直接写公共下载目录里的隐藏任务子目录
/// `.tbx-<taskId>/`；完成时同目录改名到下载目录，不再先落应用私有目录再复制。
/// 环境不允许直写时自动回退到应用私有目录 + MediaStore 复制。
const MethodChannel _channel = MethodChannel('chengyu/files');

class IoAppFiles
    implements
        AppFiles,
        BinaryAppFiles,
        DownloadStorage,
        FolderDownloadStorage,
        PlayableDownloadStorage,
        MultiFilePicker,
        SharedFileSource {
  String? _support;
  String? _publicRoot;
  bool _accessRequested = false;

  @override
  Future<String> supportDir() async {
    final cached = _support;
    if (cached != null) return cached;
    final dir = await getApplicationSupportDirectory();
    _support = dir.path;
    return dir.path;
  }

  Future<String?> _publicDownloadsRoot() async {
    final cached = _publicRoot;
    if (cached != null) return cached;
    try {
      final root = await _channel.invokeMethod<String>('publicDownloadsDir');
      if (root == null || root.trim().isEmpty) return null;
      _publicRoot = root.trim();
      return _publicRoot;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _probeDirectory(Directory dir) async {
    try {
      await dir.create(recursive: true);
      final probe = File(
        '${dir.path}/.tbx-probe-${DateTime.now().microsecondsSinceEpoch}',
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _probePublicDownloads() async {
    final root = await _publicDownloadsRoot();
    if (root == null) return false;
    if (await _probeDirectory(Directory(root))) return true;
    _publicRoot = null;
    return false;
  }

  @override
  bool get supportsFolderPicker => true;

  @override
  String displayPath(String folder) {
    final normalized = normalizeDownloadFolder(folder);
    return normalized.isEmpty ? 'Download/' : 'Download/$normalized/';
  }

  @override
  Future<String?> pickFolder() async {
    try {
      final folder = await _channel.invokeMethod<String>('pickDownloadFolder');
      return folder == null ? null : normalizeDownloadFolder(folder);
    } on MissingPluginException {
      return null;
    }
  }

  /// 首次开始下载时申请直写公共目录所需的权限（只有 Android 10 需要）；
  /// 同一次会话里被拒绝后不再重复弹窗。
  Future<bool> _ensurePublicAccess() async {
    if (await _probePublicDownloads()) return true;
    if (_accessRequested) return false;
    _accessRequested = true;
    try {
      final granted = await _channel.invokeMethod<bool>(
        'requestPublicDownloadsAccess',
      );
      if (granted != true) return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
    return _probePublicDownloads();
  }

  @override
  Future<String?> prepareWorkspace(String folder) async {
    final normalized = normalizeDownloadFolder(folder);
    if (await _ensurePublicAccess()) {
      final root = await _publicDownloadsRoot();
      if (root != null) {
        final dir = Directory(normalized.isEmpty ? root : '$root/$normalized');
        if (await _probeDirectory(dir)) return dir.path;
      }
    }
    try {
      final fallback = Directory('${await supportDir()}/downloads');
      await fallback.create(recursive: true);
      return fallback.path;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async => (await publishPlayable(sourcePath, fileName, folder)).displayPath;

  @override
  Future<SavedDownload> publishPlayable(
    String sourcePath,
    String fileName,
    String folder,
  ) async {
    final normalized = normalizeDownloadFolder(folder);
    final root = await _publicDownloadsRoot();
    if (root != null) {
      final targetDir = normalized.isEmpty ? root : '$root/$normalized';
      final source = File(sourcePath);
      final normalizedSource = source.absolute.path;
      if (normalizedSource.startsWith('$targetDir/') && await source.exists()) {
        final moved = await _moveIntoDirectory(
          source,
          targetDir,
          fileName,
          normalized,
        );
        if (moved != null) return moved;
      }
    }
    final detailed = await _nativeSaveDetailed(
      sourcePath,
      fileName,
      normalized,
    );
    if (detailed != null) return detailed;
    return SavedDownload(
      displayPath: await _nativeSave(sourcePath, fileName, normalized),
    );
  }

  String? _safeFolderName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') return null;
    final cleaned = trimmed
        .replaceAll(RegExp(r'[\x00-\x1f\x7f/\\]+'), ' ')
        .trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return null;
    return cleaned;
  }

  @override
  Future<String?> publishFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  }) async {
    final saved = await publishPlayableFolder(
      folder: folder,
      folderName: folderName,
      files: files,
    );
    return saved?.displayPath;
  }

  @override
  Future<SavedDownload?> publishPlayableFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  }) async {
    if (files.isEmpty) return null;
    final normalized = normalizeDownloadFolder(folder);
    final safeName = _safeFolderName(folderName);
    if (safeName == null) return null;
    final entries = <({File source, String name})>[];
    final usedNames = <String>{};
    for (final item in files) {
      final rawName = _safeDownloadName(item.fileName);
      if (rawName == null) return null;
      entries.add((
        source: File(item.path),
        name: _uniqueFolderEntryName(rawName, usedNames),
      ));
    }

    final root = await _publicDownloadsRoot();
    if (root != null) {
      final base = normalized.isEmpty ? root : '$root/$normalized';
      final saved = await _publishFolderDirect(
        base,
        normalized,
        safeName,
        entries,
      );
      if (saved != null) return saved;
    }
    final detailed = await _nativeSaveFolderDetailed(
      normalized,
      safeName,
      entries,
    );
    if (detailed != null) return detailed;
    final saved = await _nativeSaveFolder(normalized, safeName, entries);
    return saved == null ? null : SavedDownload(displayPath: saved);
  }

  String _uniqueFolderEntryName(String fileName, Set<String> used) {
    if (used.add(fileName)) return fileName;
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot) : '';
    var counter = 2;
    while (true) {
      final candidate = '${base}_$counter$ext';
      if (used.add(candidate)) return candidate;
      counter += 1;
    }
  }

  Future<SavedDownload?> _publishFolderDirect(
    String base,
    String normalized,
    String folderName,
    List<({File source, String name})> entries,
  ) async {
    final prefix = displayPath(normalized);
    for (var index = 0; index < 1000; index += 1) {
      final candidate = index == 0 ? folderName : '$folderName ($index)';
      final dir = Directory('$base/$candidate');
      try {
        if (await dir.exists()) continue;
        await dir.create(recursive: true);
      } catch (_) {
        return null;
      }
      final published = <({File source, File target, bool moved})>[];
      try {
        for (final entry in entries) {
          if (!await entry.source.exists()) {
            throw StateError('源文件不存在');
          }
          final target = File('${dir.path}/${entry.name}');
          var moved = true;
          try {
            await entry.source.rename(target.path);
          } catch (_) {
            moved = false;
            await entry.source.copy(target.path);
          }
          published.add((source: entry.source, target: target, moved: moved));
        }
        return SavedDownload(
          displayPath: '$prefix$candidate',
          files: [
            for (final entry in entries)
              SavedDownloadFile(
                fileName: entry.name,
                location: DownloadLocation.file('${dir.path}/${entry.name}'),
              ),
          ],
        );
      } catch (_) {
        for (final item in published.reversed) {
          try {
            if (item.moved && await item.target.exists()) {
              await item.target.rename(item.source.path);
            } else {
              await _deleteIfExists(item.target);
            }
          } catch (_) {
            // 回滚失败时尽量保留源文件，交由调用方逐个保存兜底
          }
        }
        try {
          if (await dir.exists()) await dir.delete(recursive: true);
        } catch (_) {
          // 清理失败不影响兜底保存
        }
        return null;
      }
    }
    return null;
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 清理失败不阻断兜底保存
    }
  }

  Future<SavedDownload?> _nativeSaveFolderDetailed(
    String folder,
    String folderName,
    List<({File source, String name})> entries,
  ) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'saveFolderToDownloadsDetailed',
        {
          'folder': folder,
          'folderName': folderName,
          'files': [
            for (final entry in entries)
              {'path': entry.source.path, 'fileName': entry.name},
          ],
        },
      );
      return _parseSavedDownload(raw);
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> _nativeSaveFolder(
    String folder,
    String folderName,
    List<({File source, String name})> entries,
  ) async {
    try {
      final saved = await _channel.invokeMethod<String>(
        'saveFolderToDownloads',
        {
          'folder': folder,
          'folderName': folderName,
          'files': [
            for (final entry in entries)
              {'path': entry.source.path, 'fileName': entry.name},
          ],
        },
      );
      return saved != null && saved.isNotEmpty ? saved : null;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<SavedDownload?> _nativeSaveDetailed(
    String sourcePath,
    String fileName,
    String normalized,
  ) async {
    try {
      final args = <String, String>{
        'path': sourcePath,
        'fileName': fileName,
        'folder': normalized,
      };
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'saveToDownloadsDetailed',
        args,
      );
      return _parseSavedDownload(raw);
    } on MissingPluginException {
      return null;
    }
  }

  SavedDownload? _parseSavedDownload(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final display = raw['displayPath'];
    if (display is! String || display.isEmpty) return null;
    final files = <SavedDownloadFile>[];
    final rawFiles = raw['files'];
    if (rawFiles is List) {
      for (final item in rawFiles) {
        if (item is! Map) continue;
        final fileName = item['fileName'];
        final uri = item['uri'];
        if (fileName is! String || fileName.isEmpty) continue;
        if (uri is! String || uri.isEmpty) continue;
        files.add(
          SavedDownloadFile(
            fileName: fileName,
            location: uri.startsWith('content://')
                ? DownloadLocation.contentUri(uri)
                : DownloadLocation.file(uri),
          ),
        );
      }
    }
    return SavedDownload(displayPath: display, files: files);
  }

  @override
  Future<void> cleanupTaskWork(String folder, String taskId) async {
    final normalized = normalizeDownloadFolder(folder);
    final root = await _publicDownloadsRoot();
    if (root != null) {
      final base = normalized.isEmpty ? root : '$root/$normalized';
      await deleteDir('$base/${taskWorkDirName(taskId)}');
    }
    try {
      final privateRoot = '${await supportDir()}/downloads';
      await deleteDir('$privateRoot/${taskWorkDirName(taskId)}');
      // 旧版应用私有工作目录没有 `.tbx-` 前缀。
      await deleteDir('$privateRoot/$taskId');
    } catch (_) {
      // 没有应用目录或不支持私有存储时只清理公共目录
    }
  }

  @override
  Future<void> cleanupOrphans(String folder, Set<String> keepIds) async {
    final normalized = normalizeDownloadFolder(folder);
    final root = await _publicDownloadsRoot();
    if (root != null) {
      final base = normalized.isEmpty ? root : '$root/$normalized';
      await _cleanupTaskDirs(Directory(base), keepIds);
    }
    try {
      await _cleanupTaskDirs(
        Directory('${await supportDir()}/downloads'),
        keepIds,
        legacyPlainIds: true,
      );
    } catch (_) {
      // 没有应用目录或不支持私有存储时只清理公共目录
    }
  }

  Future<void> _cleanupTaskDirs(
    Directory dir,
    Set<String> keepIds, {
    bool legacyPlainIds = false,
  }) async {
    try {
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = entity.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .last;
        String? id;
        if (name.startsWith('.tbx-')) {
          id = name.substring('.tbx-'.length);
        } else if (legacyPlainIds) {
          id = name;
        }
        if (id == null || keepIds.contains(id)) continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // 单个孤儿目录清理失败不影响其他目录
        }
      }
    } catch (_) {
      // 清理失败不影响启动
    }
  }

  @override
  Future<String> downloadsDir() async => '${await supportDir()}/downloads';

  @override
  Future<String?> readText(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) =>
      _nativeSave(sourcePath, fileName, null);

  Future<String> _nativeSave(
    String sourcePath,
    String fileName,
    String? folder,
  ) async {
    try {
      final args = <String, String>{'path': sourcePath, 'fileName': fileName};
      if (folder != null) args['folder'] = folder;
      final saved = await _channel.invokeMethod<String>(
        'saveToDownloads',
        args,
      );
      if (saved != null && saved.isNotEmpty) return saved;
    } on MissingPluginException {
      // iOS / 桌面还没有原生实现，先保留应用目录里的文件
    }
    return sourcePath;
  }

  /// 工作目录和下载目录在同一个文件系统：直接改名发布，不复制字节。
  Future<SavedDownload?> _moveIntoDirectory(
    File source,
    String targetDir,
    String fileName,
    String folder,
  ) async {
    final safe = _safeDownloadName(fileName);
    if (safe == null) return null;
    final dot = safe.lastIndexOf('.');
    final base = dot > 0 ? safe.substring(0, dot) : safe;
    final ext = dot > 0 ? safe.substring(dot) : '';
    final prefix = displayPath(folder);
    for (var index = 0; index < 1000; index += 1) {
      final name = index == 0 ? safe : '$base ($index)$ext';
      final target = File('$targetDir/$name');
      try {
        if (await target.exists()) continue;
      } catch (_) {
        continue;
      }
      try {
        await source.rename(target.path);
        return SavedDownload(
          displayPath: '$prefix$name',
          files: [
            SavedDownloadFile(
              fileName: name,
              location: DownloadLocation.file(target.path),
            ),
          ],
        );
      } catch (_) {
        // 目标可能属于其他应用或系统不允许覆盖：试下一个可用名字；
        // 全部失败时由调用方回退到 MediaStore 复制。
      }
    }
    return null;
  }

  String? _safeDownloadName(String fileName) {
    final raw = fileName.replaceAll('\\', '/').split('/').last.trim();
    if (raw.isEmpty || raw == '.' || raw == '..') return null;
    final cleaned = raw.replaceAll('\x00', '');
    return cleaned.isEmpty ? null : cleaned;
  }

  @override
  Future<void> deleteFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 清理失败不影响已保存的文件
    }
  }

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {
    final target = File(zipPath);
    await target.parent.create(recursive: true);
    final encoder = ZipFileEncoder();
    try {
      encoder.create(zipPath);
      for (final entry in entries.entries) {
        // 媒体本身已压缩过，直接存储，避免大文件反复 deflate。
        await encoder.addFile(
          File(entry.key),
          entry.value,
          ZipFileEncoder.STORE,
        );
      }
    } finally {
      await encoder.close();
    }
  }

  @override
  Future<int?> fileSize(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      return await file.length();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<String>> listSubdirs(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) return const [];
      final names = <String>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final segments = entity.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .toList(growable: false);
        if (segments.isNotEmpty) names.add(segments.last);
      }
      return names;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> deleteDir(String path) async {
    try {
      final dir = Directory(path);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // 清理失败不影响任务本身
    }
  }

  @override
  Future<void> writeText(String path, String content) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final temp = File('$path.tmp');
    await temp.writeAsString(content, flush: true);
    await temp.rename(path);
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final temp = File('$path.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(path);
  }

  @override
  Future<List<String>> listFiles(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) return const [];
      final names = <String>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final segments = entity.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .toList(growable: false);
        if (segments.isNotEmpty) names.add(segments.last);
      }
      names.sort();
      return names;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<int>?> readBytes(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<int>?> pickFile() async {
    try {
      final encoded = await _channel.invokeMethod<String>('pickFile');
      if (encoded == null || encoded.isEmpty) return null;
      return base64Decode(encoded);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<PickedFile>> pickFiles() => _readPickedFiles('pickFiles');

  @override
  Future<List<PickedFile>> takeSharedFiles() =>
      _readPickedFiles('takeSharedFiles');

  Future<List<PickedFile>> _readPickedFiles(String method) async {
    final List<Object?>? raw;
    try {
      raw = await _channel.invokeMethod<List<Object?>>(method);
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (error) {
      final message = error.message?.trim();
      if (error.code == 'TOO_MANY_FILES' &&
          message != null &&
          message.isNotEmpty) {
        throw PickedFilesException(message);
      }
      return const [];
    } catch (_) {
      return const [];
    }
    if (raw == null) return const [];
    final files = <PickedFile>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final rawName = item['name'];
      final name = rawName is String && rawName.trim().isNotEmpty
          ? rawName.trim()
          : '未命名文件';
      final error = item['error'];
      final encoded = item['data'];
      if (error is String && error.isNotEmpty) {
        files.add(PickedFile(name: name, error: error));
        continue;
      }
      if (encoded is! String || encoded.isEmpty) {
        files.add(PickedFile(name: name, error: '读取失败'));
        continue;
      }
      try {
        files.add(PickedFile(name: name, bytes: base64Decode(encoded)));
      } catch (_) {
        files.add(PickedFile(name: name, error: '读取失败'));
      }
    }
    return files;
  }
}

AppFiles createAppFiles() => IoAppFiles();

DownloadStorage createDownloadStorage() => IoAppFiles();
