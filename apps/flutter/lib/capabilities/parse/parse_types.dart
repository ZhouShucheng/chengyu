import 'dart:async';

import '../../core/media/cancel.dart';
import '../../core/media/plan.dart';

/// 解析请求的宿主配置：语义与 `src/host.ts` 的 `MediaHost` 常量一致。
class ParseHostConfig {
  const ParseHostConfig({
    this.userAgent =
        'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    this.bilibiliUserAgent =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    this.resolveTimeoutMs = 25000,
    this.directTimeoutMs = 45000,
    this.directProbeOrigin = 'http://127.0.0.1:5173',
    this.credentials = const {},
    this.thirdParty,
  });

  final String userAgent;
  final String bilibiliUserAgent;
  final int resolveTimeoutMs;
  final int directTimeoutMs;
  final String directProbeOrigin;

  /// 平台名 → `{ cookie, updatedAt, source }`；由凭据层解密后注入。
  final Map<String, Map<String, dynamic>> credentials;
  final Map<String, dynamic>? thirdParty;

  Map<String, dynamic> toJson() => {
    'userAgent': userAgent,
    'bilibiliUserAgent': bilibiliUserAgent,
    'resolveTimeoutMs': resolveTimeoutMs,
    'directTimeoutMs': directTimeoutMs,
    'directProbeOrigin': directProbeOrigin,
    'credentials': credentials,
    'thirdParty': thirdParty,
  };
}

/// 解析会话状态（例如抖音 ttwid）。只在内存里传递，落盘由调用方决定。
abstract interface class ParseStateStore {
  Map<String, dynamic> snapshot();
  void update(Map<String, dynamic> state);
}

class MemoryParseStateStore implements ParseStateStore {
  MemoryParseStateStore([Map<String, dynamic>? initial])
    : _state = {...?initial};

  Map<String, dynamic> _state;

  @override
  Map<String, dynamic> snapshot() => {..._state};

  @override
  void update(Map<String, dynamic> state) => _state = {...state};
}

/// `POST /api/plan` 的客户端等价物：只解析，不下载、不落盘。
class ParseOptions {
  const ParseOptions({
    this.maxHeight,
    this.fileNameTemplate,
    this.plan = true,
    this.timeout = const Duration(seconds: 45),
  });

  /// 主视频短边上限；null 表示取平台最高档。
  final int? maxHeight;

  /// 自定义文件名模板（video / images / live）；空表示用服务端默认模板。
  final Map<String, String>? fileNameTemplate;

  /// 计划模式：允许凭据与实况探测，返回可下载地址。
  final bool plan;
  final Duration timeout;

  Map<String, dynamic> toJson() => {
    if (maxHeight != null) 'maxHeight': maxHeight,
    if (fileNameTemplate != null && fileNameTemplate!.isNotEmpty)
      'fileNameTemplate': fileNameTemplate,
    if (plan) 'plan': true,
  };
}

enum ParseRedirect { follow, manual }

class ParseHttpRequest {
  const ParseHttpRequest({
    required this.url,
    this.method = 'GET',
    this.headers = const {},
    this.body,
    this.redirect = ParseRedirect.follow,
    this.timeoutMs,
  });

  final String url;
  final String method;
  final Map<String, String> headers;
  final String? body;
  final ParseRedirect redirect;
  final int? timeoutMs;
}

class ParseHttpResponse {
  const ParseHttpResponse({
    required this.status,
    required this.url,
    this.headers = const {},
    this.setCookie = const [],
    this.body = '',
  });

  final int status;
  final String url;
  final Map<String, String> headers;
  final List<String> setCookie;
  final String body;

  Map<String, dynamic> toJson() => {
    'status': status,
    'url': url,
    'headers': headers,
    'setCookie': setCookie,
    'body': body,
  };
}

/// 网络层可替换：设备上用 `HttpClient`，自检用固定样本，不依赖平台。
abstract interface class ParseTransport {
  Future<ParseHttpResponse> send(ParseHttpRequest request);
  Future<void> close();
}

/// 解析能力：三端语义一致，只有实现不同（本地 Dart 解析器 / Web 桩）。
abstract interface class ParseEngine {
  /// 返回下载计划；失败抛 `MediaFailure`。
  Future<MediaPlan> resolve(
    String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  });

  Future<void> close();
}
