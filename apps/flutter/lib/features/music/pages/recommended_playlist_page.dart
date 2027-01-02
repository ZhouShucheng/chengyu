import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_playlists.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/music_playlists_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../widgets/music_hero_tags.dart';
import '../widgets/music_track_tile.dart';

enum _PlaylistStatus { idle, loading, ready, error }

/// 在线推荐歌单详情：查看公开歌单歌曲、播放全部或从某一首开始播放。
class RecommendedPlaylistPage extends StatefulWidget {
  const RecommendedPlaylistPage({
    super.key,
    required this.session,
    required this.controller,
    required this.sourceId,
    required this.playlist,
  });

  final MusicPlaybackSession session;
  final MusicRecommendedPlaylistsController controller;
  final String sourceId;
  final MusicFeedPlaylist playlist;

  @override
  State<RecommendedPlaylistPage> createState() =>
      _RecommendedPlaylistPageState();
}

class _RecommendedPlaylistPageState extends State<RecommendedPlaylistPage> {
  static const int _pageSize = 100;

  late MusicFeedPlaylist _playlist = widget.playlist;
  _PlaylistStatus _status = _PlaylistStatus.idle;
  List<MusicTrack> _tracks = const [];
  bool _hasMore = false;
  int _nextOffset = 0;
  String? _nextCursor;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load(refresh: true));
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    _loading = true;
    setState(() {
      _status = _PlaylistStatus.loading;
      _error = null;
    });
    try {
      final page = await widget.controller.loadTracks(
        sourceId: widget.sourceId,
        playlistId: _playlist.id,
        offset: refresh ? 0 : _nextOffset,
        limit: _pageSize,
        cursor: refresh ? null : _nextCursor,
      );
      if (!mounted) return;
      final tracks = [for (final item in page.items) _toTrack(item)];
      setState(() {
        _status = _PlaylistStatus.ready;
        _tracks = refresh ? tracks : [..._tracks, ...tracks];
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset;
        _nextCursor = page.nextCursor;
        final meta = page.playlist;
        if (meta != null) {
          final hasCover = (_playlist.coverUrl ?? '').trim().isNotEmpty;
          _playlist = _playlist.copyWith(
            title: meta.title,
            // 保留列表传入的封面，避免 Hero 期间或进入后换图重载。
            coverUrl: hasCover ? _playlist.coverUrl : meta.coverUrl,
            trackCount: meta.trackCount,
            owner: meta.owner,
            description: meta.description,
          );
        }
      });
    } on MusicFeedException catch (failure) {
      if (!mounted) return;
      setState(() {
        _status = _PlaylistStatus.error;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _status = _PlaylistStatus.error;
        _error = '歌单歌曲加载失败，请稍后重试。';
      });
    } finally {
      _loading = false;
    }
  }

  MusicTrack _toTrack(MusicFeedItem item) => MusicTrack(
    title: item.title,
    artist: item.artist,
    album: item.album,
    source: item.source ?? '在线推荐',
    duration: item.duration,
    cover: item.coverUrl,
    coverHeaders: item.coverHeaders,
    remote: RemoteMusicInfo(
      id: item.id,
      sourceId: widget.sourceId,
      streamUrl: '',
      album: item.album,
      headers: item.headers,
      preview: item.preview,
    ),
  );

  Future<void> _showTrackActions(MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (!mounted || picked != 'next') return;
    unawaited(widget.session.playNext(track));
  }

  void _playFrom(int index) {
    if (_tracks.isEmpty) return;
    unawaited(
      playMusicQueue(
        context,
        widget.session,
        _tracks,
        startIndex: index.clamp(0, _tracks.length - 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final total = _playlist.trackCount;
    final countLabel = total != null
        ? '共 $total 首歌曲'
        : _tracks.isEmpty
        ? null
        : '已加载 ${_tracks.length} 首歌曲';
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) => PixelPageList(
          children: [
            PixelPageHeader(
              title: _playlist.title,
              showBack: true,
              trailing: PixelIconButton(
                key: const ValueKey('music-playlist-refresh'),
                icon: t.icons.refresh,
                label: '刷新',
                flat: true,
                onTap: () => unawaited(_load(refresh: true)),
              ),
            ),
            SizedBox(height: t.metrics.sm),
            _PlaylistHeader(
              playlist: _playlist,
              heroTag: musicPlaylistCoverTag(widget.sourceId, _playlist.id),
              countLabel: countLabel,
            ),
            SizedBox(height: t.metrics.md),
            if (_status == _PlaylistStatus.loading && _tracks.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                child: PixelEmptyState(
                  key: const ValueKey('music-playlist-loading'),
                  icon: t.icons.music,
                  message: '正在加载歌曲…',
                ),
              )
            else if (_status == _PlaylistStatus.error && _tracks.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                child: PixelEmptyState(
                  key: const ValueKey('music-playlist-error'),
                  icon: t.icons.refresh,
                  message: _error ?? '歌单歌曲加载失败，请稍后重试。',
                  action: PixelButton(
                    key: const ValueKey('music-playlist-retry'),
                    label: '重试',
                    onTap: () => unawaited(_load(refresh: true)),
                  ),
                ),
              )
            else if (_tracks.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                child: PixelEmptyState(
                  key: const ValueKey('music-playlist-empty'),
                  icon: t.icons.playlist,
                  motionTarget: MotionAnchorIds.musicEmptyTarget,
                  message: '这个歌单暂时没有歌曲。',
                ),
              )
            else ...[
              PixelButton(
                key: const ValueKey('music-playlist-play-all'),
                label: '播放全部',
                primary: true,
                onTap: () => _playFrom(0),
              ),
              SizedBox(height: t.metrics.sm),
              for (var index = 0; index < _tracks.length; index += 1)
                PixelListReveal(
                  key: ValueKey('music-playlist-track-$index'),
                  index: index,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: index == _tracks.length - 1 ? 0 : t.metrics.xs,
                    ),
                    child: MusicTrackTile(
                      track: _tracks[index],
                      subtitle: _tracks[index].artistAlbumLine,
                      highlighted:
                          widget.session.currentTrack?.progressKey ==
                          _tracks[index].progressKey,
                      onTap: () => _playFrom(index),
                      onMore: () =>
                          unawaited(_showTrackActions(_tracks[index])),
                      moreKey: ValueKey('music-playlist-more-$index'),
                    ),
                  ),
                ),
              if (_hasMore) ...[
                SizedBox(height: t.metrics.sm),
                PixelButton(
                  key: const ValueKey('music-playlist-load-more'),
                  label: '加载更多',
                  onTap: () => unawaited(_load()),
                ),
              ],
            ],
            SizedBox(height: t.metrics.xl),
          ],
        ),
      ),
    );
  }
}

