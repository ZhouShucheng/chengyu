import 'dart:convert';

import 'package:chengyu_app/capabilities/parse/parse_types.dart';
import 'package:chengyu_app/capabilities/parse/src/host.dart';
import 'package:chengyu_app/capabilities/parse/src/models.dart';

class FakeTransport implements ParseTransport {
  FakeTransport(this.handler);

  final Future<ParseHttpResponse> Function(ParseHttpRequest request) handler;
  final List<ParseHttpRequest> requests = [];
  bool closed = false;

  @override
  Future<ParseHttpResponse> send(ParseHttpRequest request) {
    requests.add(request);
    return handler(request);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

ParseHttpResponse jsonResponse(
  String url,
  Object? payload, {
  int status = 200,
  Map<String, String> headers = const {},
  List<String> setCookie = const [],
}) {
  return ParseHttpResponse(
    status: status,
    url: url,
    headers: {'content-type': 'application/json; charset=utf-8', ...headers},
    setCookie: setCookie,
    body: payload is String ? payload : jsonEncode(payload),
  );
}

ParseHttpResponse textResponse(
  String url,
  String body, {
  int status = 200,
  Map<String, String> headers = const {},
}) {
  return ParseHttpResponse(
    status: status,
    url: url,
    headers: headers,
    body: body,
  );
}

ParseHost testHost(
  ParseTransport transport, {
  Map<String, dynamic>? state,
  Map<String, Map<String, dynamic>> credentials = const {},
  Map<String, dynamic>? thirdParty,
  int now = 1700000000000,
}) {
  return ParseHost(
    config: ParseHostConfig(credentials: credentials, thirdParty: thirdParty),
    state: MemoryParseStateStore(state),
    transport: transport,
    signal: ParseAbortSignal(),
    clock: () => now,
  );
}
