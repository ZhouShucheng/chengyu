import 'dart:async';
import 'dart:convert';

import '../../core/media/cancel.dart';
import '../web/web_dom.dart';
import '../web/web_http.dart';
import 'direct_plan.dart';
import 'parse_types.dart';

/// Web 端解析：浏览器不能直连平台接口（无 CORS），统一调用同源 `/api/direct`。
class WebDirectApiTransport implements DirectApiTransport {
  WebDirectApiTransport();

  @override
  Future<DirectApiResponse> postDirect({
    required Map<String, dynamic> body,
    required Duration timeout,
    CancelToken? cancel,
  }) async {
    if (cancel?.isCanceled ?? false) throw const CanceledException();
    final headers = <String, String>{};
    final token = _legacyToken();
    if (token != null) headers['authorization'] = 'Bearer $token';
    final result = await webFetchJson(
      url: '/api/direct',
      method: 'POST',
      headers: headers,
      jsonBody: body,
      withCredentials: true,
      timeout: timeout,
    );
    return DirectApiResponse(status: result.status, body: result.body);
  }

  @override
  Future<void> close() async {}

  /// 兼容旧 Web 设置里保存的解析服务 Token；新站点优先使用同源登录 Cookie。
  String? _legacyToken() {
    for (final key in const ['toolbox:resolver', 'chengyu:resolver']) {
      final raw = readWebLocalStorage(key);
      if (raw == null || raw.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final token = _normalizeToken('${decoded['token'] ?? ''}');
        if (token.isNotEmpty) return token;
      } catch (_) {
        // 旧配置损坏时继续尝试下一个键
      }
    }
    return null;
  }

  String _normalizeToken(String value) => value
      .trim()
      .replaceFirst(RegExp(r'^bearer\s+', caseSensitive: false), '')
      .replaceFirst(
        RegExp(r'^(?:resolver_token|token)\s*[:：=]\s*', caseSensitive: false),
        '',
      )
      .trim();
}

ParseEngine createParseEngine({ParseHostConfig Function()? hostProvider}) =>
    DirectApiParseEngine(transport: WebDirectApiTransport());
