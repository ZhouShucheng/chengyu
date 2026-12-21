import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_taste_controller.dart';
import 'package:chengyu_app/features/music/session/music_taste_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_playback.dart';

MusicTrack _track(String title, String path) => MusicTrack(
  title: title,
  location: DownloadLocation.file(path),
  artist: '歌手',
  source: '本地音乐',
  filePath: path,
);

Future<void> _settle() async {
  for (var i = 0; i < 20; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('收藏 / 歌单 / 统计状态与推荐信号，写入 JSON 后可恢复', () async {
    final files = FakeIosFiles();
    final now = DateTime(2026, 12, 21, 12);
    final store = JsonMusicTasteStore(files: files);
    final controller = MusicTasteController(store: store, now: () => now);
    await controller.ensureLoaded();
    final a = _track('第一首', '/a.m4a');
    final b = _track('第二首', '/b.m4a');
    final keyA = a.progressKey;
    final keyB = b.progressKey;

    await controller.toggleFavorite(a);
    expect(controller.isFavorite(keyA), isTrue);
    expect(controller.favorites.single.title, '第一首');

    final playlist = await controller.createPlaylist('通勤');
    expect(controller.playlists.single.name, '通勤');
    expect(await controller.addToPlaylist(playlist.id, a), isTrue);
    expect(await controller.addToPlaylist(playlist.id, a), isFalse);
    expect(await controller.addToPlaylist(playlist.id, b), isTrue);
    expect(controller.playlistContains(playlist.id, keyB), isTrue);

    await controller.recordPlayStart(a);
    await controller.recordPlayStart(a);
    await controller.recordCompleted(a);
    await controller.recordSkip(a);
    await controller.toggleDisliked(b);

    final signals = controller.recommendationSignals();
    expect(signals[keyA]?.favorite, isTrue);
    expect(signals[keyA]?.playlistAdds, 1);
    expect(signals[keyA]?.playCount, 2);
    expect(signals[keyA]?.completedCount, 1);
    expect(signals[keyA]?.skipCount, 1);
    expect(signals[keyA]?.lastPlayedAt, now);
    expect(signals[keyB]?.playlistAdds, 1);
    expect(signals[keyB]?.disliked, isTrue);

    await controller.removeFromPlaylist(playlist.id, keyB);
    expect(controller.playlistContains(playlist.id, keyB), isFalse);
    await controller.toggleDisliked(b);
    expect(controller.isDisliked(keyB), isFalse);

    // 重新读取同一份 JSON 存储，数据一致。
    final reloaded = MusicTasteController(store: store, now: () => now);
    await reloaded.ensureLoaded();
    expect(reloaded.isFavorite(keyA), isTrue);
    expect(reloaded.playlists.single.tracks, hasLength(1));
    expect(reloaded.statsFor(keyA).playCount, 2);
    expect(reloaded.statsFor(keyA).completedCount, 1);
    expect(reloaded.statsFor(keyA).skipCount, 1);

    await reloaded.deletePlaylist(playlist.id);
    expect(reloaded.playlists, isEmpty);
    controller.dispose();
    reloaded.dispose();
  });

  test('播放会话记录播放次数 / 完播 / 跳过，暂停继续不重复计数，远程曲目不记录', () async {
    final engine = FakeMusicPlaybackEngine();
    final tasteStore = MemoryMusicTasteStore();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
      tasteStore: tasteStore,
    );
    addTearDown(session.dispose);
    final a = _track('第一首', '/a.m4a');
    final b = _track('第二首', '/b.m4a');

    await session.playQueue([a, b], startIndex: 0);
    await _settle();
    expect(session.taste.statsFor(a.progressKey).playCount, 1);

    await session.pause();
    await session.play();
    await _settle();
    expect(session.taste.statsFor(a.progressKey).playCount, 1);

    // 播放不到 30% 手动切歌记一次跳过；下一首开始记一次播放。
    await session.skipNext();
    await _settle();
    expect(session.taste.statsFor(a.progressKey).skipCount, 1);
    expect(session.taste.statsFor(b.progressKey).playCount, 1);

    // 自然播完记完播。
    engine.opened['/b.m4a']!.complete();
    await _settle();
    expect(session.taste.statsFor(b.progressKey).completedCount, 1);

    // 远程曲目不写入本地口味数据。
    final remote = MusicTrack(
      title: '在线曲',
      source: '汽水音乐',
      remote: const RemoteMusicInfo(
        id: 'online-1',
        streamUrl: 'https://cdn.example.com/online-1.mp3',
      ),
    );
    await session.playQueue([remote], startIndex: 0);
    await _settle();
    expect(session.taste.statsFor(remote.progressKey).playCount, 0);
  });
}
