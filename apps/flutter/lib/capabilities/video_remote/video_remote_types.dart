import '../../core/media/cancel.dart';

/// 在线视频播放前的本地准备参数。
class RemoteVideoRequest {
  const RemoteVideoRequest({
    required this.cacheKey,
    required this.url,
    this.backupUrl,
    this.audioUrl,
    this.keyHex,
    this.expectedBytes,
    this.onProgress,
    this.cancel,
  });

  /// 稳定的缓存键（分集 + 清晰度），由来源生成。
  final String cacheKey;
  final String url;
  final String? backupUrl;

  /// 长片的独立音轨；为空时视频文件自带音频。
  final String? audioUrl;

  /// CENC 内容密钥；空表示未加密。
  final String? keyHex;
  final int? expectedBytes;

  /// 0–1；无法得知总大小时一直为 0。
  final void Function(double progress)? onProgress;
  final CancelToken? cancel;
}

class PreparedRemoteVideo {
  const PreparedRemoteVideo({required this.path, required this.sizeBytes});

  final String path;
  final int sizeBytes;
}

/// 在线视频准备失败：页面只根据 [code] 和可读文案提示。
class RemoteVideoFailure implements Exception {
  const RemoteVideoFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'RemoteVideoFailure($code): $message';
}

/// 把远程加密分集下载、解密并重封装到应用缓存。
abstract interface class RemoteVideoPreparer {
  bool get supported;

  Future<PreparedRemoteVideo> prepare(RemoteVideoRequest request);

  /// 只停止当前下载并释放网络客户端，不删除已缓存的明文视频。
  void dispose();

  /// 删除本来源的缓存（清除数据时用）。
  Future<void> clear();
}
