import 'dart:convert';

import '../models.dart';
import '../shared/json_utils.dart';

const String _stateKey = 'ttwid';
const int _ttlMs = 7 * 24 * 60 * 60 * 1000;
const String _registerUrl = 'https://ttwid.bytedance.com/ttwid/union/register/';

({String value, int fetchedAt})? _readState(MediaHost host) {
  try {
    final parsed = asMap(host.state.get(_stateKey));
    if (parsed == null) return null;
    final value = parsed['value'];
    final fetchedAt = parsed['fetchedAt'];
    if (value is! String || fetchedAt is! num) return null;
    return (value: value, fetchedAt: fetchedAt.toInt());
  } catch (_) {
    return null;
  }
}

Future<String> getTtwid(ParseAbortSignal signal, MediaHost host) async {
  final state = _readState(host);
  if (state != null && host.now() - state.fetchedAt < _ttlMs) {
    return state.value;
  }
  return refreshTtwid(signal, host);
}

Future<String> refreshTtwid(ParseAbortSignal signal, MediaHost host) async {
  String redirectUrl;
  try {
    final response = await host.request(
      _registerUrl,
      init: HostRequest(
        method: 'POST',
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'region': 'cn',
          'aid': 1768,
          'needFid': false,
          'service': 'www.ixigua.com',
          'migrate_info': {'ticket': '', 'source': 'node'},
          'cbUrlProtocol': 'https',
          'union': true,
        }),
        signal: signal,
        timeoutMs: 12000,
      ),
    );
    final payload = asMap(response.json());
    final candidate = asStringOrNull(payload?['redirect_url']);
    if (!response.ok || candidate == null || candidate.isEmpty) {
      throw const ParseAppError('TTWID_FAILED', '获取访问标识失败');
    }
    redirectUrl = candidate;
  } on ParseAppError {
    rethrow;
  } catch (_) {
    throw const ParseAppError('TTWID_FAILED', '获取访问标识失败，请稍后重试');
  }

  final callback = await host.request(
    redirectUrl,
    init: HostRequest(signal: signal, timeoutMs: 12000),
  );
  callback.discard();
  String? cookie;
  for (final item in callback.setCookie) {
    if (item.startsWith('ttwid=')) {
      cookie = item;
      break;
    }
  }
  final value = cookie?.substring('ttwid='.length).split(';').first;
  if (value == null || value.isEmpty) {
    throw const ParseAppError('TTWID_FAILED', '访问标识格式异常');
  }

  host.state.set(_stateKey, {'value': value, 'fetchedAt': host.now()});
  return value;
}

void resetTtwidCache([MediaHost? host]) {
  if (host == null) return;
  try {
    host.state.set(_stateKey, null);
  } catch (_) {
    // 清理失败不影响后续解析
  }
}
