import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import 'music_artwork.dart';
import '../session/music_track.dart';

/// 公共曲目行：封面 + 标题 + 副标题，可选尾部时长与「更多」按钮，
/// 当前播放曲目用 `music.accentSoft` 浅底与强调色标题高亮。
class MusicTrackTile extends StatelessWidget {
  const MusicTrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.subtitle,
    this.trailingText,
    this.onMore,
    this.moreKey,
    this.highlighted = false,
  });

  final MusicTrack track;
  final VoidCallback onTap;
  final String? subtitle;
  final String? trailingText;
  final VoidCallback? onMore;
  final Key? moreKey;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.sm,
          vertical: t.metrics.sm,
        ),
        decoration: BoxDecoration(
          color: highlighted ? m.accentSoft : Colors.transparent,
          borderRadius: t.metrics.thumbRadius,
        ),
        child: Row(
          children: [
            MusicArtwork(
              track: track,
              size: t.metrics.historyThumb,
              radius: t.metrics.thumbRadius,
            ),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.displayTitle,
                    style: t.type.label.copyWith(
                      color: highlighted ? m.played : m.foreground,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    subtitle ?? track.secondaryLine,
                    style: t.type.caption.copyWith(color: m.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (trailingText != null && trailingText!.isNotEmpty) ...[
              SizedBox(width: t.metrics.sm),
              Text(
                trailingText!,
                style: t.type.caption.copyWith(color: m.muted),
              ),
            ],
            if (onMore != null) ...[
              SizedBox(width: t.metrics.xs),
              PixelIconButton(
                key: moreKey,
                icon: t.icons.more,
                label: '更多操作',
                flat: true,
                onTap: onMore,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
