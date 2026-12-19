import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import '../media/audio_tracks.dart';
import '../media/task.dart';
import 'music_format.dart';
import 'music_session.dart';
import 'music_track.dart';

/// 首页「音乐」模块：汇总下载历史里的音频成品，点击以当前列表为队列播放。
class DownloadedMusicPage extends StatefulWidget {
  const DownloadedMusicPage({
    super.key,
    required this.tasks,
    required this.session,
  });

  final MediaTaskStore tasks;
  final MusicPlaybackSession session;

  @override
  State<DownloadedMusicPage> createState() => _DownloadedMusicPageState();
}

class _DownloadedMusicPageState extends State<DownloadedMusicPage> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.tasks.loadAllHistory());
  }

  @override
  void didUpdateWidget(covariant DownloadedMusicPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks != widget.tasks) {
      unawaited(widget.tasks.loadAllHistory());
    }
  }

  List<MusicTrack> _tracks() {
    final result = <MusicTrack>[];
    for (final entry in widget.tasks.entries) {
      result.addAll(musicTracksFromHistoryEntry(entry));
    }
    return result;
  }

  Future<void> _play(List<MusicTrack> tracks, int index) async {
    await widget.session.playQueue(tracks, startIndex: index);
  }

  Future<void> _showRowActions(MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (!mounted || picked == null) return;
    if (picked == 'next') {
      unawaited(widget.session.playNext(track));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.tasks,
      builder: (context, _) {
        final tracks = _tracks();
        if (tracks.isEmpty) {
          return ListView(
            padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                child: PixelEmptyState(
                  icon: t.icons.music,
                  message: '还没有下载音频。',
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
          children: [
            Text('共 ${tracks.length} 首音频', style: t.type.caption),
            SizedBox(height: t.metrics.sm),
            for (var index = 0; index < tracks.length; index += 1) ...[
              if (index > 0) SizedBox(height: t.metrics.sm),
              _buildRow(context, tracks, index, tracks[index]),
            ],
            SizedBox(height: t.metrics.xl),
          ],
        );
      },
    );
  }

  Widget _buildRow(
    BuildContext context,
    List<MusicTrack> tracks,
    int index,
    MusicTrack track,
  ) {
    final t = context.tokens;
    final duration = track.duration;
    return PixelPanel(
      key: ValueKey('music-track-${track.progressKey}'),
      padding: EdgeInsets.all(t.metrics.sm),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(_play(tracks, index)),
              child: Row(
                children: [
                  PixelThumb(
                    url: track.cover,
                    headers: track.coverHeaders,
                    size: t.metrics.historyThumb,
                    cacheWidth:
                        (t.metrics.historyThumb *
                                MediaQuery.devicePixelRatioOf(context))
                            .round(),
                    placeholder: t.icons.music,
                    broken: t.icons.music,
                  ),
                  SizedBox(width: t.metrics.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.displayTitle,
                          style: t.type.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: t.metrics.xs / 2),
                        Text(
                          track.secondaryLine,
                          style: t.type.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (duration != null && duration > Duration.zero) ...[
            SizedBox(width: t.metrics.sm),
            Text(formatMusicClock(duration), style: t.type.caption),
          ],
          SizedBox(width: t.metrics.xs),
          PixelIconButton(
            key: ValueKey('music-row-more-$index'),
            icon: t.icons.more,
            label: '更多操作',
            flat: true,
            onTap: () => unawaited(_showRowActions(track)),
          ),
        ],
      ),
    );
  }
}
