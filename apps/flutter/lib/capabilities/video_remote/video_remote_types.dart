import '../../core/media/cancel.dart';

/// 在线视频流的交付格式：单文件 MP4，或长片独立音轨用的本地 DASH。
enum RemoteVideoFormat { progressive, dash }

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
    this.onProgress,
    this.cancel,
  });

  /// 来源生成的稳定键（分集 + 清晰度），用于日志外部分析与测试定位。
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

  /// 播放器进度与播放态变化；用于 20 秒前向缓冲与暂停停止拉取。
  void updatePlaybackState(Duration position, {required bool playing});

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

  /// 清理旧版本遗留的整集明文缓存（兼容旧目录）。
  Future<void> clear();
}
