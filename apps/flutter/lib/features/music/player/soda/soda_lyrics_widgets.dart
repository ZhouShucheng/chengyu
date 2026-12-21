import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../capabilities/music_feed/music_feed_types.dart';
import '../../../../ui/ui.dart';
import '../../session/music_lyrics.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import '../shared/music_player_style.dart';
import '../shared/music_player_widgets.dart';

/// 仿汽水播放页封面下的当前歌词行；只有当前页、当前曲目显示正文。
class SodaLyricStrip extends StatelessWidget {
  const SodaLyricStrip({
    super.key,
    required this.current,
    required this.state,
    required this.palette,
    required this.position,
    required this.onOpen,
    required this.onRetry,
  });

  final bool current;
  final MusicLyricsState state;
  final MusicPlayerPalette palette;
  final Duration position;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final height = (t.type.body.fontSize ?? 14) * (t.type.body.height ?? 1.4);
    if (!current) return SizedBox(height: height);
    final lyrics = state.lyrics;
    Widget child;
    if (state.status == MusicLyricsStatus.ready &&
        lyrics != null &&
        lyrics.lines.isNotEmpty) {
      final index = activeLyricIndex(lyrics.lines, position);
      final line = index >= 0 ? lyrics.lines[index] : lyrics.lines.first;
      child = Semantics(
        button: true,
        label: '查看歌词',
        child: GestureDetector(
          key: const ValueKey('soda-lyric-open'),
          behavior: HitTestBehavior.opaque,
          onTap: onOpen,
          child: SizedBox(
            width: double.infinity,
            child: Text(
              line.text,
              key: const ValueKey('soda-lyric-line'),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.type.body.copyWith(
                color: index >= 0 ? palette.foreground : palette.muted,
              ),
            ),
          ),
        ),
      );
    } else if (state.status == MusicLyricsStatus.error) {
      child = GestureDetector(
        key: const ValueKey('soda-lyric-retry'),
        behavior: HitTestBehavior.opaque,
        onTap: onRetry,
        child: Text(
          '歌词加载失败，点按重试',
          key: const ValueKey('soda-lyric-line'),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.type.caption.copyWith(color: palette.error),
        ),
      );
    } else if (state.status == MusicLyricsStatus.empty) {
      child = Text(
        '暂无歌词',
        key: const ValueKey('soda-lyric-line'),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.type.caption.copyWith(color: palette.muted),
      );
    } else {
      child = Text(
        '歌词加载中…',
        key: const ValueKey('soda-lyric-line'),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.type.caption.copyWith(color: palette.muted),
      );
    }
    return SizedBox(
      height: height,
      child: Center(child: child),
    );
  }
}

/// 仿汽水全屏歌词面板：行级滚动、当前行高亮、自动居中与点按跳转。
class SodaLyricsOverlay extends StatefulWidget {
  const SodaLyricsOverlay({
    super.key,
    required this.session,
    required this.track,
    required this.palette,
    required this.lyrics,
    required this.onClose,
  });

  final MusicPlaybackSession session;
  final MusicTrack track;
  final MusicPlayerPalette palette;
  final MusicFeedLyrics? lyrics;
  final VoidCallback onClose;

  @override
  State<SodaLyricsOverlay> createState() => _SodaLyricsOverlayState();
}