class _PlaylistHeader extends StatelessWidget {
  const _PlaylistHeader({
    required this.playlist,
    required this.heroTag,
    this.countLabel,
  });

  final MusicFeedPlaylist playlist;
  final Object heroTag;
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final url = playlist.coverUrl?.trim() ?? '';
    final description = playlist.description?.trim() ?? '';
    final owner = playlist.owner?.trim() ?? '';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (url.isNotEmpty)
          PixelSharedThumb(
            tag: heroTag,
            url: url,
            size: t.metrics.historyThumb * 2,
            headers: playlist.coverHeaders,
            cacheWidth: musicHeroCoverCacheWidth(context),
            placeholder: t.icons.playlist,
            broken: t.icons.playlist,
          )
        else
          Container(
            width: t.metrics.historyThumb * 2,
            height: t.metrics.historyThumb * 2,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.music.surfaceAlt,
              borderRadius: t.metrics.thumbRadius,
              border: Border.all(
                color: t.music.outline,
                width: t.metrics.border / 2,
              ),
            ),
            child: PixelIcon(
              t.icons.playlist,
              size: t.metrics.icon,
              color: t.music.muted,
            ),
          ),
        SizedBox(width: t.metrics.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                playlist.title,
                style: t.type.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (countLabel != null) ...[
                SizedBox(height: t.metrics.xs / 2),
                Text(countLabel!, style: t.type.caption),
              ],
              if (owner.isNotEmpty) ...[
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  owner,
                  style: t.type.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (description.isNotEmpty) ...[
                SizedBox(height: t.metrics.xs),
                Text(
                  description,
                  style: t.type.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
