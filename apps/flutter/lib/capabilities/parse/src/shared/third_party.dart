import 'dart:convert';

import '../models.dart';
import 'json_utils.dart';

String? hostOf(String value) {
  try {
    final uri = Uri.parse(value);
    if (!uri.hasScheme || uri.host.isEmpty) return null;
    return uri.host.toLowerCase();
  } catch (_) {
    return null;
  }
}

void _collectUrls(
  Object? value,
  List<({String url, String key})> out, {
  String key = '',
  int depth = 0,
}) {
  if (depth > 10 || value == null) return;

  if (value is String) {
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(value)) {
      out.add((url: value, key: key));
    }
    return;
  }
  if (value is List) {
    for (final item in value.take(50)) {
      _collectUrls(item, out, key: key, depth: depth + 1);
    }
    return;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      _collectUrls(entry.value, out, key: '${entry.key}', depth: depth + 1);
    }
  }
}

String? _pickVideoUrl(List<({String url, String key})> out) {
  final scored = <({int index, String url, int score})>[];
  for (var i = 0; i < out.length; i += 1) {
    final entry = out[i];
    final key = entry.key.toLowerCase();
    var score = 0;
    if (RegExp(r'video|play|download|media').hasMatch(key)) score += 3;
    if (RegExp(
      r'\.mp4\b|\.m3u8\b|kwaicdn|snssdk|douyinstatic|kwimgs|yximgs',
      caseSensitive: false,
    ).hasMatch(entry.url)) {
      score += 2;
    }
    if (RegExp(
      r'image|cover|avatar|pic|jpg|jpeg|webp|png',
      caseSensitive: false,
    ).hasMatch('$key ${entry.url}')) {
      score -= 2;
    }
    scored.add((index: i, url: entry.url, score: score));
  }
  if (scored.isEmpty) return null;
  scored.sort((a, b) {
    final byScore = b.score - a.score;
    if (byScore != 0) return byScore;
    return a.index - b.index;
  });
  return scored.first.url;
}

String? extractThirdPartyVideoUrl(Object? payload) {
  final candidates = <({String url, String key})>[];
  _collectUrls(payload, candidates);
  return _pickVideoUrl(candidates);
}

class ThirdPartyMotion {
  const ThirdPartyMotion({required this.source, required this.host});

  final String source;
  final String host;
}

Future<ThirdPartyMotion?> fetchThirdPartyMotion(
  String input,
  String platform, {
  required bool Function(String host, String providerHost) isAllowed,
  required ParseAbortSignal signal,
  required MediaHost host,
}) async {
  final settings = host.getThirdParty();
  if (settings == null || !settings.enabled) return null;

  final providerHost = hostOf(settings.baseUrl);
  if (providerHost == null) return null;

  HostResponse response;
  try {
    response = await host.request(
      settings.baseUrl,
      init: HostRequest(
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'accept': 'application/json',
          'authorization': 'Bearer ${settings.apiKey}',
        },
        body: jsonEncode({'url': input, 'platform': platform}),
        signal: signal,
        timeoutMs: 8000,
      ),
    );
  } catch (error) {
    if (signal.aborted) rethrow;
    return null;
  }

  if (!response.ok) {
    response.discard();
    return null;
  }

  Object? payload;
  try {
    payload = response.json();
  } catch (_) {
    return null;
  }

  final source = extractThirdPartyVideoUrl(payload);
  if (source == null) return null;

  final sourceHost = hostOf(source);
  if (sourceHost == null) return null;
  if (!isAllowed(sourceHost, providerHost)) return null;

  return ThirdPartyMotion(source: source, host: sourceHost);
}

/// 让调用方少写一层 map 读取的辅助函数。
Map<String, dynamic>? mapField(Object? value, String key) =>
    asMap(asMap(value)?[key]);
