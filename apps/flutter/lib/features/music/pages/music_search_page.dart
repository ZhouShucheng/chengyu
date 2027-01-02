import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_library/music_library.dart';
import '../../../ui/ui.dart';
import '../../media/task.dart';
import '../player/music_navigation.dart';
import '../session/music_library_controller.dart';
import '../session/music_session.dart';
import '../session/music_sources.dart';
import '../session/music_track.dart';
import '../widgets/music_track_tile.dart';

/// 音乐搜索：在已下载音频与本地音乐中按标题 / 作者 / 来源 / 文件夹过滤，
/// 按文件去重并优先保留已下载条目。
class MusicSearchPage extends StatefulWidget {
  const MusicSearchPage({
    super.key,
    required this.tasks,
    required this.session,
    required this.library,
  });

  final MediaTaskStore tasks;
  final MusicPlaybackSession session;
  final MusicLibraryController library;

  @override
  State<MusicSearchPage> createState() => _MusicSearchPageState();
}

class _MusicSearchPageState extends State<MusicSearchPage> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    await widget.tasks.loadAllHistory();
    await widget.library.load();
    await widget.library.refreshSilently();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _matches(String query, List<String?> values) {
    for (final value in values) {
      if ((value ?? '').toLowerCase().contains(query)) return true;
    }
    return false;
  }

  List<({MusicTrack track, String subtitle})> _results() {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return const [];
    final downloaded = downloadedMusicTracks(widget.tasks);
    final downloadedKeys = <String>{};
    final results = <({MusicTrack track, String subtitle})>[];
    for (final track in downloaded) {
      downloadedKeys.add(track.progressKey);
      if (_matches(query, [
        track.displayTitle,
        track.displayArtist,
        track.displaySource,
      ])) {
        results.add((track: track, subtitle: track.secondaryLine));
      }
    }
    final local = <LocalMusicItem>[];
    for (final item in widget.library.items) {
      if (downloadedKeys.contains(localMusicIdentity(item))) continue;
      if (_matches(query, [
        item.displayTitle,
        item.displayArtist,
        item.folder,
      ])) {
        local.add(item);
      }
    }
    local.sort(
      (a, b) =>
          a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()),
    );
    for (final item in local) {
      results.add((
        track: localMusicTrack(item),
        subtitle: localMusicSubtitle(item),
      ));
    }
    return results;
  }

  Future<void> _play(
    List<({MusicTrack track, String subtitle})> results,
    int index,
  ) async {
    await playMusicQueue(context, widget.session, [
      for (final result in results) result.track,
    ], startIndex: index);
  }

  Future<void> _showActions(MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (picked == 'next') unawaited(widget.session.playNext(track));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final queryEmpty = _query.trim().isEmpty;
    return PixelPage(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          widget.tasks,
          widget.session,
          widget.library,
        ]),
        builder: (context, _) {
          final results = _results();
          return Column(
            children: [
              Padding(
                padding: t.metrics.pagePadding.copyWith(
                  top: t.metrics.sm,
                  bottom: 0,
                ),
                child: Row(
                  children: [
                    PixelIconButton(
                      key: const ValueKey('music-search-back'),
                      icon: t.icons.arrowBack,
                      label: '返回',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: PixelTextField(
                        key: const ValueKey('music-search-field'),
                        controller: _controller,
                        hint: '搜索音乐',
                        autofocus: true,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                    if (_query.isNotEmpty) ...[
                      SizedBox(width: t.metrics.xs),
                      PixelIconButton(
                        key: const ValueKey('music-search-clear'),
                        icon: t.icons.close,
                        label: '清空',
                        flat: true,
                        onTap: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: t.metrics.sm),
              Expanded(
                child: queryEmpty
                    ? PixelEmptyState(
                        icon: t.icons.search,
                        message: '输入歌名、作者或来源',
                      )
                    : results.isEmpty
                    ? PixelEmptyState(
                        icon: t.icons.search,
                        motionTarget: MotionAnchorIds.musicEmptyTarget,
                        message: '没有找到相关音乐',
                      )
                    : ListView.builder(
                        padding: t.metrics.pagePadding.copyWith(
                          top: t.metrics.xs,
                        ),
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final result = results[index];
                          final highlighted =
                              widget.session.currentTrack?.progressKey ==
                              result.track.progressKey;
                          return PixelListReveal(
                            key: ValueKey(
                              'music-search-reveal-${result.track.progressKey}',
                            ),
                            index: index,
                            child: MusicTrackTile(
                              key: ValueKey('music-search-row-$index'),
                              track: result.track,
                              subtitle: result.subtitle,
                              highlighted: highlighted,
                              onTap: () => unawaited(_play(results, index)),
                              onMore: () =>
                                  unawaited(_showActions(result.track)),
                              moreKey: ValueKey('music-search-more-$index'),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
