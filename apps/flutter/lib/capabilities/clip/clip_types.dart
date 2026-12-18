import '../../core/media/cancel.dart';

/// 需要交给本地 Range 代理的媒体来源（只允许计划里已经解析出的地址）。
class ClipSource {
  const ClipSource({
    required this.url,
    this.backupUrls = const [],
    this.headers = const {},
    this.fileName = '',
  });

  final String url;
  final List<String> backupUrls;
  final Map<String, String> headers;
  final String fileName;
}

class ClipProxySession {
  ClipProxySession({
    required this.url,
    required this.totalBytes,
    required this.close,
  });

  final Uri url;
  final int totalBytes;
  final Future<void> Function() close;
}

/// 在设备本机启动临时 HTTP Range 代理，供 ffmpeg / AVFoundation 按需读取片段。
abstract interface class ClipRangeProxy {
  bool get supported;

  Future<ClipProxySession> open({
    required ClipSource source,
    required CancelToken cancel,
    required void Function(int bytes) onBytes,
  });
}

class ClipProxyUnsupported implements Exception {
  const ClipProxyUnsupported(this.message);

  final String message;

  @override
  String toString() => message;
}

class ClipProxyFailure implements Exception {
  const ClipProxyFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ClipProxyFailure($code): $message';
}
