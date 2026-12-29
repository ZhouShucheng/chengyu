import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import '../bookmarks/bookmark_store.dart';
import '../bookmarks/bookmarks_page.dart';
import 'json_page.dart';

/// 工具页：JSON 工具与书签入口（书签不再占底部 tab）。
class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key, this.bookmarks, this.files});

  final BookmarkStore? bookmarks;
  final AppFiles? files;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final store = bookmarks;
    return ListView(
      padding: t.metrics.pagePadding,
      children: [
        PixelPageHeader(title: '工具', display: true),
        SizedBox(height: t.metrics.xl),
        _ToolCard(
          icon: t.icons.dataObject,
          title: 'JSON 格式化',
          description: '格式化、压缩、校验 JSON，支持键名排序、草稿和错误行列定位。',
          tags: const ['格式化', '压缩', '校验'],
          onTap: () =>
              Navigator.of(context)
                  .push(pixelRoute<void>(context, (_) => const JsonPage())),
        ),
        if (store != null) ...[
          SizedBox(height: t.metrics.md),
          _ToolCard(
            key: const ValueKey('tools-bookmarks'),
            icon: t.icons.bookmarks,
            title: '书签',
            description: '收藏的链接、文件夹与回收站；书签已从底部 tab 移到首页磁贴和这里。',
            tags: const ['文件夹', '搜索', '导入导出'],
            onTap: () => openBookmarksPage(context, store: store, files: files),
          ),
        ],
        SizedBox(height: t.metrics.lg),
        DashedBox(
          child: Padding(
            padding: EdgeInsets.all(t.metrics.md + 2),
            child: Row(
              children: [
                PixelIconBox(icon: t.icons.add, muted: true),
                SizedBox(width: t.metrics.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '更多工具',
                        style: t.type.heading.copyWith(color: t.colors.label),
                      ),
                      SizedBox(height: t.metrics.xs),
                      Text('主题包等工具会继续搬进来。', style: t.type.caption),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.tags,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String title;
  final String description;
  final List<String> tags;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PixelIconBox(icon: icon),
                SizedBox(width: t.metrics.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.type.heading),
                      SizedBox(height: t.metrics.xs),
                      Text(description, style: t.type.caption),
                    ],
                  ),
                ),
                PixelIcon(
                  t.icons.chevronRight,
                  size: t.metrics.icon,
                  color: t.colors.icon,
                ),
              ],
            ),
            SizedBox(height: t.metrics.md),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [for (final tag in tags) PixelChip(label: tag)],
            ),
          ],
        ),
      ),
    );
  }
}
