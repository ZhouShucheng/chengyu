import 'package:flutter/foundation.dart';

import '../../core/media/cancel.dart';

/// 在线视频磁盘缓存默认上限：3 GB（3072 MB）。
const int defaultRemoteVideoCacheLimitMb = 3072;

/// 在线视频磁盘缓存最大可配置上限：100 GB。
const int maxRemoteVideoCacheLimitMb = 102400;

/// 在线视频缓存单块大小：512 KB。
const int remoteVideoCacheChunkBytes = 512 * 1024;

/// 在线视频流的交付格式：单文件 MP4，或长片独立音轨用的本地 DASH。
enum RemoteVideoFormat { progressive, dash }

/// 写入缓存索引的展示元数据（不含直链 URL、Cookie 或内容密钥）。
class RemoteVideoCacheMeta {
  const RemoteVideoCacheMeta({
    this.seriesId = '',
    this.episodeIndex = 0,
    this.episodeId = '',
    this.title = '',
    this.coverUrl,
    this.qualityId = '',
    this.qualityLabel = '',
    this.sourceId = 'hongguo',
    this.sourceLabel = '红果短剧',
    this.durationMs = 0,
  });

  final String seriesId;
  final int episodeIndex;
  final String episodeId;
  final String title;
  final String? coverUrl;
  final String qualityId;
  final String qualityLabel;
  final String sourceId;
  final String sourceLabel;
  final int durationMs;
}

/// 一条已缓存的在线视频分集记录。
class RemoteVideoCacheEntry {
  const RemoteVideoCacheEntry({
    required this.key,
    required this.hash,
    this.seriesId = '',
    this.episodeIndex = 0,
    this.episodeId = '',
    this.title = '',
    this.coverUrl,
    this.qualityId = '',
    this.qualityLabel = '',
    this.sourceId = 'hongguo',
    this.sourceLabel = '红果短剧',
    this.durationMs = 0,
    this.totalSize = 0,
    this.cachedBytes = 0,
    this.lastAccessMs = 0,
    this.updatedMs = 0,
  });

  final String key;
  final String hash;
  final String seriesId;
  final int episodeIndex;
  final String episodeId;
  final String title;
  final String? coverUrl;
  final String qualityId;
  final String qualityLabel;
  final String sourceId;
  final String sourceLabel;
  final int durationMs;
  final int totalSize;
  final int cachedBytes;
  final int lastAccessMs;
  final int updatedMs;

  double get ratio => totalSize > 0
      ? (cachedBytes / totalSize).clamp(0.0, 1.0).toDouble()
      : 0.0;

  bool get complete => totalSize > 0 && cachedBytes >= totalSize;
}

/// 供页面查看与清理在线视频缓存的控制器。
abstract class RemoteVideoCacheController extends ChangeNotifier {
  bool get supported;
  bool get loaded;
  List<RemoteVideoCacheEntry> get entries;
  int get totalBytes;
  int get maxBytes;

  Future<void> load();
  Future<void> refresh();
  Future<void> setMaxBytes(int bytes);
  Future<void> remove(String key);
  Future<void> clear();
}

/// 格式化字节数为可读文本（如 `18.5 MB` / `1.2 GB`）。
String formatRemoteVideoCacheBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    final mb = bytes / (1024 * 1024);
    return mb >= 100 ? '${mb.round()} MB' : '${mb.toStringAsFixed(1)} MB';
  }
  final gb = bytes / (1024 * 1024 * 1024);
  return '${gb.toStringAsFixed(gb >= 10 ? 1 : 2)} GB';
}

/// 格式化缓存上限（MB）。
String formatRemoteVideoCacheLimitMb(int mb) {
  if (mb <= 0) return '已关闭';
  if (mb >= 1024 && mb % 1024 == 0) return '${mb ~/ 1024} GB';
  if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
  return '$mb MB';
}

/// 在线视频流式打开参数。
class RemoteVideoRequest {
  const RemoteVideoRequest({
    required this.cacheKey,
    required this.url,
    this.backupUrl,
    this.audioUrl,
    this.keyHex,
    this.expectedBytes,
    this.duration,
    this.width = 0,
    this.height = 0,
    this.bitrate = 0,
    this.codec = '',
    this.meta,
    this.onProgress,
    this.cancel,
  });

  /// 来源生成的稳定键（分集 + 清晰度），作为磁盘缓存主键（不存 URL 和密钥）。
  final String cacheKey;
  final String url;
  final String? backupUrl;

  /// 长片的独立音轨；为空时视频文件自带音频。
  final String? audioUrl;

  /// CENC 内容密钥；空表示未加密。
  final String? keyHex;
  final int? expectedBytes;
  final Duration? duration;
  final int width;
  final int height;
  final int bitrate;
  final String codec;

  /// 缓存页展示用的剧集元数据（不含直链与密钥）。
  final RemoteVideoCacheMeta? meta;

  /// 保留接口字段；渐进播放不再等待整集进度。
  final void Function(double progress)? onProgress;
  final CancelToken? cancel;
}

/// 在线视频流：持有本机回环 HTTP 服务与按需解密缓存。
abstract interface class RemoteVideoStream {
  Uri get uri;

  RemoteVideoFormat get format;

  /// 预取开头一段（下一集预取 4 秒），可在切集前提前解密好前缀。
  Future<void> prefetch(Duration duration, {CancelToken? cancel});

  /// 播放器进度与播放意图变化；用于 20 秒前向缓冲与暂停停止拉取。
  ///
  /// [seek] 为 true 时无视距离立即递增连接代次，淘汰旧的顺序长连接。
  void updatePlaybackState(
    Duration position, {
    required bool playing,
    bool seek = false,
  });

  Future<void> close();
}

/// 在线视频流式来源失败：页面只根据 [code] 和可读文案提示。
class RemoteVideoFailure implements Exception {
  const RemoteVideoFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'RemoteVideoFailure($code): $message';
}

/// 把远程加密分集打开成本机回环渐进流。
abstract interface class RemoteVideoStreamer {
  bool get supported;

  Future<RemoteVideoStream> open(RemoteVideoRequest request);

  /// 关闭当前所有打开的流并释放网络客户端。
  void dispose();

  /// 清理磁盘中的在线视频缓存块。
  Future<void> clear();
}
