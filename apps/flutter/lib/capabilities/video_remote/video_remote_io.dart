import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/media/cancel.dart';
import '../merge/merge.dart';
import '../network/system_proxy.dart';
import 'video_remote_types.dart';

/// Android 上把在线分集下载到应用缓存，再用内置 ffmpeg 解密 / 重封装。
///
/// 不把明文写进下载目录，也不向外部转发媒体字节；缓存按总大小和最近使用
/// 淘汰，退出应用后仍可能保留，方便同一集再次打开。
class IoRemoteVideoPreparer implements RemoteVideoPreparer {
  IoRemoteVideoPreparer({
    MediaMerger? merger,
    SystemProxyResolver? proxyResolver,
    Future<Directory> Function()? directory,
    bool? supported,
  }) : _merger = merger ?? createMediaMerger(),
       _clients = SystemHttpClients(
         resolver: proxyResolver ?? const PlatformSystemProxyResolver(),
         connectionTimeout: const Duration(seconds: 15),
         autoUncompress: false,
       ),
       _directory = directory ?? _defaultDirectory,
       _supportedOverride = supported;

  static const int _maxCacheBytes = 1 << 30; // 1 GiB
  static const int _maxCacheAgeDays = 7;

  final MediaMerger _merger;
  final SystemHttpClients _clients;
  final Future<Directory> Function() _directory;
  final bool? _supportedOverride;
  bool _closed = false;

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/hongguo-cache');
  }

  @override
  bool get supported =>
      _supportedOverride ?? (Platform.isAndroid && _merger.supported);

  @override
  Future<PreparedRemoteVideo> prepare(RemoteVideoRequest request) async {
    if (!supported) {
      throw const RemoteVideoFailure(
        'UNSUPPORTED_PLATFORM',
        '当前平台暂不支持在线视频解密播放。',
      );
    }
    _checkCancelled(request.cancel);
    final key = request.keyHex?.trim() ?? '';
    if (key.isNotEmpty && !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(key)) {
      throw const RemoteVideoFailure('BAD_KEY', '这部短剧的密钥格式不正确。');
    }
    final dir = await _directory();
    await dir.create(recursive: true);
    final stem = sha256.convert(utf8.encode(request.cacheKey)).toString();
    final clear = File('${dir.path}/$stem.mp4');
    if (await clear.exists() && await clear.length() > 0) {
      await _touch(clear);
      request.onProgress?.call(1);
      return PreparedRemoteVideo(
        path: clear.path,
        sizeBytes: await clear.length(),
      );
    }
    await _cleanup(dir, keepStem: stem);

    final encrypted = File('${dir.path}/$stem.enc.mp4');
    final encryptedAudio = request.audioUrl == null || request.audioUrl!.isEmpty
        ? null
        : File('${dir.path}/$stem.audio.enc.mp4');
    try {
      try {
        await _download(
          request.url,
          encrypted,
          onProgress: request.onProgress,
          expectedBytes: request.expectedBytes,
          cancel: request.cancel,
        );
      } catch (error) {
        if (error is RemoteVideoFailure && error.code == 'CANCELLED') {
          rethrow;
        }
        final backup = request.backupUrl?.trim() ?? '';
        if (backup.isEmpty) rethrow;
        await _download(
          backup,
          encrypted,
          onProgress: request.onProgress,
          expectedBytes: request.expectedBytes,
          cancel: request.cancel,
        );
      }
      if (encryptedAudio != null) {
        await _download(
          request.audioUrl!,
          encryptedAudio,
          onProgress: request.onProgress,
          cancel: request.cancel,
        );
      }
      _checkCancelled(request.cancel);
      await _merger.decryptCenc(
        video: encrypted.path,
        audio: encryptedAudio?.path,
        keyHex: key,
        output: clear.path,
      );
      if (!await clear.exists() || await clear.length() <= 0) {
        throw const RemoteVideoFailure('PREPARE_FAILED', '视频解密后没有生成可播放文件。');
      }
      request.onProgress?.call(1);
      return PreparedRemoteVideo(
        path: clear.path,
        sizeBytes: await clear.length(),
      );
    } on RemoteVideoFailure {
      rethrow;
    } on MergeFailure catch (error) {
      throw RemoteVideoFailure(
        'DECRYPT_FAILED',
        error.message.isEmpty ? '视频解密失败。' : '视频解密失败：${error.message}',
      );
    } on TimeoutException {
      throw const RemoteVideoFailure('TIMEOUT', '视频下载超时，检查网络后重试。');
    } on SocketException {
      throw const RemoteVideoFailure('NETWORK', '视频下载失败，检查网络后重试。');
    } on HttpException {
      throw const RemoteVideoFailure('NETWORK', '视频下载失败，稍后重试。');
    } catch (error) {
      throw RemoteVideoFailure('PREPARE_FAILED', '播放准备失败：$error');
    } finally {
      await _deleteQuietly(encrypted);
      if (encryptedAudio != null) await _deleteQuietly(encryptedAudio);
    }
  }

  void _checkCancelled(CancelToken? cancel) {
    if (_closed || (cancel?.isCanceled ?? false)) {
      throw const RemoteVideoFailure('CANCELLED', '播放准备已取消。');
    }
  }

  Future<void> _download(
    String rawUrl,
    File target, {
    void Function(double progress)? onProgress,
    int? expectedBytes,
    CancelToken? cancel,
  }) async {
    _checkCancelled(cancel);
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const RemoteVideoFailure('BAD_URL', '视频地址无效。');
    }
    final part = File('${target.path}.part');
    await _deleteQuietly(part);
    final client = await _clients.clientFor(uri);
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 20));
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.drain<void>();
      throw RemoteVideoFailure(
        'HTTP_${response.statusCode}',
        '视频下载失败（HTTP ${response.statusCode}）。',
      );
    }
    final total = response.contentLength > 0
        ? response.contentLength
        : (expectedBytes ?? 0);
    var received = 0;
    var completed = false;
    final sink = part.openWrite();
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        _checkCancelled(cancel);
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0, 0.98).toDouble());
        }
      }
      if (received <= 0) {
        throw const RemoteVideoFailure('EMPTY', '视频下载为空，稍后重试。');
      }
      await sink.flush();
      await sink.close();
      await part.rename(target.path);
      completed = true;
    } finally {
      if (!completed) {
        try {
          await sink.close();
        } catch (_) {}
        await _deleteQuietly(part);
      }
    }
  }

  Future<void> _cleanup(Directory dir, {required String keepStem}) async {
    final entries = <File>[];
    var total = 0;
    final cutoff = DateTime.now().subtract(
      const Duration(days: _maxCacheAgeDays),
    );
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith(keepStem)) {
        entries.add(entity);
        total += await entity.length();
        continue;
      }
      if (name.endsWith('.part') || name.endsWith('.enc.mp4')) {
        await _deleteQuietly(entity);
        continue;
      }
      final stat = await entity.stat();
      if (stat.modified.isBefore(cutoff)) {
        await _deleteQuietly(entity);
        continue;
      }
      entries.add(entity);
      total += stat.size;
    }
    if (total <= _maxCacheBytes) return;
    entries.sort((a, b) {
      try {
        return FileStat.statSync(a.path).modified
            .compareTo(FileStat.statSync(b.path).modified);
      } catch (_) {
        return 0;
      }
    });
    for (final file in entries) {
      if (file.path.split(Platform.pathSeparator).last.startsWith(keepStem)) {
        continue;
      }
      final size = await file.length();
      await _deleteQuietly(file);
      total -= size;
      if (total <= _maxCacheBytes) break;
    }
  }

  Future<void> _touch(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } catch (_) {}
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  @override
  void dispose() {
    _closed = true;
    _clients.close();
  }

  @override
  Future<void> clear() async {
    dispose();
    try {
      final dir = await _directory();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

RemoteVideoPreparer createRemoteVideoPreparer() => IoRemoteVideoPreparer();
