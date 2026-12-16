import 'dart:async';

import '../models.dart';

class DirectProbe {
  const DirectProbe({
    required this.ok,
    required this.fetchable,
    required this.finalUrl,
    this.size,
    this.contentType,
  });

  final bool ok;
  final bool fetchable;
  final String finalUrl;
  final int? size;
  final String? contentType;

  DirectProbe copyWith({String? finalUrl}) => DirectProbe(
    ok: ok,
    fetchable: fetchable,
    finalUrl: finalUrl ?? this.finalUrl,
    size: size,
    contentType: contentType,
  );
}

int? parseTotalSize(HostResponse response) {
  final range = response.header('content-range');
  final match = range != null ? RegExp(r'/(\d+)\s*$').firstMatch(range) : null;
  if (match != null) return int.tryParse(match.group(1)!);
  final length = response.header('content-length');
  if (length != null && RegExp(r'^\d+$').hasMatch(length)) {
    return int.tryParse(length);
  }
  return null;
}

Future<DirectProbe> probeDirectUrl(
  String start, {
  required ParseAbortSignal signal,
  Map<String, String> headers = const {},
  bool Function(String hostname)? allowHost,
  int maxHops = 5,
  required MediaHost host,
}) async {
  var current = start;

  for (var hop = 0; hop < maxHops; hop += 1) {
    Uri url;
    try {
      url = Uri.parse(current);
    } catch (_) {
      return DirectProbe(ok: false, fetchable: false, finalUrl: current);
    }
    if (allowHost != null && !allowHost(url.host)) {
      return DirectProbe(ok: false, fetchable: false, finalUrl: current);
    }

    HostResponse response;
    try {
      response = await host.request(
        url.toString(),
        init: HostRequest(
          method: 'GET',
          redirectManual: true,
          signal: signal,
          timeoutMs: host.directTimeoutMs,
          headers: {
            'accept': '*/*',
            ...headers,
            'origin': host.directProbeOrigin,
            'range': 'bytes=0-0',
          },
        ),
      );
    } catch (_) {
      return DirectProbe(ok: false, fetchable: false, finalUrl: current);
    }

    final location = response.header('location');
    if (response.status >= 300 &&
        response.status < 400 &&
        location != null &&
        location.isNotEmpty) {
      response.discard();
      Uri next;
      try {
        next = url.resolve(location);
      } catch (_) {
        return DirectProbe(ok: false, fetchable: false, finalUrl: current);
      }
      if (allowHost != null && !allowHost(next.host)) {
        return DirectProbe(ok: false, fetchable: false, finalUrl: current);
      }
      current = next.toString();
      continue;
    }

    final size = parseTotalSize(response);
    final fetchable = response.header('access-control-allow-origin') == '*';
    final contentType = response.header('content-type');
    response.discard();
    return DirectProbe(
      ok: response.ok,
      fetchable: fetchable,
      finalUrl: current,
      size: size,
      contentType: contentType,
    );
  }

  return DirectProbe(ok: false, fetchable: false, finalUrl: current);
}

/// 并发受限的 map，保持结果顺序。
Future<List<R>> mapLimit<T, R>(
  List<T> items,
  int limit,
  Future<R> Function(T item, int index) fn,
) async {
  final results = List<R?>.filled(items.length, null);
  var cursor = 0;
  final count = limit < 1 ? 1 : (limit > items.length ? items.length : limit);
  Future<void> worker() async {
    while (cursor < items.length) {
      final index = cursor;
      cursor += 1;
      results[index] = await fn(items[index], index);
    }
  }

  await Future.wait([for (var i = 0; i < count; i += 1) worker()]);
  return results.cast<R>();
}
