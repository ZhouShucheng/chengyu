import 'dart:async';
import 'dart:convert';

import '../../core/media/cancel.dart';
import '../../core/media/failure.dart';
import '../../core/media/plan.dart';
import 'parse_types.dart';

/// `/api/direct` 的 HTTP 响应：只暴露状态码与文本，便于在 VM 上用固定样本测试。
class DirectApiResponse {
  const DirectApiResponse({required this.status, required this.body});

  final int status;
  final String body;
}

/// `/api/direct` 的网络层抽象；Web 实现走同源 fetch，测试注入固定响应。
abstract interface class DirectApiTransport {
  Future<DirectApiResponse> postDirect({
    required Map<String, dynamic> body,
    required Duration timeout,
    CancelToken? cancel,
  });

  Future<void> close();
}

/// 把 `/api/direct` 的 `{ result: DirectResult }` 转为 Flutter 解析结果模型。
///
/// 直链模式固定匿名、不返回 DASH 合流流，所以输出 `progressive` / `image` / `live`
/// 计划；资源的 `fetchUrl` 表示浏览器可跨域保存，`url` 表示可打开的播放地址。
MediaPlan mediaPlanFromDirectResult(Map<String, dynamic> result) {
  final platform = _requiredString(result, 'platform');
  final kindName = _requiredString(result, 'kind');
  final kind = switch (kindName) {
    'video' => MediaPlanKind.video,
    'images' => MediaPlanKind.images,
    'live' => MediaPlanKind.live,
    _ => throw FormatException('未知的 kind: $kindName'),
  };
  final title = _requiredString(result, 'title');
  final rawItems = result['items'];
  if (rawItems is! List) {
    throw const FormatException('直链结果缺少 items');
  }
  final assets = <MediaAsset>[];
  for (final raw in rawItems) {
    if (raw is! Map) throw const FormatException('直链条目不是对象');
    final item = raw.cast<String, dynamic>();
    final index = (item['index'] as num?)?.toInt();
    if (index == null) throw const FormatException('直链条目缺少 index');
    final roleName = _requiredString(item, 'kind');
    final role = switch (roleName) {
      'video' => MediaAssetRole.video,
      'audio' => MediaAssetRole.audio,
      'image' => MediaAssetRole.image,
      _ => throw FormatException('未知的资源类型: $roleName'),
    };
    final label = _requiredString(item, 'label');
    final fileName = _requiredString(item, 'fileName');
    final url = _optionalString(item['url']);
    final fetchUrl = _optionalString(item['fetchUrl']);
    final reason = _optionalString(item['reason']);
    assets.add(
      MediaAsset(
        index: index,
        role: role,
        label: label,
        fileName: fileName,
        url: url,
        fetchUrl: fetchUrl,
        size: (item['size'] as num?)?.toInt(),
        width: (item['width'] as num?)?.toInt(),
        height: (item['height'] as num?)?.toInt(),
        codec: _optionalString(item['codec']),
        bitrate: (item['bitrate'] as num?)?.toInt(),
        hasAudio: role == MediaAssetRole.video,
        unavailableReason: reason,
      ),
    );
  }
  final rawNotices = result['notices'];
  final notices = rawNotices is List
      ? rawNotices.whereType<String>().toList(growable: false)
      : const <String>[];
  final format = switch (kind) {
    MediaPlanKind.images => MediaPlanFormat.image,
    MediaPlanKind.live => MediaPlanFormat.live,
    MediaPlanKind.video => MediaPlanFormat.progressive,
  };
  return MediaPlan(
    platform: platform,
    kind: kind,
    title: title,
    format: format,
    requiresMerge: false,
    authRequired: false,
    notices: notices,
    assets: List.unmodifiable(assets),
    desc: _optionalString(result['desc']),
    author: _optionalString(result['author']),
    cover: _optionalString(result['cover']),
    durationMs: (result['durationMs'] as num?)?.toInt(),
    publishedAt: (result['publishedAt'] as num?)?.toInt(),
    archiveBase: _optionalString(result['archiveBase']),
    qualityFallback: result['qualityFallback'] == true,
    live: result['live'] is Map
        ? (result['live'] as Map).cast<String, dynamic>()
        : null,
  );
}

/// 调用 `/api/direct` 的解析引擎；Web 直接使用，VM 测试可注入假 transport。
class DirectApiParseEngine implements ParseEngine {
  DirectApiParseEngine({required this.transport});

  final DirectApiTransport transport;

  @override
  Future<MediaPlan> resolve(
    String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  }) async {
    final text = input.trim();
    if (text.isEmpty) {
      throw const MediaFailure(
        code: 'BAD_REQUEST',
        message: '请粘贴分享文案或链接',
        action: FailureAction.none,
        retryable: false,
      );
    }
    if (cancel?.isCanceled ?? false) {
      throw _canceledFailure();
    }
    final body = <String, dynamic>{
      'text': text,
      if (options.maxHeight != null) 'maxHeight': options.maxHeight,
      if (options.fileNameTemplate != null &&
          options.fileNameTemplate!.isNotEmpty)
        'fileNameTemplate': options.fileNameTemplate,
    };
    DirectApiResponse response;
    try {
      response = await transport
          .postDirect(body: body, timeout: options.timeout, cancel: cancel)
          .timeout(options.timeout);
    } on MediaFailure {
      rethrow;
    } on TimeoutException {
      throw _failure('TIMEOUT');
    } on CanceledException {
      throw _canceledFailure();
    } catch (_) {
      if (cancel?.isCanceled ?? false) throw _canceledFailure();
      throw const MediaFailure(
        code: 'NETWORK',
        message: '连接解析服务失败，请检查网络后重试',
        action: FailureAction.none,
        retryable: true,
      );
    }
    if (cancel?.isCanceled ?? false) throw _canceledFailure();
    if (response.status >= 200 && response.status < 300) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is! Map) throw const FormatException('响应不是对象');
        final result = decoded['result'];
        if (result is! Map) throw const FormatException('响应缺少 result');
        return mediaPlanFromDirectResult(result.cast<String, dynamic>());
      } on FormatException {
        throw const MediaFailure(
          code: 'BAD_RESPONSE',
          message: '解析服务返回的数据无法识别',
          action: FailureAction.retry,
          retryable: true,
        );
      }
    }
    throw _failureFromResponse(response);
  }

  MediaFailure _failureFromResponse(DirectApiResponse response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        final detail = decoded['error'] is Map ? decoded['error'] : decoded;
        if (detail is Map) {
          return MediaFailure.fromJson(
            detail.cast<String, dynamic>(),
            status: response.status,
          );
        }
      }
    } catch (_) {
      // 非 JSON 错误体沿用状态码
    }
    final code = 'HTTP_${response.status}';
    return MediaFailure(
      code: code,
      message: '解析服务返回 ${response.status}',
      status: response.status,
      action: FailureAction.retry,
      retryable: response.status >= 500,
    );
  }

  MediaFailure _failure(String code) => MediaFailure(
    code: code,
    message: hintFor(code),
    action: actionFor(code),
    retryable: retryableFor(code),
  );

  MediaFailure _canceledFailure() => MediaFailure(
    code: 'CANCELED',
    message: hintFor('CANCELED'),
    action: FailureAction.none,
    retryable: false,
  );

  @override
  Future<void> close() => transport.close();
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('缺少字段 $key');
  }
  return value;
}

String? _optionalString(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  return value;
}
