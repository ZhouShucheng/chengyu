import 'dart:collection';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/video_library/video_library.dart';
import '../../../ui/ui.dart';

/// 本地视频缩略图缓存：按 content URI 复用，超出上限淘汰最旧的。
class VideoThumbCache {
  VideoThumbCache({this.limit = 120});

  static final VideoThumbCache shared = VideoThumbCache();

  final int limit;
  final LinkedHashMap<String, Future<Uint8List?>> _futures =
      LinkedHashMap<String, Future<Uint8List?>>();

  Future<Uint8List?> load(VideoLibrary library, String uri) {
    final cached = _futures.remove(uri);
    if (cached != null) {
      _futures[uri] = cached;
      return cached;
    }
    final future = library.loadThumbnail(uri, width: 360, height: 360);
    _futures[uri] = future;
    while (_futures.length > limit) {
      _futures.remove(_futures.keys.first);
    }
    return future;
  }
}

/// 视频封面：媒体库缩略图不可用时退到中性占位，不生成假封面。
class VideoThumb extends StatelessWidget {
  const VideoThumb({
    super.key,
    required this.library,
    required this.title,
    this.uri,
    this.networkUrl,
    this.size,
    this.radius,
  });

  final VideoLibrary library;
  final String title;
  final String? uri;
  final String? networkUrl;
  final double? size;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = size ?? t.metrics.coverThumb;
    final border =
        radius ??
        t.metrics.thumbRadius ??
        BorderRadius.circular(t.metrics.radius);
    return ClipRRect(
      borderRadius: border,
      child: SizedBox(
        width: side,
        height: side,
        child: uri != null
            ? FutureBuilder<Uint8List?>(
                future: VideoThumbCache.shared.load(library, uri!),
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (bytes == null || bytes.isEmpty) {
                    return _placeholder(context);
                  }
                  return PixelImageReveal(
                    signal: uri,
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => _placeholder(context),
                    ),
                  );
                },
              )
            : networkUrl != null && networkUrl!.trim().isNotEmpty
            ? PixelImageReveal(
                signal: networkUrl,
                child: Image.network(
                  networkUrl!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => _placeholder(context),
                ),
              )
            : _placeholder(context),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: t.metrics.thumbRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: Center(
        child: PixelIcon(
          t.icons.movie,
          size: t.metrics.icon,
          color: t.colors.icon,
        ),
      ),
    );
  }
}
