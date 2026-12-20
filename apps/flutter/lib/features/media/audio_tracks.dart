import '../music/session/music_track.dart';
import 'media_format.dart';
import 'playable.dart';
import 'task.dart';

/// 把一条下载历史记录里的音频成品映射成公共音乐曲目；
/// 元数据优先取历史快照，旧记录缺失时回退文件名。
List<MusicTrack> musicTracksFromHistoryEntry(MediaHistoryEntry entry) {
  if (entry.state != TaskPhase.done || entry.playables.isEmpty) {
    return const [];
  }
  final title = entry.title.trim();
  final author = entry.author?.trim() ?? '';
  final platform = entry.platform.trim();
  final source = platform.isEmpty ? null : platformLabel(platform);
  final cover = entry.cover?.trim() ?? '';
  final durationMs = entry.durationMs;
  final duration = durationMs != null && durationMs > 0
      ? Duration(milliseconds: durationMs)
      : null;
  final tracks = <MusicTrack>[];
  for (final item in entry.playables) {
    if (item.kind != MediaPlayableKind.audio) continue;
    final fileName = item.name.trim();
    final fallbackTitle = _stripExtension(fileName);
    tracks.add(
      MusicTrack(
        title: title.isEmpty ? fallbackTitle : title,
        location: item.location,
        artist: author.isEmpty ? null : author,
        source: source,
        fileName: fileName.isEmpty ? null : fileName,
        duration: duration,
        cover: cover.isEmpty ? null : cover,
        coverHeaders: entry.coverHeaders,
      ),
    );
  }
  return tracks;
}

String _stripExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}
