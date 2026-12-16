import '../models.dart';

class CoverCandidateOptions {
  const CoverCandidateOptions({
    this.origins = const [],
    this.thumb,
    this.frame = true,
  });

  final List<String> origins;
  final String? thumb;
  final bool frame;
}

/// 只有视频 / 实况结果才有封面候选：原图 → 抽帧 → 缩略图，均先过域名白名单。
List<CoverCandidate> buildCoverCandidates(
  ResolvedMedia resolved,
  String fileNameBase,
  bool Function(String hostname) isAllowedHost, {
  CoverCandidateOptions options = const CoverCandidateOptions(),
}) {
  final wantsCover =
      resolved.kind == 'video' ||
      resolved.kind == 'live' ||
      resolved.live?.detected == true;
  if (!wantsCover) return [];

  bool allowed(String? url) {
    if (url == null || url.isEmpty) return false;
    try {
      return isAllowedHost(Uri.parse(url).host);
    } catch (_) {
      return false;
    }
  }

  final candidates = <CoverCandidate>[];
  for (final origin in options.origins) {
    if (allowed(origin)) {
      candidates.add(
        CoverCandidate(
          kind: 'origin',
          source: origin,
          fileNameBase: fileNameBase,
        ),
      );
    }
  }
  if (options.frame) {
    candidates.add(CoverCandidate(kind: 'frame', fileNameBase: fileNameBase));
  }
  if (allowed(options.thumb)) {
    candidates.add(
      CoverCandidate(
        kind: 'thumb',
        source: options.thumb,
        fileNameBase: fileNameBase,
      ),
    );
  }
  return candidates;
}
