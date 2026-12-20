import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'music_artwork_loader.dart';
import 'music_track.dart';

/// 音乐播放器内的封面：网络封面 + 主题化音符占位，不参与动态取色。
class MusicArtwork extends StatelessWidget {
  const MusicArtwork({
    super.key,
    required this.track,
    this.size,
    this.radius,
    this.circle = false,
    this.fit = BoxFit.cover,
  });

  final MusicTrack track;
  final double? size;
  final BorderRadius? radius;

  /// 唱片中心等圆形封面使用圆形裁切。
  final bool circle;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final corner = radius ?? t.metrics.thumbRadius ?? BorderRadius.zero;
    final placeholder = Container(
      color: t.music.surfaceAlt,
      alignment: Alignment.center,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.biggest.shortestSide;
          return PixelIcon(
            t.icons.music,
            size: side.isFinite && side > 0 ? side * 0.4 : t.metrics.icon * 2,
            color: t.music.muted,
          );
        },
      ),
    );
    final cover = track.cover?.trim() ?? '';
    final Widget child;
    if (cover.startsWith(localArtworkPrefix)) {
      final uri = cover.substring(localArtworkPrefix.length);
      child = FutureBuilder(
        future: MusicArtworkCache.load(uri),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              bytes == null) {
            return placeholder;
          }
          return Image.memory(
            bytes,
            fit: fit,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
          );
        },
      );
    } else if (cover.isEmpty) {
      child = placeholder;
    } else {
      child = Image.network(
        cover,
        headers: track.coverHeaders,
        fit: fit,
        gaplessPlayback: true,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : placeholder,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    final shape = circle ? BoxShape.circle : BoxShape.rectangle;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.music.surfaceAlt,
        shape: shape,
        borderRadius: circle ? null : corner,
        border: Border.all(color: t.music.outline, width: t.metrics.border / 2),
      ),
      child: child,
    );
  }
}
