import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_controls.dart';
import '../../core/widgets/pixel_layout.dart';
import '../../core/widgets/pixel_panel.dart';
import 'json_page.dart';

/// 工具页：当前是视觉样张，工具入口在后续阶段接入。
class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: t.metrics.pagePadding,
      children: [
        PixelPageHeader(
          title: '工具',
          display: true,
          subtitle: '离线可用的小工具，数据只在设备上处理。',
        ),
        SizedBox(height: t.metrics.xl),
        GestureDetector(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const JsonPage())),
          behavior: HitTestBehavior.opaque,
          child: PixelPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PixelIconBox(icon: Icons.data_object),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('JSON 格式化', style: t.type.heading),
                          SizedBox(height: t.metrics.xs),
                          Text(
                            '格式化、压缩、校验 JSON，支持键名排序、草稿和错误行列定位。',
                            style: t.type.caption,
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: t.metrics.icon,
                      color: t.colors.muted,
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    const PixelChip(label: '格式化'),
                    SizedBox(width: t.metrics.sm),
                    const PixelChip(label: '压缩'),
                    SizedBox(width: t.metrics.sm),
                    const PixelChip(label: '校验'),
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: t.metrics.lg),
        DashedBox(
          child: Padding(
            padding: EdgeInsets.all(t.metrics.md + 2),
            child: Row(
              children: [
                const PixelIconBox(icon: Icons.add, muted: true),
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
                      Text('书签、主题包等工具会继续搬进来。', style: t.type.caption),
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
