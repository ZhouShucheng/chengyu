import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_controls.dart';
import '../../core/widgets/pixel_layout.dart';
import '../../core/widgets/pixel_panel.dart';
import 'media_format.dart';
import 'parse_session.dart';

/// 解析历史页：只展示解析过的作品，点击可带回解析页重新解析。
class ParseHistoryPage extends StatefulWidget {
  const ParseHistoryPage({super.key, required this.store});

  final ParseHistoryStore store;

  @override
  State<ParseHistoryPage> createState() => _ParseHistoryPageState();
}

class _ParseHistoryPageState extends State<ParseHistoryPage> {
  bool _confirmClear = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final entries = widget.store.entries;
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '解析历史',
                showBack: true,
                subtitle: '最近 ${ParseHistoryStore.limit} 条解析记录；点击任意一条回到解析页。',
                trailing: entries.isEmpty
                    ? null
                    : PixelButton(
                        label: _confirmClear ? '确认清空' : '清空',
                        onTap: () {
                          if (!_confirmClear) {
                            setState(() => _confirmClear = true);
                            return;
                          }
                          widget.store.clear();
                          setState(() => _confirmClear = false);
                        },
                      ),
              ),
              SizedBox(height: t.metrics.lg + 2),
              if (entries.isEmpty)
                PixelEmptyState(icon: Icons.history, message: '还没有解析记录。')
              else
                PixelPanel(
                  child: Column(
                    children: [
                      for (var index = 0; index < entries.length; index += 1)
                        PixelListTile(
                          last: index == entries.length - 1,
                          child: _HistoryEntryRow(
                            entry: entries[index],
                            onTap: () =>
                                Navigator.of(context).pop(entries[index].input),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _HistoryEntryRow extends StatelessWidget {
  const _HistoryEntryRow({required this.entry, required this.onTap});

  final ParseHistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelListRow(
      onTap: onTap,
      avatar: PixelThumb(
        url: entry.cover,
        headers: entry.coverHeaders,
        size: t.metrics.historyThumb,
        cacheWidth: (t.metrics.historyThumb * 2).round(),
      ),
      title: entry.title.isEmpty ? '未命名作品' : entry.title,
      titleMaxLines: 2,
      subtitle: [
        platformLabel(entry.platform),
        kindLabel(entry.kind),
        formatTime(entry.at),
      ].join(' · '),
      detail: Text(
        entry.input,
        style: t.type.caption.copyWith(color: t.colors.muted),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
