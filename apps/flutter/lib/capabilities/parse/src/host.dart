import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../parse_types.dart';
import 'models.dart';
import 'shared/json_utils.dart';

/// Dart 解析内核的宿主实现：把 `MediaHost` 落到 `ParseTransport`、
/// 内存状态快照与凭据配置上。
class ParseHost implements MediaHost {
  ParseHost({
    required this.config,
    required ParseStateStore state,
    required this.transport,
    required this.signal,
    this.clock,
  }) : _state = Map<String, dynamic>.of(state.snapshot());

  final ParseHostConfig config;
  final ParseTransport transport;
  final ParseAbortSignal signal;
  final int Function()? clock;
  final Map<String, dynamic> _state;

  Map<String, dynamic> exportState() => Map<String, dynamic>.of(_state);

  @override
  String get userAgent => config.userAgent;

  @override
  String get bilibiliUserAgent => config.bilibiliUserAgent;

  @override
  int get resolveTimeoutMs => config.resolveTimeoutMs;

  @override
  int get directTimeoutMs => config.directTimeoutMs;

  @override
  String get directProbeOrigin => config.directProbeOrigin;

  @override
  HostState get state => _HostStateView(this);

  @override
  int now() => clock?.call() ?? DateTime.now().millisecondsSinceEpoch;

  @override
  Future<HostResponse> request(String url, {HostRequest? init}) async {
    final requestSignal = init?.signal;
    final combined = requestSignal == null ? signal : signal.any(requestSignal);
    combined.throwIfAborted();

    var timeoutMs = init?.timeoutMs ?? config.resolveTimeoutMs;
    final deadline = combined.deadline;
    if (deadline != null) {
      final remaining = deadline.difference(DateTime.now()).inMilliseconds;
      if (remaining <= 0) throw TimeoutException('解析超时');
      if (timeoutMs <= 0 || remaining < timeoutMs) timeoutMs = remaining;
    }

    final response = await transport.send(
      ParseHttpRequest(
        url: url,
        method: init?.method ?? 'GET',
        headers: init?.headers ?? const {},
        body: init?.body,
        redirect: (init?.redirectManual ?? false)
            ? ParseRedirect.manual
            : ParseRedirect.follow,
        timeoutMs: timeoutMs,
      ),
    );
    combined.throwIfAborted();
    return HostResponse(
      status: response.status,
      url: response.url,
      headers: {
        for (final entry in response.headers.entries)
          entry.key.toLowerCase(): entry.value,
      },
      setCookie: response.setCookie,
      body: response.body,
    );
  }

  @override
  String hash(String algorithm, String value) {
    final bytes = utf8.encode(value);
    return switch (algorithm) {
      'md5' => md5.convert(bytes).toString(),
      'sha256' => sha256.convert(bytes).toString(),
      _ => throw ArgumentError('不支持的哈希算法：$algorithm'),
    };
  }

  @override
  HostCredential? getCredential(String platform) {
    final raw = asMap(config.credentials[platform]);
    if (raw == null) return null;
    return HostCredential(
      cookie: asString(raw['cookie']),
      updatedAt: asIntOrNull(raw['updatedAt']) ?? 0,
      source: asString(raw['source'], 'file'),
    );
  }

  @override
  HostThirdParty? getThirdParty() {
    final raw = asMap(config.thirdParty);
    if (raw == null) return null;
    return HostThirdParty(
      enabled: asBool(raw['enabled']),
      baseUrl: asString(raw['baseUrl']),
      apiKey: asString(raw['apiKey']),
    );
  }
}

class _HostStateView implements HostState {
  _HostStateView(this._host);

  final ParseHost _host;

  @override
  dynamic get(String key) =>
      _host._state.containsKey(key) ? _host._state[key] : null;

  @override
  void set(String key, dynamic value) {
    _host._state[key] = value;
  }
}
