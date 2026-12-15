import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_files_types.dart';
import 'binary_files.dart';

/// 原生保存通道：Android 写 MediaStore.Downloads；iOS / 桌面暂未实现。
///
/// Android 11+（以及已授予旧存储权限的 Android 10）会优先把公共「下载」里的
/// `.toolbox/` 当作任务工作目录，下载、合流、打包都直接写公共目录；完成时只做
/// 同目录改名，不再先落应用私有目录再复制。环境不允许直写时自动回退到原生复制。
const MethodChannel _channel = MethodChannel('toolbox/files');
const String _publicWorkDir = '.toolbox';

class IoAppFiles implements AppFiles, BinaryAppFiles, DirectDownloadsAccess {
  String? _support;
  String? _directWork;
  bool _accessRequested = false;

  @override
  Future<String> supportDir() async {
    final cached = _support;
    if (cached != null) return cached;
    final dir = await getApplicationSupportDirectory();
    _support = dir.path;
    return dir.path;
  }

  /// 可直接写入的公共下载工作目录；不可用 / 无权限时返回 null。
  Future<String?> _directWorkDir() async {
    final cached = _directWork;
    if (cached != null) return cached;
    try {
      final root = await _channel.invokeMethod<String>('publicDownloadsDir');
      if (root == null || root.trim().isEmpty) return null;
      final work = Directory('${root.trim()}/$_publicWorkDir');
      await work.create(recursive: true);
      final probe = File(
        '${work.path}/.probe-${DateTime.now().microsecondsSinceEpoch}',
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      _directWork = work.path;
      return _directWork;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> ensureDirectDownloads() async {
    if (await _directWorkDir() != null) return true;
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
    return await _directWorkDir() != null;
  }

  @override
  Future<String> downloadsDir() async {
    final direct = await _directWorkDir();
    if (direct != null) return direct;
    return '${await supportDir()}/downloads';
  }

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
  Future<String> saveToDownloads(String sourcePath, String fileName) async {
    final work = await _directWorkDir();
    if (work != null) {
      final source = File(sourcePath);
      final normalized = source.absolute.path;
      if (normalized.startsWith('$work/') && await source.exists()) {
        final moved = await _moveIntoDownloads(source, work, fileName);
        if (moved != null) return moved;
      }
    }
    try {
      final saved = await _channel.invokeMethod<String>('saveToDownloads', {
        'path': sourcePath,
        'fileName': fileName,
      });
      if (saved != null && saved.isNotEmpty) return saved;
    } on MissingPluginException {
      // iOS / 桌面还没有原生实现，先保留应用目录里的文件
    }
    return sourcePath;
  }

  /// 工作目录和公共「下载」在同一个文件系统：直接改名发布，不复制字节。
  Future<String?> _moveIntoDownloads(
    File source,
    String work,
    String fileName,
  ) async {
    final root = Directory(work).parent.path;
    final safe = _safeDownloadName(fileName);
    if (safe == null) return null;
    final dot = safe.lastIndexOf('.');
    final base = dot > 0 ? safe.substring(0, dot) : safe;
    final ext = dot > 0 ? safe.substring(dot) : '';
    for (var index = 0; index < 1000; index += 1) {
      final name = index == 0 ? safe : '$base ($index)$ext';
      final target = File('$root/$name');
      try {
        if (await target.exists()) continue;
      } catch (_) {
        continue;
      }
      try {
        await source.rename(target.path);
        return 'Download/$name';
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
}

AppFiles createAppFiles() => IoAppFiles();
