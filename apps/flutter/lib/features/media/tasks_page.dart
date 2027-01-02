import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/playback/playback.dart';
import '../../capabilities/player_system/player_system.dart';
import '../../core/media/clip.dart';
import '../../ui/ui.dart';
import '../music/player/music_navigation.dart';
import '../music/session/music_session.dart';
import '../video/player/video_route.dart';
import '../video/session/video_models.dart';
import '../video/session/video_progress_store.dart';
import 'audio_tracks.dart';
import 'media_format.dart';
import 'media_summary_header.dart';
import 'media_viewer_page.dart';
import 'playable.dart';
import 'task.dart';

/// 下载任务页：正在下载 / 已暂停 / 已完成。
class TasksPage extends StatefulWidget {
  const TasksPage({
    super.key,
    required this.store,
    this.playback,
    this.playerSystem,
    this.progressStore,
    this.musicSession,
    this.onVideoPlaybackStarted,
  });

  final MediaTaskStore store;

  /// 可注入播放能力（测试）；为空时使用当前平台的默认实现。
  final PlaybackEngine? playback;

  /// 可注入播放器系统能力（亮度 / 音量手势）。
  final PlayerSystem? playerSystem;

  /// 可注入播放位置存储（下载历史与视频库共用同一 key）。
  final VideoProgressStore? progressStore;

  /// 公共音乐会话；由 AppShell 注入，独立测试未提供时临时自建。
  final MusicPlaybackSession? musicSession;

  /// 视频开始播放时通知外部（暂停全局音乐会话）。
  final VoidCallback? onVideoPlaybackStarted;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  int _nextGhostId = 0;
  final List<({int id, int index, MediaHistoryEntry entry})> _leaving = [];
  late final MusicPlaybackSession _musicSession;
  late final bool _ownsMusicSession;

  MediaTaskStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _ownsMusicSession = widget.musicSession == null;
    _musicSession =
        widget.musicSession ??
        MusicPlaybackSession(engine: widget.playback ?? createPlaybackEngine());
  }

  @override
  void dispose() {
    if (_ownsMusicSession) _musicSession.dispose();
    super.dispose();
  }

  void _clearHistory() {
    final entries = store.entries;
    final ghosts = <({int id, int index, MediaHistoryEntry entry})>[
      for (var index = 0; index < entries.length; index += 1)
        (id: _nextGhostId++, index: index, entry: entries[index]),
    ];
    setState(() {
      _leaving
        ..clear()
        ..addAll(ghosts);
    });
    store.clearHistory();
  }

  void _onGhostDone(int id) {
    if (!mounted) return;
    setState(() => _leaving.removeWhere((ghost) => ghost.id == id));
  }

  List<({MediaHistoryEntry entry, int? ghostId})> _displayEntries() {
    final entries = store.entries;
    final existing = {for (final entry in entries) entry};
    final ghosts =
        _leaving.where((ghost) => !existing.contains(ghost.entry)).toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    final result = <({MediaHistoryEntry entry, int? ghostId})>[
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
        listenable: store,
        builder: (context, _) {
          final live = store.tasks
              .where((task) => task.active || task.paused)
              .toList(growable: false);
          final entries = _displayEntries();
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
              MotionReplay(
                trigger: MotionTriggerKind.contentSwap,
                signal: live.isEmpty && entries.isEmpty,
                child: live.isEmpty && entries.isEmpty
                    ? PixelEmptyState(
                        icon: t.icons.downloading,
                        message: '还没有下载任务。',
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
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
                          if (entries.isNotEmpty) ...[
                            SizedBox(height: t.metrics.sm),
                            Row(
                              children: [
                                Text('已结束', style: t.type.heading),
                                const Spacer(),
                                PixelButton(
                                  label: '清空历史',
                                  onTap: _clearHistory,
                                ),
                              ],
                            ),
                            SizedBox(height: t.metrics.md),
                            for (
                              var index = 0;
                              index < entries.length;
                              index += 1
                            )
                              PixelListReveal(
                                index: index,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    bottom: index == entries.length - 1
                                        ? 0
                                        : t.metrics.md + 2,
                                  ),
                                  child: _entryRow(context, entries[index]),
                                ),
                              ),
                            if (store.hasMoreHistory) ...[
                              SizedBox(height: t.metrics.md),
                              Align(
                                alignment: Alignment.center,
                                child: PixelButton(
                                  label: '加载更多',
                                  onTap: store.loadingMoreHistory
                                      ? null
                                      : () =>
                                            unawaited(store.loadMoreHistory()),
                                ),
                              ),
                            ],
                          ],
                          context.uiSlots.buildColumn(
                            context,
                            AppSlot.tasksFooter,
                            spacing: t.metrics.lg,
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

  Widget _entryRow(
    BuildContext context,
    ({MediaHistoryEntry entry, int? ghostId}) item,
  ) {
    final entry = item.entry;
    final card = _HistoryCard(
      entry: entry,
      onTap: entry.canPlay ? () => _openViewer(context, entry) : null,
      onOpenKind: entry.canPlay
          ? (kind) => _openViewer(context, entry, kind: kind)
          : null,
    );
    final ghostId = item.ghostId;
    if (ghostId == null) return card;
    return PixelMotionExit(
      key: ValueKey('tasks-history-exit-$ghostId'),
      onDone: () => _onGhostDone(ghostId),
      child: card,
    );
  }

  void _openViewer(
    BuildContext context,
    MediaHistoryEntry entry, {
    MediaPlayableKind? kind,
  }) {
    if (!entry.canPlay) return;
    final selectedKind = kind ?? entry.playables.first.kind;
    final items = [
      for (final item in entry.playables)
        if (item.kind == selectedKind) item,
    ];
    if (items.isEmpty) return;
    if (selectedKind == MediaPlayableKind.video) {
      final duration = entry.durationMs == null
          ? Duration.zero
          : Duration(milliseconds: entry.durationMs!);
      final series = <VideoSeries>[
        for (final item in items)
          VideoSeries(
            id: 'local:${item.location.kind.name}:${item.location.value}',
            title: item.name,
            sourceLabel: '已下载',
            duration: duration,
            episodes: [
              VideoEpisodeInfo(
                index: 0,
                title: item.name,
                location: item.location,
                duration: duration,
              ),
            ],
          ),
      ];
      final playback = widget.playback;
      final progressStore = widget.progressStore;
      if (playback == null || progressStore == null) return;
      unawaited(
        openVideoSeriesPlayer(
          context,
          series: series,
          engine: playback,
          progressStore: progressStore,
          system: widget.playerSystem,
          onPlaybackStarted: widget.onVideoPlaybackStarted,
        ),
      );
      return;
    }
    if (selectedKind == MediaPlayableKind.audio) {
      final tracks = musicTracksFromHistoryEntry(entry);
      if (tracks.isEmpty) return;
      unawaited(_musicSession.playQueue(tracks, startIndex: 0));
      unawaited(openMusicPlayer(context, _musicSession));
      return;
    }
    unawaited(
      Navigator.of(context).push(
        pixelRoute<void>(
          context,
          (_) => MediaViewerPage(
            title: entry.title.isEmpty ? '未命名' : entry.title,
            items: items,
            engine: widget.playback,
          ),
        ),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MediaSummaryHeader(
            cover: task.plan.cover,
            coverHeaders: imageHeadersFor(task.plan),
            kind: task.plan.kind.name,
            platform: task.plan.platform,
            durationMs: task.plan.durationMs,
            title: task.displayTitle,
            author: task.plan.author,
          ),
          SizedBox(height: t.metrics.md),
          PixelProgressBar(value: task.progress),
          SizedBox(height: t.metrics.sm),
          Text(_phaseLine(task), style: t.type.caption.copyWith(color: color)),
          if (task.clip != null) ...[
            SizedBox(height: t.metrics.xs),
            Text(
              '片段 ${clipClock(task.clip!.startMs)}–${clipClock(task.clip!.endMs)}',
              style: t.type.caption.copyWith(color: t.colors.label),
            ),
          ],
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
          if (task.downloadedFileCount > 0) ...[
            SizedBox(height: t.metrics.md),
            _DownloadFooter(files: task.downloadedFileCount, bytes: task.bytes),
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

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, this.onTap, this.onOpenKind});

  final MediaHistoryEntry entry;
  final VoidCallback? onTap;
  final ValueChanged<MediaPlayableKind>? onOpenKind;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final status = switch (entry.state) {
      TaskPhase.failed => ('失败', t.colors.danger),
      TaskPhase.canceled => ('已取消', t.colors.label),
      _ => null,
    };
    final actions = <Widget>[];
    if (entry.canPlay && onOpenKind != null) {
      final present = {for (final item in entry.playables) item.kind};
      for (final kind in const [
        MediaPlayableKind.image,
        MediaPlayableKind.audio,
        MediaPlayableKind.video,
      ]) {
        if (!present.contains(kind)) continue;
        actions.add(
          PixelButton(
            label: _playableKindLabel(kind),
            compact: true,
            onTap: () => onOpenKind!(kind),
          ),
        );
      }
    }
    final showFooter =
        entry.state == TaskPhase.done || entry.downloadedFileCount > 0;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: PixelPanel(
        tone: entry.state == TaskPhase.failed
            ? PixelPanelTone.danger
            : PixelPanelTone.neutral,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaSummaryHeader(
              cover: entry.cover,
              coverHeaders: entry.coverHeaders,
              kind: entry.kind,
              platform: entry.platform,
              durationMs: entry.durationMs,
              title: entry.title.isEmpty ? '未命名' : entry.title,
              author: entry.author,
            ),
            if (status != null) ...[
              SizedBox(height: t.metrics.sm),
              Text(status.$1, style: t.type.caption.copyWith(color: status.$2)),
            ],
            if (showFooter) ...[
              SizedBox(height: t.metrics.md),
              _DownloadFooter(
                files: entry.downloadedFileCount,
                bytes: entry.bytes,
                actions: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DownloadFooter extends StatelessWidget {
  const _DownloadFooter({
    required this.files,
    required this.bytes,
    this.actions = const [],
  });

  final int files;
  final int bytes;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final stats = Text(
      '$files 个文件 · ${formatBytes(bytes)}',
      style: t.type.caption.copyWith(color: t.colors.label),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (actions.isEmpty) {
      return Align(alignment: Alignment.centerLeft, child: stats);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: stats),
        for (var index = 0; index < actions.length; index += 1) ...[
          SizedBox(width: t.metrics.sm),
          actions[index],
        ],
      ],
    );
  }
}

String _playableKindLabel(MediaPlayableKind kind) => switch (kind) {
  MediaPlayableKind.image => '图片',
  MediaPlayableKind.audio => '音频',
  MediaPlayableKind.video => '视频',
};
