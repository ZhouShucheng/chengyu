import 'package:material_ui/material_ui.dart';

import '../../../capabilities/video_feed/video_feed.dart';
import '../../../ui/ui.dart';

/// 推荐源面板：本地视频现在可用，红果短剧灰态显示「即将支持」。
Future<void> showVideoSourceSheet(
  BuildContext context, {
  required String selectedId,
  required ValueChanged<String> onSelected,
}) async {
  final t = context.tokens;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (sheetContext) {
      final tokens = sheetContext.tokens;
      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.all(tokens.metrics.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('推荐源', style: tokens.type.heading),
              SizedBox(height: tokens.metrics.md),
              for (final descriptor in VideoFeedRegistry.descriptors)
                Padding(
                  padding: EdgeInsets.only(bottom: tokens.metrics.sm),
                  child: _SourceRow(
                    descriptor: descriptor,
                    selected: descriptor.id == selectedId,
                    onTap: descriptor.available
                        ? () {
                            Navigator.of(sheetContext).pop();
                            onSelected(descriptor.id);
                          }
                        : null,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.descriptor,
    required this.selected,
    required this.onTap,
  });

  final VideoFeedSourceInfo descriptor;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final enabled = onTap != null;
    final content = PixelPanel(
      tone: selected ? PixelPanelTone.accent : PixelPanelTone.neutral,
      padding: EdgeInsets.all(t.metrics.sm + t.metrics.xs),
      child: Row(
        children: [
          PixelIcon(
            descriptor.id == 'local' ? t.icons.folder : t.icons.public,
            size: t.metrics.icon,
            color: enabled ? t.colors.icon : t.colors.disabled,
          ),
          SizedBox(width: t.metrics.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  descriptor.name,
                  style: t.type.label.copyWith(
                    color: enabled ? t.colors.text : t.colors.disabled,
                  ),
                ),
                SizedBox(height: t.metrics.xs),
                Text(
                  descriptor.available ? descriptor.description : '即将支持',
                  style: t.type.caption.copyWith(
                    color: enabled ? t.colors.label : t.colors.disabled,
                  ),
                ),
              ],
            ),
          ),
          if (selected)
            PixelIcon(
              t.icons.check,
              size: t.metrics.icon,
              color: t.colors.accent,
            )
          else if (!descriptor.available)
            PixelChip(label: '即将支持'),
        ],
      ),
    );
    if (!enabled) {
      return Opacity(opacity: t.metrics.disabledOpacity, child: content);
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: content,
    );
  }
}
