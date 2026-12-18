import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart';

/// Web 能力层共用的 fetch 文本请求结果。
class WebHttpResult {
  const WebHttpResult({required this.status, required this.body});

  final int status;
  final String body;
}

/// 同源 / 跨源 fetch：JSON 请求。`credentials: include` 由调用方决定。
Future<WebHttpResult> webFetchJson({
  required String url,
  required String method,
  Map<String, String> headers = const {},
  Object? jsonBody,
  bool withCredentials = false,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final requestHeaders = <String, String>{...headers};
  var bodyText = '';
  if (jsonBody != null) {
    requestHeaders['content-type'] = 'application/json';
    bodyText = jsonEncode(jsonBody);
  }
  final jsHeaders = Headers();
  requestHeaders.forEach((key, value) {
    jsHeaders.set(key, value);
  });
  final init = RequestInit(
    method: method,
    headers: jsHeaders,
    credentials: withCredentials ? 'include' : 'same-origin',
  );
  if (jsonBody != null) {
    init.body = bodyText.toJS;
  }
  final future = window.fetch(url.toJS, init).toDart.then((response) async {
    final text = await response.text().toDart;
    return WebHttpResult(status: response.status, body: text.toDart);
  });
  return future.timeout(timeout);
}

/// 原始响应器版本：需要看状态 / 响应体但不想处理 JSON 时使用。
Future<Response> webFetch({
  required String url,
  String method = 'GET',
  Map<String, String> headers = const {},
  String? body,
  String? referrerPolicy,
  RequestCredentials? credentials,
  AbortSignal? signal,
  Duration timeout = const Duration(seconds: 45),
}) {
  final jsHeaders = Headers();
  headers.forEach((key, value) {
    jsHeaders.set(key, value);
  });
  final init = RequestInit(method: method, headers: jsHeaders);
  if (body != null) init.body = body.toJS;
  if (referrerPolicy != null) init.referrerPolicy = referrerPolicy;
  if (credentials != null) init.credentials = credentials;
  if (signal != null) init.signal = signal;
  return window.fetch(url.toJS, init).toDart.timeout(timeout);
}
