import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../network/system_proxy.dart';
import 'music_cache_types.dart';

const MethodChannel _channel = MethodChannel('chengyu/files');

/// Android 端在线缓存文件能力：直接写公共 Download 下相对目录。
///
/// Android 11+ 通过 FUSE 直写 Download；Android 10 首次写入前申请
/// WRITE_EXTERNAL_STORAGE。目录不可写时不静默回退，交给功能层提示用户。
class IoMusicCacheStorage implements MusicCacheStorage {
  String? _publicRoot;
  bool _accessRequested = false;

  @override
  bool get supported => Platform.isAndroid;

  @override
  bool get supportsFolderPicker => supported;

  @override
  String get defaultFolder => defaultMusicCacheFolder;

  @override
  String displayPath(String folder) {
    final normalized =
        normalizeMusicCacheFolder(folder) ?? defaultMusicCacheFolder;
    return 'Download/$normalized/';
  }

  @override
  String? normalizeFolder(String raw) => normalizeMusicCacheFolder(raw);

  @override
  Future<String?> pickFolder() async {
    if (!supported) return null;
    try {
      final folder = await _channel.invokeMethod<String>('pickDownloadFolder');
      if (folder == null) return null;
      return normalizeMusicCacheFolder(folder);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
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

  @override
  Future<String?> rootPath(String folder) async {
    if (!supported) return null;
    final normalized = normalizeMusicCacheFolder(folder);
    if (normalized == null) return null;
    final root = await _publicDownloadsRoot();
    if (root == null) return null;
    return '$root/$normalized';
  }

  Future<bool> _probeDirectory(Directory dir) async {
    try {
      await dir.create(recursive: true);
      final probe = File(
        '${dir.path}/.cycache-probe-${DateTime.now().microsecondsSinceEpoch}',
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> prepareFolder(String folder) async {
    if (!supported) return null;
    final normalized = normalizeMusicCacheFolder(folder);
    if (normalized == null) return null;
    final root = await _publicDownloadsRoot();
    if (root == null) return null;
    final dir = Directory('$root/$normalized');
    if (await _probeDirectory(dir)) return dir.path;
    if (!_accessRequested) {
      _accessRequested = true;
      try {
        await _channel.invokeMethod<bool>('requestPublicDownloadsAccess');
      } on MissingPluginException {
        return null;
      } catch (_) {
        return null;
      }
      if (await _probeDirectory(dir)) return dir.path;
    }
    return null;
  }

  @override
  Future<bool?> fileExists(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) return true;
      final parent = file.parent;
      if (!await parent.exists()) return false;
      // 父目录存在但无法列目录时，多半是权限不足而不是文件缺失。
      try {
        await parent.list().take(1).toList();
        return false;
      } catch (_) {
        return null;
      }
    } catch (_) {
      return null;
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
  Future<bool> deleteFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> moveFile(String fromPath, String toPath) async {
    try {
      final source = File(fromPath);
      if (!await source.exists()) return false;
      final target = File(toPath);
      await target.parent.create(recursive: true);
      if (await target.exists()) await target.delete();
      try {
        await source.rename(toPath);
      } catch (_) {
        await source.copy(toPath);
        await source.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> writeText(String path, String text) async {
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(text, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> writeBytes(String path, List<int> bytes) async {
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      return true;
    } catch (_) {
      return false;
    }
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
  Future<MusicCacheDownloadResult> downloadFile({
    required String url,
    required Map<String, String> headers,
    required String targetPath,
    MusicCacheCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      return const MusicCacheDownloadResult.cancelled();
    }
    final tempPath = '$targetPath.part';
    final tempFile = File(tempPath);
    HttpClient? client;
    void abort() => client?.close(force: true);
    cancelToken?.addListener(abort);
    IOSink? sink;
    var cancelled = false;
    try {
      await tempFile.parent.create(recursive: true);
      if (await tempFile.exists()) await tempFile.delete();
      final uri = Uri.parse(url);
      client = await createSystemHttpClient(
        uri,
        connectionTimeout: const Duration(seconds: 15),
      );
      if (cancelToken?.isCancelled ?? false) {
        return const MusicCacheDownloadResult.cancelled();
      }
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 20));
      request.followRedirects = true;
      request.maxRedirects = 5;
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        return const MusicCacheDownloadResult.failed();
      }
      sink = tempFile.openWrite();
      var bytes = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        if (cancelToken?.isCancelled ?? false) {
          cancelled = true;
          break;
        }
        sink.add(chunk);
        bytes += chunk.length;
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (cancelled || (cancelToken?.isCancelled ?? false)) {
        await _deleteQuietly(tempFile);
        return const MusicCacheDownloadResult.cancelled();
      }
      if (bytes <= 0) {
        await _deleteQuietly(tempFile);
        return const MusicCacheDownloadResult.failed();
      }
      final target = File(targetPath);
      if (await target.exists()) await target.delete();
      await tempFile.rename(targetPath);
      final mime = response.headers.contentType?.mimeType ?? '';
      return MusicCacheDownloadResult(
        ok: true,
        contentType: mime,
        bytes: bytes,
      );
    } on TimeoutException {
      await _deleteQuietly(tempFile);
      return cancelToken?.isCancelled ?? false
          ? const MusicCacheDownloadResult.cancelled()
          : const MusicCacheDownloadResult.failed();
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {
        // 忽略
      }
      await _deleteQuietly(tempFile);
      return cancelToken?.isCancelled ?? false
          ? const MusicCacheDownloadResult.cancelled()
          : const MusicCacheDownloadResult.failed();
    } finally {
      client?.close(force: true);
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 清理临时文件失败不影响结果
    }
  }

  @override
  Future<void> close() async {}
}

MusicCacheStorage createMusicCacheStorage() => IoMusicCacheStorage();
