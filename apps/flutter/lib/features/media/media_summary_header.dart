import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'media_format.dart';

/// 解析结果卡与下载任务卡共用的作品头部：
/// 封面缩略图 + 类型 / 平台 / 时长徽标 + 标题 + 作者。
class MediaSummaryHeader extends StatelessWidget {
  const MediaSummaryHeader({
    super.key,
    required this.cover,
    required this.coverHeaders,
    required this.kind,
    required this.platform,
    required this.title,
    this.author,
    this.durationMs,
    this.onCoverTap,
    this.titleMaxLines = 3,
  });

  final String? cover;
  final Map<String, String> coverHeaders;
  final String kind;
  final String platform;
  final String title;
  final String? author;
  final int? durationMs;
  final VoidCallback? onCoverTap;
  final int titleMaxLines;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final kindText = kindLabel(kind);
    final platformText = platformLabel(platform);
    final duration = formatDuration(durationMs);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PixelThumb(
          url: cover,
          headers: coverHeaders,
          size: t.metrics.coverThumb,
          cacheWidth:
              (t.metrics.coverThumb * MediaQuery.devicePixelRatioOf(context))
                  .round(),
          onTap: onCoverTap,
        ),
        SizedBox(width: t.metrics.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: t.metrics.sm,
                runSpacing: t.metrics.xs,
                children: [
                  if (kindText.isNotEmpty)
                    PixelBadge(label: kindText, icon: t.icons.movie),
                  PixelBadge(label: platformText, icon: t.icons.public),
                  if (duration.isNotEmpty)
                    PixelBadge(label: duration, icon: t.icons.schedule),
                ],
              ),
              SizedBox(height: t.metrics.sm),
              Text(
                title,
                style: t.type.heading,
                maxLines: titleMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
              if ((author ?? '').isNotEmpty) ...[
                SizedBox(height: t.metrics.xs),
                Text(author!, style: t.type.caption),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
