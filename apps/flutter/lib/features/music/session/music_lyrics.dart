import '../../../capabilities/music_feed/music_feed_types.dart';

enum MusicLyricsStatus { idle, loading, ready, empty, error }

/// 当前会话内某首歌的歌词加载状态。
class MusicLyricsState {
  const MusicLyricsState._(this.status, {this.lyrics, this.message});

  const MusicLyricsState.idle() : this._(MusicLyricsStatus.idle);

  const MusicLyricsState.loading() : this._(MusicLyricsStatus.loading);

  const MusicLyricsState.empty() : this._(MusicLyricsStatus.empty);

  const MusicLyricsState.ready(MusicFeedLyrics lyrics)
    : this._(MusicLyricsStatus.ready, lyrics: lyrics);

  const MusicLyricsState.error(String message)
    : this._(MusicLyricsStatus.error, message: message);

  final MusicLyricsStatus status;
  final MusicFeedLyrics? lyrics;
  final String? message;
}

/// 当前播放位置对应的歌词行下标；第一行开始前返回 -1。
int activeLyricIndex(List<MusicFeedLyricLine> lines, Duration position) {
  var active = -1;
  for (var i = 0; i < lines.length; i += 1) {
    if (lines[i].start <= position) {
      active = i;
    } else {
      break;
    }
  }
  return active;
}
