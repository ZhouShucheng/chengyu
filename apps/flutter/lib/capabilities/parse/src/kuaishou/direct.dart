import '../models.dart';
import '../shared/probe.dart';
import 'url.dart';

const List<String> _corsImageHosts = [
  'p3.a.yximgs.com',
  'p2.a.yximgs.com',
  'p1.a.yximgs.com',
];

final RegExp _yximgsNodeRe = RegExp(
  r'^p\d+\.a\.yximgs\.com$',
  caseSensitive: false,
);

List<String> corsImageCandidates(String source) {
  final url = parseAbsoluteUrl(source);
  if (url == null) return [source];
  if (!_yximgsNodeRe.hasMatch(url.host)) return [source];
  return [
    source,
    for (final host in _corsImageHosts) url.replace(host: host).toString(),
  ];
}

Future<DirectProbe?> _probeImage(
  MediaSource item,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  for (final candidate in corsImageCandidates(item.source)) {
    final probe = await probeDirectUrl(
      candidate,
      signal: signal,
      headers: {'user-agent': host.userAgent},
      allowHost: isKuaishouMediaHost,
      host: host,
    );
    if (probe.ok && probe.fetchable) {
      return probe.copyWith(finalUrl: candidate);
    }
  }
  final fallback = await probeDirectUrl(
    item.source,
    signal: signal,
    headers: {'user-agent': host.userAgent},
    allowHost: isKuaishouMediaHost,
    host: host,
  );
  return fallback.ok ? fallback.copyWith(finalUrl: item.source) : null;
}

int? _nonZeroSize(int? size) => size != null && size != 0 ? size : null;

Future<void> enrichKuaishouDirect(
  ResolvedMedia resolved,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  for (final item in resolved.items) {
    if (item.kind != MediaKind.video && item.kind != MediaKind.audio) continue;
    final probe = await probeDirectUrl(
      item.source,
      signal: signal,
      headers: {'user-agent': host.userAgent},
      allowHost: isKuaishouMediaHost,
      host: host,
    );
    if (!probe.ok) continue;
    item.direct = DirectInfo(
      openUrl: item.source,
      fetchUrl: probe.fetchable ? probe.finalUrl : null,
      size: _nonZeroSize(probe.size),
    );
  }

  final images = resolved.items
      .where((item) => item.kind == MediaKind.image)
      .toList();
  final probes = await mapLimit<MediaSource, DirectProbe?>(
    images,
    3,
    (item, index) => _probeImage(item, signal, host),
  );
  for (var index = 0; index < images.length; index += 1) {
    final probe = probes[index];
    if (probe == null) continue;
    final item = images[index];
    item.direct = DirectInfo(
      openUrl: item.source,
      fetchUrl: probe.fetchable ? probe.finalUrl : null,
      size: _nonZeroSize(probe.size),
    );
  }
}
