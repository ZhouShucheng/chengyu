import '../../music_feed_types.dart';
import '../../shared/music_feed_lrc.dart';
import 'netease_protocol.dart';

/// 解析网易云公开歌词接口返回的 LRC 正文。
MusicFeedLyrics? parseNeteaseLyrics(Map<String, dynamic> json) {
  final lrc = neteaseMap(json['lrc']);
  final raw = neteaseString(lrc?['lyric']);
  if (raw == null) return null;
  return parseMusicFeedLrc(raw);
}
