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

/// 把歌词序列化为简单 LRC 文本（仅用于在线缓存离线显示）。
String serializeMusicLyricsLrc(MusicFeedLyrics lyrics) {
  final buffer = StringBuffer();
  for (final line in lyrics.lines) {
    final totalMs = line.start.inMilliseconds.clamp(0, 1 << 31);
    final minutes = totalMs ~/ 60000;
    final seconds = (totalMs % 60000) ~/ 1000;
    final centis = ((totalMs % 1000) / 10).floor();
    final text = line.text.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    buffer.write(
      '[${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}.'
      '${centis.toString().padLeft(2, '0')}]$text\n',
    );
  }
  return buffer.toString();
}

/// 解析在线缓存里的 LRC 文本；没有有效歌词行返回 null。
MusicFeedLyrics? parseMusicLyricsLrc(String raw) {
  final lines = <MusicFeedLyricLine>[];
  final pattern = RegExp(r'^\[(\d+):(\d{1,2})(?:\.(\d{1,3}))?\](.*)$');
  for (final sourceLine in raw.split(RegExp(r'\r?\n'))) {
    final match = pattern.firstMatch(sourceLine.trim());
    if (match == null) continue;
    final minutes = int.tryParse(match.group(1) ?? '') ?? 0;
    final seconds = int.tryParse(match.group(2) ?? '') ?? 0;
    final fractionRaw = match.group(3) ?? '';
    var millis = 0;
    if (fractionRaw.length == 1) {
      millis = int.tryParse(fractionRaw)! * 100;
    } else if (fractionRaw.length == 2) {
      millis = int.tryParse(fractionRaw)! * 10;
    } else if (fractionRaw.length == 3) {
      millis = int.tryParse(fractionRaw)!;
    }
    final text = (match.group(4) ?? '').trim();
    if (text.isEmpty) continue;
    lines.add(
      MusicFeedLyricLine(
        start: Duration(
          minutes: minutes,
          seconds: seconds,
          milliseconds: millis,
        ),
        text: text,
      ),
    );
  }
  if (lines.isEmpty) return null;
  lines.sort((a, b) => a.start.compareTo(b.start));
  return MusicFeedLyrics(lines: List.unmodifiable(lines), type: 'lrc');
}
