import '../models.dart';
import '../shared/probe.dart';
import 'url.dart';

int? _nonZeroSize(int? size) => size != null && size > 0 ? size : null;

Future<void> enrichWeiboDirect(
  ResolvedMedia resolved,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final media = resolved.items
      .where(
        (item) =>
            (item.kind == MediaKind.video || item.kind == MediaKind.image) &&
            item.source.isNotEmpty,
      )
      .toList();
  final probes = await mapLimit<MediaSource, DirectProbe?>(
    media,
    3,
    (item, index) => probeDirectUrl(
      item.source,
      signal: signal,
      headers: {'referer': 'https://weibo.com/', 'user-agent': host.userAgent},
      allowHost: isWeiboMediaHost,
      host: host,
    ),
  );
  for (var index = 0; index < media.length; index += 1) {
    final probe = probes[index];
    if (probe == null || !probe.ok) continue;
    final item = media[index];
    item.direct = DirectInfo(
      openUrl: item.source,
      fetchUrl: probe.fetchable ? probe.finalUrl : null,
      size: _nonZeroSize(probe.size),
    );
  }
}
