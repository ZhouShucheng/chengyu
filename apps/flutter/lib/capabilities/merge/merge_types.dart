/// 音视频处理能力：合流与无损抽轨。
abstract interface class MediaMerger {
  /// 当前平台是否可用（Web / 未打包时返回 false）。
  bool get supported;

  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  });

  Future<void> extractAudio({required String video, required String output});

  /// 按时间范围无损复制片段；[input] 可以是本地文件或本机回环 HTTP 代理地址。
  Future<void> trim({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
  });

  /// 解密 CENC（cenc-aes-ctr）分集并重封装成明文 MP4。
  ///
  /// [audio] 只在长片使用独立音轨时提供；[keyHex] 是 16 字节 AES 密钥的
  /// 32 位十六进制字符串。输入和输出都必须是应用缓存目录内的本地文件。
  Future<void> decryptCenc({
    required String video,
    required String output,
    required String keyHex,
    String? audio,
  });

  /// 返回 `ffmpeg version …` 一行，用于设备自检。
  Future<String> version();
}

class MergeFailure implements Exception {
  const MergeFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'MergeFailure($code): $message';
}
