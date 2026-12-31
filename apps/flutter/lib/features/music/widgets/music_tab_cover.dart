import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_track.dart';
import 'music_artwork.dart';

/// 底部「音乐」标签前的小封面：有当前曲用封面，无曲 / 无封面回退主题化音符占位。
class MusicTabCover extends StatelessWidget {
  const MusicTabCover({super.key, this.track, this.soda = false});

  final MusicTrack? track;

  /// 仿汽水悬浮底栏使用 `soda` 配色，普通页面沿用经典音乐配色。
  final bool soda;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = t.metrics.tabBarCoverSize;
    final radius = t.metrics.tabCoverRadius;
    final background = soda ? t.soda.surfaceAlt : t.music.surfaceAlt;
    final borderColor = soda ? t.soda.outline : t.music.outline;
    final placeholderColor = soda ? t.soda.muted : t.music.muted;
    final current = track;
    if (current != null) {
      return MusicArtwork(
        key: const ValueKey('music-tab-cover'),
        track: current,
        size: size,
        radius: radius,
        background: background,
        borderColor: borderColor,
        placeholderColor: placeholderColor,
      );
    }
    return Container(
      key: const ValueKey('music-tab-cover'),
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: t.metrics.border / 2),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.biggest.shortestSide;
          return PixelIcon(
            t.icons.music,
            size: side.isFinite && side > 0 ? side * 0.55 : t.metrics.iconSmall,
            color: placeholderColor,
          );
        },
      ),
    );
  }
}
