import '../../core/media/cancel.dart';

export '../../core/media/cancel.dart' show CancelToken, CanceledException;

/// 下载能力的三端通用类型。
class DownloadRequest {
  const DownloadRequest({
    required this.url,
    required this.targetPath,
    this.headers = const {},
    this.backupUrls = const [],
    this.expectedSize,
    this.connections = 4,
    this.chunkMinBytes = 4 * 1024 * 1024,
  });

  final String url;
  final String targetPath;
  final Map<String, String> headers;

  /// 主地址失败或迟迟无响应时，下载器会错峰探测备用地址并优先使用可用地址。
  final List<String> backupUrls;

  /// 平台给出的预估大小，仅作上限与提示；实际大小以响应头为准。
  final int? expectedSize;

  /// 分块并发数；1 表示不分块。
  final int connections;

  /// 小于该体积不分块。
  final int chunkMinBytes;
}

class DownloadResult {
  const DownloadResult({required this.path, required this.bytes});

  final String path;
  final int bytes;
}

/// 用户取消或暂停。
class DownloadCanceled implements Exception {
  const DownloadCanceled({this.paused = false});

  final bool paused;
}

/// 下载失败：`code` 与解析错误码同构，便于 UI 统一处理。
class DownloadFailure implements Exception {
  const DownloadFailure(this.code, this.message, {this.retryable = true});

  final String code;
  final String message;
  final bool retryable;

  @override
  String toString() => 'DownloadFailure($code): $message';
}

typedef DownloadProgress = void Function(int received, int total);

abstract interface class Downloader {
  Future<DownloadResult> download(
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  });

  /// 清理上次失败的临时文件。
  Future<void> cleanup(String targetPath);
}
