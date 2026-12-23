import 'dart:io';

import 'package:flutter/services.dart';

/// 解析系统对目标地址的代理决定：返回 Dart `HttpClient.findProxy` 可用的
/// PAC 规则（`DIRECT` 或 `PROXY host:port`）。
///
/// Android 上由原生读取系统 `ProxySelector` / 当前网络 `LinkProperties`，
/// 应用不自行决定直连还是代理。
abstract interface class SystemProxyResolver {
  Future<String> resolve(Uri uri);
}

const String systemProxyDirect = 'DIRECT';

class AndroidSystemProxyResolver implements SystemProxyResolver {
  const AndroidSystemProxyResolver();

  static const MethodChannel _channel = MethodChannel('chengyu/network_proxy');

  @override
  Future<String> resolve(Uri uri) async {
    try {
      final raw = await _channel.invokeMethod<String>('resolveProxy', {
        'url': uri.toString(),
      });
      final rule = _normalizeProxyRule(raw);
      if (rule != null) return rule;
    } on MissingPluginException {
      // 宿主测试没有原生通道时回退到环境代理配置。
    } on PlatformException {
      // 原生查询失败时回退到环境代理配置。
    } catch (_) {
      // 避免网络请求因代理查询异常直接中断。
    }
    return _environmentProxyRule(uri);
  }
}

/// 生产默认解析器：Android 走系统通道，其它 IO 平台沿用 Dart 环境代理配置。
class PlatformSystemProxyResolver implements SystemProxyResolver {
  const PlatformSystemProxyResolver();

  @override
  Future<String> resolve(Uri uri) async {
    if (Platform.isAndroid) {
      return const AndroidSystemProxyResolver().resolve(uri);
    }
    return _environmentProxyRule(uri);
  }
}

String _environmentProxyRule(Uri uri) =>
    _normalizeProxyRule(HttpClient.findProxyFromEnvironment(uri)) ??
    systemProxyDirect;

String? _normalizeProxyRule(String? raw) {
  final rule = raw?.trim() ?? '';
  if (rule.isEmpty) return null;
  if (rule == systemProxyDirect) return rule;
  if (rule.startsWith('PROXY ') && rule.length > 'PROXY '.length) {
    return rule;
  }
  return null;
}

/// 按系统代理规则复用 `HttpClient` 的池。
///
/// `HttpClient.findProxy` 是同步回调，而原生代理查询是异步的，所以先异步
/// 取得系统规则，再按规则缓存独立的客户端。系统规则变化时会创建新客户端，
/// 不会把直连或某个代理地址写死在应用里。
class SystemHttpClients {
  SystemHttpClients({
    this.resolver = const PlatformSystemProxyResolver(),
    this.connectionTimeout,
    this.autoUncompress = true,
  });

  final SystemProxyResolver resolver;
  final Duration? connectionTimeout;
  final bool autoUncompress;

  final Map<String, HttpClient> _clients = {};
  bool _closed = false;

  Future<HttpClient> clientFor(Uri uri) async {
    if (_closed) throw StateError('HTTP 客户端已关闭');
    final raw = await resolver.resolve(uri);
    if (_closed) throw StateError('HTTP 客户端已关闭');
    final rule = _normalizeProxyRule(raw) ?? systemProxyDirect;
    final existing = _clients[rule];
    if (existing != null) return existing;
    final client = HttpClient();
    if (connectionTimeout != null) {
      client.connectionTimeout = connectionTimeout!;
    }
    client.autoUncompress = autoUncompress;
    client.findProxy = (_) => rule;
    _clients[rule] = client;
    return client;
  }

  void close() {
    _closed = true;
    for (final client in _clients.values) {
      client.close(force: true);
    }
    _clients.clear();
  }
}

/// 创建一个按 Android 系统代理决定路由的独立 `HttpClient`。
Future<HttpClient> createSystemHttpClient(
  Uri uri, {
  SystemProxyResolver resolver = const PlatformSystemProxyResolver(),
  Duration? connectionTimeout,
  bool autoUncompress = true,
}) async {
  final raw = await resolver.resolve(uri);
  final rule = _normalizeProxyRule(raw) ?? systemProxyDirect;
  final client = HttpClient();
  if (connectionTimeout != null) {
    client.connectionTimeout = connectionTimeout;
  }
  client.autoUncompress = autoUncompress;
  client.findProxy = (_) => rule;
  return client;
}
