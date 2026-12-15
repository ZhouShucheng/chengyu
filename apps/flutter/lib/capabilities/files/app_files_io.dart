import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_files_types.dart';
import 'binary_files.dart';

/// 原生保存通道：Android 写 MediaStore.Downloads；iOS / 桌面暂未实现。
const MethodChannel _channel = MethodChannel('toolbox/files');

class IoAppFiles implements AppFiles, BinaryAppFiles {
  String? _support;

  @override
  Future<String> supportDir() async {
    final cached = _support;
    if (cached != null) return cached;
    final dir = await getApplicationSupportDirectory();
    _support = dir.path;
    return dir.path;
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
  Future<String> saveToDownloads(String sourcePath, String fileName) async {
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
