/// 在线字幕 HTTP 请求（只允许 HTTPS）。
class SubtitleHttpRequest {
  const SubtitleHttpRequest({
    required this.method,
    required this.url,
    this.headers = const {},
    this.body,
    this.timeout = const Duration(seconds: 12),
  });

  final String method;
  final String url;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;
}

class SubtitleHttpResponse {
  const SubtitleHttpResponse({
    required this.status,
    this.headers = const {},
    this.bytes = const <int>[],
  });

  final int status;
  final Map<String, String> headers;
  final List<int> bytes;
}

class SubtitleHttpException implements Exception {
  const SubtitleHttpException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 可替换的网络层：设备端用系统代理 HttpClient，测试注入固定样本。
abstract interface class SubtitleHttpTransport {
  Future<SubtitleHttpResponse> send(SubtitleHttpRequest request);

  Future<void> close();
}
