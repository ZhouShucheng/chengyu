import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import 'music_artwork_loader.dart';
import '../session/music_track.dart';

/// 音乐封面：网络封面 / 本地内嵌封面 + 主题化音符占位，不参与动态取色。
///
/// 在 State 中持有稳定的 [ImageProvider]，父组件（播放进度、列表等）重建时
/// 不会重新解析封面或闪回占位图；切换曲目时才重新加载。
class MusicArtwork extends StatefulWidget {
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
  State<MusicArtwork> createState() => _MusicArtworkState();
}

class _MusicArtworkState extends State<MusicArtwork> {
  ImageProvider? _provider;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant MusicArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCover = oldWidget.track.cover?.trim() ?? '';
    final newCover = widget.track.cover?.trim() ?? '';
    final headersChanged = !mapEquals(
      oldWidget.track.coverHeaders,
      widget.track.coverHeaders,
    );
    if (oldCover != newCover || (headersChanged && newCover.isNotEmpty)) {
      _resolve();
    }
  }

  void _resolve() {
    final cover = widget.track.cover?.trim() ?? '';
    final token = ++_loadToken;
    if (cover.isEmpty) {
      _provider = null;
      return;
    }
    if (cover.startsWith(localArtworkPrefix)) {
      final uri = cover.substring(localArtworkPrefix.length);
      if (MusicArtworkCache.contains(uri)) {
        final bytes = MusicArtworkCache.peek(uri);
        _provider = bytes == null ? null : MemoryImage(bytes);
        return;
      }
      _provider = null;
      MusicArtworkCache.load(uri).then((bytes) {
        if (!mounted || token != _loadToken) return;
        setState(() {
          _provider = bytes == null ? null : MemoryImage(bytes);
        });
      });
      return;
    }
    _provider = NetworkImage(cover, headers: widget.track.coverHeaders);
  }

  @override
  void dispose() {
    _loadToken += 1;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final corner = widget.radius ?? t.metrics.thumbRadius ?? BorderRadius.zero;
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
    final provider = _provider;
    final Widget child;
    if (provider == null) {
      child = placeholder;
    } else {
      child = Image(
        image: provider,
        fit: widget.fit,
        gaplessPlayback: true,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : placeholder,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    final shape = widget.circle ? BoxShape.circle : BoxShape.rectangle;
    return Container(
      width: widget.size,
      height: widget.size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.music.surfaceAlt,
        shape: shape,
        borderRadius: widget.circle ? null : corner,
        border: Border.all(color: t.music.outline, width: t.metrics.border / 2),
      ),
      child: child,
    );
  }
}
