import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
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
    album: item.album,
    source: localMusicSourceLabel,
    duration: duration,
    cover: '$localArtworkPrefix${item.uri}',
    filePath: path.isEmpty ? null : path,
  );
}

/// 把本地音乐条目转换为推荐源使用的本地条目（保留封面 / 位置 / 路径）。
MusicFeedLocalItem localFeedItemFromLocalMusic(LocalMusicItem item) =>
    localFeedItemFromTrack(localMusicTrack(item));

/// 把已下载音频转换为推荐源使用的本地条目。
MusicFeedLocalItem localFeedItemFromTrack(MusicTrack track) =>
    MusicFeedLocalItem(
      id: track.progressKey,
      title: track.title,
      artist: track.artist,
      album: track.album,
      source: track.source,
      duration: track.duration,
      coverUrl: track.cover,
      location: track.location,
      filePath: track.filePath,
    );
