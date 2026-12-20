import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_playback.dart';

MusicTrack _track(String name, String path) => MusicTrack(
  title: name,
  location: DownloadLocation.file(path),
  artist: '作者',
  fileName: '$name.m4a',
  duration: const Duration(minutes: 1),
);

MusicPlaybackSession _session(
  FakeMusicPlaybackEngine engine,
  MusicRecentStore recent,
) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: recent,
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

void main() {
  test('最近播放 JSON 存储可往返读取、截断损坏条目并保存新增字段', () async {
    final files = FakeIosFiles();
    final store = JsonMusicRecentStore(files: files);
    final tracks = [
      MusicTrack(
        title: '本地音乐',
        location: const DownloadLocation.contentUri(
          'content://media/external/audio/media/1',
        ),
        artist: '歌手',
        source: '本地音乐',
        cover: 'embedded:content://media/external/audio/media/1',
        filePath: '/storage/emulated/0/Music/a.mp3',
      ),
      _track('已下载', '/downloads/b.m4a'),
    ];
    await store.save(tracks);
    expect(
      files.files.containsKey('/library/application-support/music-recent.json'),
      isTrue,
    );
    final reopened = JsonMusicRecentStore(files: files);
    final loaded = await reopened.load();
    expect(loaded.map((track) => track.title), ['本地音乐', '已下载']);
    expect(loaded.first.filePath, '/storage/emulated/0/Music/a.mp3');
    expect(loaded.first.progressKey, 'file:/storage/emulated/0/Music/a.mp3');
    expect(loaded.first.cover, tracks.first.cover);

    files.files['/library/application-support/music-recent.json'] =
        '[{"title":"损坏"}, ${files.files['/library/application-support/music-recent.json']!.substring(1)}';
    final malformed = await JsonMusicRecentStore(files: files).load();
    expect(malformed.map((track) => track.title), ['本地音乐', '已下载']);
  });

  test('损坏的最近播放文件被当作没有记录', () async {
    final files = FakeIosFiles();
    files.files['/library/application-support/music-recent.json'] = '{bad';
    final store = JsonMusicRecentStore(files: files);
    expect(await store.load(), isEmpty);
  });

  test('会话只在成功开始播放时记录最近播放，去重前置、上限 100 并支持清空', () async {
    final engine = FakeMusicPlaybackEngine();
    final recentStore = MemoryMusicRecentStore();
    final session = _session(engine, recentStore);

    await session.playQueue([_track('A', '/a.m4a')], startIndex: 0);
    await session.playQueue([_track('B', '/b.m4a')], startIndex: 0);
    expect(session.recentTracks.map((track) => track.title), ['B', 'A']);

    // 再次播放 A 时移到最前，而不是重复记录。
    await session.playQueue([_track('A', '/a.m4a')], startIndex: 0);
    expect(session.recentTracks.map((track) => track.title), ['A', 'B']);

    // 打开失败不记录。
    final before = session.recentTracks.length;
    engine.failLocations.add('/missing.m4a');
    await session.playQueue([_track('缺失', '/missing.m4a')], startIndex: 0);
    expect(session.error, isNotNull);
    expect(session.recentTracks.length, before);

    // 暂停后重新播放当前曲不重复。
    await session.playQueue([_track('C', '/c.m4a')], startIndex: 0);
    await session.pause();
    await session.play();
    expect(session.recentTracks.where((track) => track.title == 'C').length, 1);
    expect(session.recentTracks.first.title, 'C');

    // 最多保留 100 首。
    for (var index = 0; index < 105; index += 1) {
      await session.playQueue([
        _track('曲目$index', '/track$index.m4a'),
      ], startIndex: 0);
    }
    expect(session.recentTracks.length, 100);
    expect(session.recentTracks.first.title, '曲目104');
    expect(session.recentTracks.any((track) => track.title == '曲目4'), isFalse);

    await session.flush();
    expect(recentStore.tracks.length, 100);

    await session.clearRecent();
    expect(session.recentTracks, isEmpty);
    await session.flush();
    expect(recentStore.tracks, isEmpty);
  });

  test('新会话 init 恢复最近播放记录，且不会因为启动恢复重复计数', () async {
    final engine = FakeMusicPlaybackEngine();
    final recentStore = MemoryMusicRecentStore()
      ..tracks = [_track('历史', '/history.m4a')];
    final session = _session(engine, recentStore);
    await session.init();
    expect(session.recentTracks.map((track) => track.title), ['历史']);
  });
}
