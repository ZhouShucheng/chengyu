import 'dart:async';

import '../../core/media/cancel.dart';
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
    final result = await webFetchJson(
      url: '/api/direct',
      method: 'POST',
      jsonBody: body,
      withCredentials: true,
      timeout: timeout,
    );
    return DirectApiResponse(status: result.status, body: result.body);
  }

  @override
  Future<void> close() async {}
}

ParseEngine createParseEngine({ParseHostConfig Function()? hostProvider}) =>
    DirectApiParseEngine(transport: WebDirectApiTransport());