class _SodaLyricsOverlayState extends State<SodaLyricsOverlay> {
  List<GlobalKey> _lineKeys = const [];
  int _activeIndex = -1;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _resetLines(scroll: false);
  }

  @override
  void didUpdateWidget(covariant SodaLyricsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
    if (!identical(oldWidget.lyrics, widget.lyrics)) {
      _resetLines(scroll: true);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _resetLines({required bool scroll}) {
    final count = widget.lyrics?.lines.length ?? 0;
    _lineKeys = List.generate(count, (_) => GlobalKey());
    _activeIndex = _currentIndex();
    if (scroll) _scheduleScroll();
  }

  int _currentIndex() {
    final lyrics = widget.lyrics;
    if (lyrics == null || lyrics.lines.isEmpty) return -1;
    return activeLyricIndex(lyrics.lines, widget.session.position);
  }

  void _onSessionChanged() {
    final next = _currentIndex();
    if (next == _activeIndex) return;
    setState(() => _activeIndex = next);
    _scheduleScroll();
  }

  void _scheduleScroll() {
    if (_activeIndex < 0 || _activeIndex >= _lineKeys.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _lineKeys[_activeIndex].currentContext;
      if (target == null) return;
      final t = context.tokens;
      final reduceMotion = MotionScope.maybeOf(context)?.reduceMotion ?? false;
      Scrollable.ensureVisible(
        target,
        alignment: 0.42,
        duration: reduceMotion ? Duration.zero : t.motion.fast,
        curve: t.motion.standard,
      );
    });
  }

  void _seek(MusicFeedLyricLine line) {
    final duration = widget.session.duration;
    if (duration > Duration.zero && line.start >= duration) return;
    unawaited(widget.session.seek(line.start));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final lines = widget.lyrics?.lines ?? const <MusicFeedLyricLine>[];
    return SizedBox.expand(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                palette.backgroundTop,
                palette.backgroundMiddle,
                palette.backgroundBottom,
              ],
              stops: const [0, 0.55, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.sm,
                    vertical: t.metrics.xs,
                  ),
                  child: Row(
                    children: [
                      MusicPlayerIconButton(
                        key: const ValueKey('soda-lyrics-close'),
                        icon: t.icons.close,
                        label: '关闭',
                        color: palette.foreground,
                        onTap: widget.onClose,
                      ),
                      Expanded(
                        child: Text(
                          '歌词',
                          key: const ValueKey('soda-lyrics-title'),
                          textAlign: TextAlign.center,
                          style: t.type.heading.copyWith(
                            color: palette.foreground,
                          ),
                        ),
                      ),
                      SizedBox(width: t.metrics.buttonHeight),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
                  child: Column(
                    children: [
                      Text(
                        widget.track.displayTitle,
                        key: const ValueKey('soda-lyrics-track-title'),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.type.label.copyWith(color: palette.foreground),
                      ),
                      SizedBox(height: t.metrics.xs / 2),
                      Text(
                        widget.track.displayArtist,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.type.caption.copyWith(color: palette.muted),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.sm),
                Expanded(
                  child: lines.isEmpty
                      ? Center(
                          child: Text(
                            '暂无歌词',
                            key: const ValueKey('soda-lyrics-empty'),
                            style: t.type.body.copyWith(color: palette.muted),
                          ),
                        )
                      : SingleChildScrollView(
                          key: const ValueKey('soda-lyrics-scroll'),
                          padding: EdgeInsets.fromLTRB(
                            t.metrics.xl,
                            t.metrics.lg,
                            t.metrics.xl,
                            t.metrics.xl * 2,
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < lines.length; i += 1)
                                KeyedSubtree(
                                  key: _lineKeys[i],
                                  child: _buildLine(
                                    context,
                                    i,
                                    lines[i],
                                    i == _activeIndex,
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLine(
    BuildContext context,
    int index,
    MusicFeedLyricLine line,
    bool active,
  ) {
    final t = context.tokens;
    final palette = widget.palette;
    final duration = widget.session.duration;
    final canSeek = duration <= Duration.zero || line.start < duration;
    return GestureDetector(
      key: ValueKey('soda-lyric-tap-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: canSeek ? () => _seek(line) : null,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            line.text,
            key: ValueKey('soda-lyric-$index'),
            textAlign: TextAlign.center,
            style: (active ? t.type.heading : t.type.body).copyWith(
              color: active ? palette.foreground : palette.muted,
            ),
          ),
        ),
      ),
    );
  }
}
