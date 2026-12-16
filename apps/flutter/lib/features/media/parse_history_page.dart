import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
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
  int _nextGhostId = 0;
  final List<({int id, int index, ParseHistoryEntry entry})> _leaving = [];

  void _clearAll() {
    final entries = widget.store.entries;
    final ghosts = <({int id, int index, ParseHistoryEntry entry})>[
      for (var index = 0; index < entries.length; index += 1)
        (id: _nextGhostId++, index: index, entry: entries[index]),
    ];
    setState(() {
      _leaving
        ..clear()
        ..addAll(ghosts);
      _confirmClear = false;
    });
    widget.store.clear();
  }

  void _onGhostDone(int id) {
    if (!mounted) return;
    setState(() => _leaving.removeWhere((ghost) => ghost.id == id));
  }

  List<({ParseHistoryEntry entry, int? ghostId})> _displayEntries() {
    final entries = widget.store.entries;
    final existingInputs = {for (final entry in entries) entry.input};
    final ghosts =
        _leaving
            .where((ghost) => !existingInputs.contains(ghost.entry.input))
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    final result = <({ParseHistoryEntry entry, int? ghostId})>[
      for (final entry in entries) (entry: entry, ghostId: null),
    ];
    for (final ghost in ghosts) {
      final at = ghost.index.clamp(0, result.length);
      result.insert(at, (entry: ghost.entry, ghostId: ghost.id));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final display = _displayEntries();
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '解析历史',
                showBack: true,
                subtitle: '点击任意一条回到解析页。',
                trailing: display.isEmpty
                    ? null
                    : PixelButton(
                        label: _confirmClear ? '确认清空' : '清空',
                        onTap: () {
                          if (!_confirmClear) {
                            setState(() => _confirmClear = true);
                            return;
                          }
                          _clearAll();
                        },
                      ),
              ),
              SizedBox(height: t.metrics.lg + 2),
              MotionReplay(
                event: MotionEvent.contentSwap,
                trigger: display.isEmpty,
                child: display.isEmpty
                    ? PixelEmptyState(
                        icon: t.icons.history,
                        message: '还没有解析记录。',
                      )
                    : PixelPanel(
                        child: Column(
                          children: [
                            for (
                              var index = 0;
                              index < display.length;
                              index += 1
                            )
                              PixelListTile(
                                last: index == display.length - 1,
                                child: _row(context, display[index], index),
                              ),
                          ],
                        ),
                      ),
              ),
              if (widget.store.hasMore) ...[
                SizedBox(height: t.metrics.md),
                Align(
                  alignment: Alignment.center,
                  child: PixelButton(
                    label: '加载更多',
                    onTap: widget.store.loadingMore
                        ? null
                        : () => unawaited(widget.store.loadMore()),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _row(
    BuildContext context,
    ({ParseHistoryEntry entry, int? ghostId}) item,
    int index,
  ) {
    final row = _HistoryEntryRow(
      entry: item.entry,
      onTap: () {
        if (item.ghostId != null) return;
        Navigator.of(context).pop(item.entry.input);
      },
    );
    final ghostId = item.ghostId;
    if (ghostId == null) return row;
    return PixelMotionExit(
      key: ValueKey('parse-history-exit-$ghostId'),
      event: MotionEvent.itemRemoved,
      onDone: () => _onGhostDone(ghostId),
      child: row,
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
        style: t.type.caption,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
