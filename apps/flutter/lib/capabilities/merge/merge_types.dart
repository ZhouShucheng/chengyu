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
