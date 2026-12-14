import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'media_format.dart';
import 'task.dart';

/// 下载任务页：正在下载 / 已暂停 / 已完成。
class TasksPage extends StatelessWidget {
  const TasksPage({super.key, required this.store});

  final MediaTaskStore store;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final live = store.tasks
              .where((task) => task.active || task.paused)
              .toList(growable: false);
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '下载任务',
                showBack: true,
                subtitle: '下载任务在本机执行；暂停会保留已下载的分块，恢复时继续。',
                trailing: PixelButton(
                  label: '打开下载',
                  onTap: () => store.openDownloads(),
                ),
              ),
              SizedBox(height: t.metrics.lg + 2),
              if (live.isEmpty && store.entries.isEmpty)
                PixelEmptyState(icon: t.icons.downloading, message: '还没有下载任务。')
              else ...[
                if (live.isNotEmpty) ...[
                  Text('进行中', style: t.type.heading),
                  SizedBox(height: t.metrics.md),
                  for (final task in live) ...[
                    _TaskCard(
                      task: task,
                      onPause: task.phase == TaskPhase.paused
                          ? null
                          : () => store.pause(task.id),
                      onResume: task.phase == TaskPhase.paused
                          ? () => store.resume(task.id)
                          : null,
                      onCancel: () => store.cancel(task.id),
                    ),
                    SizedBox(height: t.metrics.md + 2),
                  ],
                ],
                if (store.entries.isNotEmpty) ...[
                  SizedBox(height: t.metrics.sm),
                  Row(
                    children: [
                      Text('已结束', style: t.type.heading),
                      const Spacer(),
                      PixelButton(label: '清空历史', onTap: store.clearHistory),
                    ],
                  ),
                  SizedBox(height: t.metrics.md),
                  PixelPanel(
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < store.entries.length;
                          index += 1
                        )
                          PixelListTile(
                            last: index == store.entries.length - 1,
                            child: _HistoryRow(entry: store.entries[index]),
                          ),
                      ],
                    ),
                  ),
                ],
                context.uiSlots.buildColumn(
                  context,
                  AppSlot.tasksFooter,
                  spacing: t.metrics.lg,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onCancel,
    this.onPause,
    this.onResume,
  });

  final MediaTask task;
  final VoidCallback onCancel;
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = switch (task.phase) {
      TaskPhase.done => t.colors.success,
      TaskPhase.failed => t.colors.danger,
      TaskPhase.paused => t.colors.accent,
      _ => t.colors.label,
    };
    final tone = switch (task.phase) {
      TaskPhase.done => PixelPanelTone.success,
      TaskPhase.failed => PixelPanelTone.danger,
      TaskPhase.downloading || TaskPhase.paused => PixelPanelTone.accent,
      _ => PixelPanelTone.neutral,
    };
    return PixelPanel(
      tone: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            task.displayTitle,
            style: t.type.heading,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: t.metrics.xs),
          Text(
            '${platformLabel(task.plan.platform)} · ${kindLabel(task.plan.kind.name)} · ${task.selectedIndices.length} 项'
            '${task.selectedCover ? ' · 封面' : ''}',
            style: t.type.caption,
          ),
          SizedBox(height: t.metrics.md),
          PixelProgressBar(value: task.progress),
          SizedBox(height: t.metrics.sm),
          Text(_phaseLine(task), style: t.type.caption.copyWith(color: color)),
          if (task.errorHint != null) ...[
            SizedBox(height: t.metrics.xs),
            Text(
              task.errorHint!,
              style: t.type.caption.copyWith(color: t.colors.danger),
            ),
          ],
          for (final warning in task.warnings) ...[
            SizedBox(height: t.metrics.xs),
            Text(
              warning,
              style: t.type.caption.copyWith(color: t.colors.label),
            ),
          ],
          if (task.files.isNotEmpty) ...[
            SizedBox(height: t.metrics.sm),
            Text(
              '已保存 ${task.files.length} 个文件 · ${formatBytes(task.bytes)}',
              style: t.type.caption.copyWith(color: t.colors.success),
            ),
            for (final file in task.files) Text(file, style: t.type.caption),
          ],
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              if (onPause != null) ...[
                PixelButton(label: '暂停', onTap: onPause),
                SizedBox(width: t.metrics.sm),
              ],
              if (onResume != null) ...[
                PixelButton(label: '继续', primary: true, onTap: onResume),
                SizedBox(width: t.metrics.sm),
              ],
              PixelButton(label: '取消', onTap: onCancel),
            ],
          ),
        ],
      ),
    );
  }

  String _phaseLine(MediaTask task) => switch (task.phase) {
    TaskPhase.queued => '排队中',
    TaskPhase.downloading => '下载中 ${(task.progress * 100).floor()}%',
    TaskPhase.paused => '已暂停 ${(task.progress * 100).floor()}%',
    TaskPhase.done => '已完成',
    TaskPhase.failed => '失败：${task.errorMessage ?? '未知错误'}',
    TaskPhase.canceled => '已取消',
  };
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final MediaHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ok = entry.state == TaskPhase.done;
    return PixelListRow(
      icon: ok ? t.icons.checkCircle : t.icons.error,
      iconColor: ok ? t.colors.success : t.colors.danger,
      title: entry.title.isEmpty ? '未命名' : entry.title,
      titleMaxLines: 2,
      subtitle: [
        platformLabel(entry.platform),
        '${entry.files} 个文件',
        formatBytes(entry.bytes),
        formatTime(entry.createdAt),
      ].join(' · '),
    );
  }
}
