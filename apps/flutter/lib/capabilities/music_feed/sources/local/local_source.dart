import '../../music_feed_source.dart';
import '../../music_feed_types.dart';

/// 本地推荐源：合并本地音乐库与已下载音频，按文件去重，不发起网络请求。
///
/// 本地音乐与下载历史由调用方（AppShell）通过回调注入，能力层不反向依赖
/// features；新增其他推荐源时同样在 `sources/<id>/` 下实现并登记。
class LocalMusicFeedSource {
  const LocalMusicFeedSource({
    required this.loadLocal,
    required this.loadDownloaded,
  });

  static const MusicFeedSourceInfo info = MusicFeedSourceInfo(
    id: 'local',
    name: '本地',
    description: '本地音乐与已下载音频合并播放',
  );

  final Future<List<MusicFeedLocalItem>> Function() loadLocal;
  final Future<List<MusicFeedLocalItem>> Function() loadDownloaded;

  /// 本地音乐在前、未重复的已下载音频随后；同一文件按 [MusicFeedLocalItem.progressKey] 去重。
  Future<List<MusicFeedLocalItem>> loadTracks() async {
    final local = await loadLocal();
    final downloaded = await loadDownloaded();
    final seen = <String>{};
    final tracks = <MusicFeedLocalItem>[];
    for (final item in local) {
      if (seen.add(item.progressKey)) tracks.add(item);
    }
    for (final item in downloaded) {
      if (seen.add(item.progressKey)) tracks.add(item);
    }
    return tracks;
  }
}
