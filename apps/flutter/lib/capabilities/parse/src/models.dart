import 'dart:async';
import 'dart:convert';

import '../../../core/media/cancel.dart';

/// 解析内核的数据模型：与 `apps/services/media-resolver/src/platform.ts`、
/// `host.ts` 保持一致；只依赖 Dart 核心库与取消令牌。
enum MediaKind { video, image, audio }

class LiveInfo {
  const LiveInfo({
    required this.detected,
    required this.motionAvailable,
    this.provider,
    this.reason,
  });

  final bool detected;
  final bool motionAvailable;
  final String? provider;
  final String? reason;

  Map<String, dynamic> toJson() => {
    'detected': detected,
    'motionAvailable': motionAvailable,
    if (provider != null) 'provider': provider,
    if (reason != null) 'reason': reason,
  };
}

class DirectInfo {
  DirectInfo({this.openUrl, this.fetchUrl, this.size, this.reason});

  String? openUrl;
  String? fetchUrl;
  int? size;
  String? reason;
}

class MediaSource {
  MediaSource({
    required this.index,
    required this.kind,
    required this.label,
    required this.fileNameBase,
    required this.source,
    this.direct,
    this.allowedHost,
    this.fallbackSources,
    this.audioSource,
    this.audioFallbackSources,
    this.segmentSources,
    this.audioDirect = false,
    this.extractFromBase,
    this.extractVideoSource,
    this.maxHeight,
    this.size,
    this.width,
    this.height,
    this.codec,
    this.bitrate,
  });

  int index;
  MediaKind kind;
  String label;
  String fileNameBase;
  String source;
  DirectInfo? direct;

  /// 非直链模式下来自平台响应 / 估算的文件大小（字节）。
  int? size;
  String? allowedHost;
  List<String>? fallbackSources;
  String? audioSource;
  List<String>? audioFallbackSources;
  List<String>? segmentSources;
  bool audioDirect;
  String? extractFromBase;
  String? extractVideoSource;
  int? maxHeight;

  /// 分辨率 / 编码 / 码率（bps）；用于结果卡的选择器与默认档位。
  int? width;
  int? height;
  String? codec;
  int? bitrate;
}

class CoverCandidate {
  const CoverCandidate({
    required this.kind,
    this.source,
    required this.fileNameBase,
  });

  final String kind;
  final String? source;
  final String fileNameBase;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    if (source != null) 'source': source,
    'fileNameBase': fileNameBase,
  };
}

class ResolvedMedia {
  ResolvedMedia({
    required this.platform,
    required this.kind,
    required this.title,
    required this.items,
    this.desc,
    this.author,
    this.cover,
    this.coverCandidates,
    this.durationMs,
    this.publishedAt,
    this.live,
    this.qualityFallback = false,
    this.directNotices,
  });

  String platform;
  String kind;
  String title;
  String? desc;
  String? author;
  String? cover;
  List<CoverCandidate>? coverCandidates;
  int? durationMs;
  int? publishedAt;
  LiveInfo? live;
  bool qualityFallback;
  List<String>? directNotices;
  List<MediaSource> items;
}

class ResolveOptions {
  const ResolveOptions({
    this.maxHeight,
    this.direct = false,
    this.plan = false,
  });

  final int? maxHeight;
  final bool direct;
  final bool plan;
}

class HostCredential {
  const HostCredential({
    required this.cookie,
    required this.updatedAt,
    required this.source,
  });

  final String cookie;
  final int updatedAt;
  final String source;
}

class HostThirdParty {
  const HostThirdParty({
    required this.enabled,
    required this.baseUrl,
    required this.apiKey,
  });

  final bool enabled;
  final String baseUrl;
  final String apiKey;
}

class HostRequest {
  const HostRequest({
    this.method = 'GET',
    this.headers = const {},
    this.body,
    this.redirectManual = false,
    this.signal,
    this.timeoutMs,
  });

  final String method;
  final Map<String, String> headers;
  final String? body;
  final bool redirectManual;
  final ParseAbortSignal? signal;
  final int? timeoutMs;
}

class HostResponse {
  HostResponse({
    required this.status,
    required this.url,
    required this.headers,
    this.setCookie = const [],
    this.body = '',
  });

  final int status;
  final String url;
  final Map<String, String> headers;
  final List<String> setCookie;
  final String body;

  bool get ok => status >= 200 && status < 300;

  String? header(String name) => headers[name.toLowerCase()];

  String text() => body;

  dynamic json() => jsonDecode(body);

  void discard() {}
}

abstract interface class HostState {
  dynamic get(String key);
  void set(String key, dynamic value);
}

abstract interface class MediaHost {
  String get userAgent;
  String get bilibiliUserAgent;
  int get resolveTimeoutMs;
  int get directTimeoutMs;
  String get directProbeOrigin;
  HostState get state;
  int now();
  Future<HostResponse> request(String url, {HostRequest? init});
  String hash(String algorithm, String value);
  HostCredential? getCredential(String platform);
  HostThirdParty? getThirdParty();
}

/// 解析取消/超时信号；与 JS 的 AbortSignal 等价但不需要计时器。
class ParseAbortSignal {
  ParseAbortSignal({this.cancel, this.deadline});

  final CancelToken? cancel;
  final DateTime? deadline;

  bool get aborted =>
      (cancel?.isStopped ?? false) ||
      (deadline != null && !DateTime.now().isBefore(deadline!));

  bool get timedOut => deadline != null && !DateTime.now().isBefore(deadline!);

  ParseAbortSignal withTimeout(int ms) {
    final next = DateTime.now().add(Duration(milliseconds: ms));
    final current = deadline;
    return ParseAbortSignal(
      cancel: cancel,
      deadline: current != null && current.isBefore(next) ? current : next,
    );
  }

  ParseAbortSignal any(ParseAbortSignal other) {
    final a = deadline;
    final b = other.deadline;
    DateTime? next;
    if (a == null) {
      next = b;
    } else if (b == null) {
      next = a;
    } else {
      next = a.isBefore(b) ? a : b;
    }
    return ParseAbortSignal(cancel: cancel ?? other.cancel, deadline: next);
  }

  void throwIfAborted() {
    if (!aborted) return;
    if ((cancel?.isCanceled ?? false) ||
        (timedOut == false && (cancel?.isStopped ?? false))) {
      throw const ParseAbortedException(canceled: true);
    }
    throw TimeoutException('解析超时');
  }
}

abstract interface class PlatformParser {
  String get id;
  List<String> get hosts;
  bool matches(String input);
  Future<ResolvedMedia> resolve(
    String input,
    ParseAbortSignal signal,
    ResolveOptions options,
    MediaHost host,
  );
}

class ParseAbortedException implements Exception {
  const ParseAbortedException({this.canceled = false});

  final bool canceled;

  @override
  String toString() => canceled ? '解析已取消' : '解析已中止';
}

/// 解析器错误：沿用 `AppError` 的 code / message / status 语义。
class ParseAppError implements Exception {
  const ParseAppError(this.code, this.message, [this.status = 502]);

  final String code;
  final String message;
  final int status;

  @override
  String toString() => 'ParseAppError($code): $message';
}
