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
  /// 单次上游 Range 请求的最大字节数。YouTube 对超过 ~8 MB 的整段请求限速，
  /// 4 MB 以内实测满速。
  static const int _maxRangeBytes = 4 * 1024 * 1024;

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

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 清理临时文件失败不影响结果
    }
  }

  int? _totalFromContentRange(String? raw) {
    final match = RegExp(
      r'bytes[ =]+\d+-\d+/(\d+)',
      caseSensitive: false,
    ).firstMatch(raw ?? '');
    return match == null ? null : int.tryParse(match.group(1) ?? '');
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

  /// 在线缓存下载：按不超过 4 MB 的有界分段续取。
  ///
  /// YouTube 会对不带长度上界的整段流限速到十几 KB/s（实测），带上界的分段
  /// 请求则是满速；因此这里逐段请求并连续写盘，整首 35 MB 的曲目几秒到十几秒即可落盘。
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
        // 媒体字节禁止自动解压，保证 Range 区间与字节数一致。
        autoUncompress: false,
      );
      if (cancelToken?.isCancelled ?? false) {
        return const MusicCacheDownloadResult.cancelled();
      }
      sink = tempFile.openWrite();
      var bytes = 0;
      var total = -1;
      var mime = '';
      while (true) {
        final remaining = total > 0 ? total - bytes : _maxRangeBytes;
        if (remaining <= 0) break;
        final length = remaining < _maxRangeBytes ? remaining : _maxRangeBytes;
        final request = await client
            .getUrl(uri)
            .timeout(const Duration(seconds: 20));
        request.followRedirects = true;
        request.maxRedirects = 5;
        headers.forEach(request.headers.set);
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        request.headers.set(
          HttpHeaders.rangeHeader,
          'bytes=$bytes-${bytes + length - 1}',
        );
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
        final status = response.statusCode;
        if (status != HttpStatus.ok && status != HttpStatus.partialContent) {
          await response.drain<void>();
          return const MusicCacheDownloadResult.failed();
        }
        if (status == HttpStatus.partialContent) {
          total =
              _totalFromContentRange(
                response.headers.value(HttpHeaders.contentRangeHeader),
              ) ??
              total;
        }
        final type = response.headers.contentType?.mimeType;
        if (type != null && type.isNotEmpty) mime = type;
        await for (final chunk in response.timeout(
          const Duration(seconds: 60),
        )) {
          if (cancelToken?.isCancelled ?? false) {
            cancelled = true;
            break;
          }
          if (chunk.isEmpty) continue;
          sink.add(chunk);
          bytes += chunk.length;
        }
        if (cancelled) break;
        // 上游忽略 Range（200 整段）或不知道总长度时一次就结束。
        if (status != HttpStatus.partialContent || total <= 0) break;
        if (bytes >= total) break;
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

  @override
  Future<void> close() async {}
}

MusicCacheStorage createMusicCacheStorage() => IoMusicCacheStorage();
