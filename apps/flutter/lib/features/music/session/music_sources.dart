import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_library/music_library.dart';
import '../../media/audio_tracks.dart';
import '../../media/task.dart';
import '../widgets/music_artwork_loader.dart';
import 'music_track.dart';

/// 汇总下载历史里的音频成品（供首页计数、搜索与已下载列表共用）。
List<MusicTrack> downloadedMusicTracks(MediaTaskStore tasks) {
  final result = <MusicTrack>[];
  for (final entry in tasks.entries) {
    result.addAll(musicTracksFromHistoryEntry(entry));
  }
  return result;
}

const String localMusicSourceLabel = '本地音乐';

/// 本地音乐条目的文件身份：有规范路径时按路径，否则按 URI。
/// 与 [MusicTrack.progressKey] 对齐，用来共享续播进度与最近播放。
String localMusicIdentity(LocalMusicItem item) {
  final path = item.filePath?.trim() ?? '';
  if (path.isNotEmpty) return 'file:$path';
  return 'content:${item.uri}';
}

String localMusicArtist(LocalMusicItem item) => item.displayArtist ?? '未知作者';

String localMusicSubtitle(LocalMusicItem item) =>
    '${localMusicArtist(item)} · ${item.displayFolder}';

MusicTrack localMusicTrack(LocalMusicItem item) {
  final duration = item.duration > Duration.zero ? item.duration : null;
  final path = item.filePath?.trim() ?? '';
  return MusicTrack(
    title: item.displayTitle,
    location: DownloadLocation.contentUri(item.uri),
    artist: item.displayArtist,
    source: localMusicSourceLabel,
    duration: duration,
    cover: '$localArtworkPrefix${item.uri}',
    filePath: path.isEmpty ? null : path,
  );
}

/// 本地推荐队列：本地音乐库歌曲在前，随后追加未重复的已下载音频。
/// 同一文件按 [MusicTrack.progressKey] 去重，本地音乐优先。
List<MusicTrack> mergeLocalMusicTracks({
  required List<LocalMusicItem> local,
  required List<MusicTrack> downloaded,
}) {
  final seen = <String>{};
  final tracks = <MusicTrack>[];
  for (final item in local) {
    final track = localMusicTrack(item);
    if (seen.add(track.progressKey)) tracks.add(track);
  }
  for (final track in downloaded) {
    if (seen.add(track.progressKey)) tracks.add(track);
  }
  return tracks;
}
